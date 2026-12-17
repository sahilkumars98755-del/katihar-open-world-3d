#!/usr/bin/env python3
"""
Fetch REAL geodata for the Katihar: Seemanchal 3D open world.

Sources
  * OpenStreetMap via the Overpass API  -> roads, railways, rivers, water bodies,
    stations, places, landmarks for Katihar + Manihari, Kursela, Korha, Pranpur,
    Barsoi and Purnia.
  * NASA SRTM 30 m tiles (public elevation-tiles-prod bucket) -> real terrain.

Output: data/katihar_geo.json  (metric local coordinates, origin = Katihar Junction)
"""
import gzip
import json
import math
import os
import struct
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

# ---------------------------------------------------------------- world bbox
SOUTH, WEST, NORTH, EAST = 25.15, 87.05, 25.95, 88.05
# Katihar Junction, the world origin
ORIGIN_LAT, ORIGIN_LON = 25.5394, 87.5718
METERS_PER_UNIT = 10.0          # 1 world unit = 10 m (compressed open world)
EARTH_R = 6378137.0

OVERPASS_ENDPOINTS = [
    "https://overpass-api.de/api/interpreter",
    "https://overpass.kumi.systems/api/interpreter",
    "https://overpass.private.coffee/api/interpreter",
    "https://maps.mail.ru/osm/tools/overpass/api/interpreter",
]


def project(lat, lon):
    """Equirectangular local projection in metres, x=east, y=south."""
    x = math.radians(lon - ORIGIN_LON) * EARTH_R * math.cos(math.radians(ORIGIN_LAT))
    y = -math.radians(lat - ORIGIN_LAT) * EARTH_R
    return x / METERS_PER_UNIT, y / METERS_PER_UNIT


def overpass(query, label):
    """Try every mirror; a 200 with zero elements is only trusted from a
    planet-wide instance, never from a regional extract."""
    for attempt in range(4):
        for url in OVERPASS_ENDPOINTS:
            try:
                data = urllib.parse.urlencode({"data": query}).encode()
                req = urllib.request.Request(
                    url, data=data,
                    headers={"User-Agent": "katihar-seemanchal-3d/1.0 (game geodata)"})
                with urllib.request.urlopen(req, timeout=280) as r:
                    payload = json.loads(r.read().decode("utf-8", "replace"))
                n = len(payload.get("elements", []))
                print(f"[ok] {label}: {n} elements from {url}")
                if n > 0:
                    return payload.get("elements", [])
                print(f"[warn] {label}: empty from {url}, trying next mirror",
                      file=sys.stderr)
            except Exception as exc:                      # noqa: BLE001
                print(f"[warn] {label} via {url}: {exc}", file=sys.stderr)
                time.sleep(3)
        time.sleep(10 * (attempt + 1))
    print(f"[fail] {label}: no data", file=sys.stderr)
    return []


def rdp(points, eps):
    """Ramer-Douglas-Peucker simplification of a 2D polyline."""
    if len(points) < 3:
        return points
    ax, ay = points[0]
    bx, by = points[-1]
    dx, dy = bx - ax, by - ay
    norm = math.hypot(dx, dy)
    best_i, best_d = 0, -1.0
    for i in range(1, len(points) - 1):
        px, py = points[i]
        if norm < 1e-9:
            d = math.hypot(px - ax, py - ay)
        else:
            d = abs(dy * px - dx * py + bx * ay - by * ax) / norm
        if d > best_d:
            best_i, best_d = i, d
    if best_d > eps:
        left = rdp(points[:best_i + 1], eps)
        right = rdp(points[best_i:], eps)
        return left[:-1] + right
    return [points[0], points[-1]]


def way_to_poly(elem, eps):
    geom = elem.get("geometry") or []
    pts = []
    for g in geom:
        if g.get("lat") is None:
            continue
        x, y = project(g["lat"], g["lon"])
        pts.append((round(x, 1), round(y, 1)))
    # drop duplicate consecutive points
    dedup = []
    for p in pts:
        if not dedup or abs(p[0] - dedup[-1][0]) > 0.5 or abs(p[1] - dedup[-1][1]) > 0.5:
            dedup.append(p)
    if len(dedup) < 2:
        return None
    simp = rdp(dedup, eps)
    if len(simp) < 2:
        return None
    return [[p[0], p[1]] for p in simp]


# ------------------------------------------------------------------ elevation
def fetch_srtm():
    tiles = [(25, 87), (25, 88)]
    cache = {}
    for lat0, lon0 in tiles:
        name = f"N{lat0:02d}E{lon0:03d}.hgt"
        url = f"https://s3.amazonaws.com/elevation-tiles-prod/skadi/N{lat0:02d}/{name}.gz"
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "katihar-seemanchal-3d/1.0"})
            with urllib.request.urlopen(req, timeout=180) as r:
                raw = gzip.decompress(r.read())
            side = int(round(math.sqrt(len(raw) / 2)))
            cache[(lat0, lon0)] = (side, raw)
            print(f"[ok] SRTM {name}: {side}x{side}")
        except Exception as exc:                          # noqa: BLE001
            print(f"[warn] SRTM {name}: {exc}", file=sys.stderr)
    if not cache:
        return None

    def sample(lat, lon):
        lat0, lon0 = int(math.floor(lat)), int(math.floor(lon))
        tile = cache.get((lat0, lon0))
        if tile is None:
            return None
        side, raw = tile
        fx = (lon - lon0) * (side - 1)
        fy = (lat0 + 1 - lat) * (side - 1)
        x0, y0 = int(fx), int(fy)
        x1, y1 = min(x0 + 1, side - 1), min(y0 + 1, side - 1)
        vals = []
        for yy, xx in ((y0, x0), (y0, x1), (y1, x0), (y1, x1)):
            off = (yy * side + xx) * 2
            v = struct.unpack(">h", raw[off:off + 2])[0]
            vals.append(v if v > -1000 else 0)
        tx, ty = fx - x0, fy - y0
        return (vals[0] * (1 - tx) * (1 - ty) + vals[1] * tx * (1 - ty)
                + vals[2] * (1 - tx) * ty + vals[3] * tx * ty)

    W = H = 128
    raw = []
    for j in range(H):
        lat = NORTH - (NORTH - SOUTH) * j / (H - 1)
        for i in range(W):
            lon = WEST + (EAST - WEST) * i / (W - 1)
            v = sample(lat, lon)
            raw.append(30.0 if v is None else v)

    # drop SRTM spikes, then smooth so the flood plain reads as gentle ground
    ordered = sorted(raw)
    lo = ordered[int(len(ordered) * 0.01)]
    hi = ordered[int(len(ordered) * 0.995)]
    raw = [min(max(v, lo), hi) for v in raw]
    for _ in range(2):
        sm = list(raw)
        for j in range(H):
            for i in range(W):
                acc, cnt = 0.0, 0
                for dj in (-1, 0, 1):
                    for di in (-1, 0, 1):
                        jj, ii = j + dj, i + di
                        if 0 <= jj < H and 0 <= ii < W:
                            acc += raw[jj * W + ii]
                            cnt += 1
                sm[j * W + i] = acc / cnt
        raw = sm

    grid = [int(round(v)) for v in raw]
    print(f"[ok] elevation grid {W}x{H} range {min(grid)}..{max(grid)} m")
    return {"w": W, "h": H, "min": min(grid), "max": max(grid), "data": grid}


# ---------------------------------------------------------------------- main
def main():
    out = {
        "meta": {
            "name": "Katihar: Seemanchal 3D",
            "bbox": [SOUTH, WEST, NORTH, EAST],
            "origin": {"lat": ORIGIN_LAT, "lon": ORIGIN_LON, "label": "Katihar Junction"},
            "meters_per_unit": METERS_PER_UNIT,
            "attribution": "Map data (c) OpenStreetMap contributors (ODbL). "
                           "Elevation: NASA SRTM via AWS Terrain Tiles.",
        }
    }

    roads_q = f"""[out:json][timeout:240];
(
  way["highway"~"^(motorway|trunk|primary|secondary)$"]({SOUTH},{WEST},{NORTH},{EAST});
  way["highway"~"^(tertiary)$"]["name"]({SOUTH},{WEST},{NORTH},{EAST});
);
out geom;"""
    rail_q = f"""[out:json][timeout:280];
(
  way["railway"~"^(rail|narrow_gauge|light_rail)$"]({SOUTH},{WEST},{NORTH},{EAST});
);
out geom;"""
    river_q = f"""[out:json][timeout:280];
(
  way["waterway"~"^(river|canal)$"]({SOUTH},{WEST},{NORTH},{EAST});
);
out geom;"""
    water_q = f"""[out:json][timeout:280];
(
  way["natural"="water"]["water"~"^(river|lake|reservoir)$"]({SOUTH},{WEST},{NORTH},{EAST});
);
out geom;"""
    places_q = f"""[out:json][timeout:240];
(
  node["place"~"^(city|town)$"]({SOUTH},{WEST},{NORTH},{EAST});
  node["railway"="station"]["name"]({SOUTH},{WEST},{NORTH},{EAST});
  node["place"~"^(suburb|neighbourhood)$"](25.44,87.46,25.64,87.70);
  node["amenity"~"^(hospital|police|marketplace|bus_station|fuel|townhall)$"](25.44,87.46,25.64,87.70);
  way["bridge"="yes"]["highway"]({SOUTH},{WEST},{NORTH},{EAST});
);
out geom;"""

    roads = []
    for el in overpass(roads_q, "roads"):
        poly = way_to_poly(el, 1.6)
        if poly:
            t = el.get("tags", {})
            roads.append({"c": t.get("highway", "road"), "n": t.get("name", ""),
                          "ref": t.get("ref", ""), "p": poly})
    out["roads"] = roads

    rails = []
    for el in overpass(rail_q, "railways"):
        poly = way_to_poly(el, 2.0)
        if poly:
            rails.append({"n": el.get("tags", {}).get("name", ""), "p": poly})
    out["railways"] = rails

    rivers, water = [], []
    for el in overpass(river_q, "rivers"):
        poly = way_to_poly(el, 2.5)
        if poly:
            t = el.get("tags", {})
            rivers.append({"n": t.get("name", ""), "p": poly,
                           "k": t.get("waterway", "river")})
    for el in overpass(water_q, "water"):
        poly = way_to_poly(el, 2.5)
        if poly:
            t = el.get("tags", {})
            water.append({"n": t.get("name", ""), "p": poly})
    out["rivers"] = rivers
    out["water"] = water

    places, landmarks, bridges = [], [], []
    for el in overpass(places_q, "places"):
        t = el.get("tags", {})
        name = t.get("name")
        if not name:
            continue
        if el["type"] == "node":
            x, y = project(el["lat"], el["lon"])
        else:
            poly = way_to_poly(el, 2.0)
            if not poly:
                continue
            x, y = poly[len(poly) // 2]
        entry = {"name": name, "x": round(x, 1), "y": round(y, 1)}
        if t.get("place"):
            entry["kind"] = t["place"]
            if t.get("population"):
                entry["pop"] = t["population"]
            places.append(entry)
        elif t.get("railway") == "station":
            entry["kind"] = "station"
            places.append(entry)
        elif t.get("bridge") == "yes":
            entry["kind"] = "bridge"
            bridges.append(entry)
        else:
            entry["kind"] = t.get("amenity", "poi")
            landmarks.append(entry)
    out["places"] = places
    out["landmarks"] = landmarks
    out["bridges"] = bridges

    elev = fetch_srtm()
    if elev:
        out["elevation"] = elev

    os.makedirs("data", exist_ok=True)
    path = "data/katihar_geo.json"
    with open(path, "w", encoding="utf-8") as fh:
        json.dump(out, fh, separators=(",", ":"))
    print(f"[done] {path} roads={len(roads)} rail={len(rails)} rivers={len(rivers)} "
          f"water={len(water)} places={len(places)} landmarks={len(landmarks)} "
          f"size={os.path.getsize(path)/1024:.0f} KB")


if __name__ == "__main__":
    main()
