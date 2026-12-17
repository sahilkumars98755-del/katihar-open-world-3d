/* KATIHAR: SEEMANCHAL 3D — browser build
   Real OpenStreetMap + SRTM geography, three.js WebGL, touch-first. */
(function () {
'use strict';
var THREE = window.THREE, GEO = window.GEO;
var VERSION = 'v1.0.0 · build 2026-12-17';

// ---------------------------------------------------------------- geometry helpers
var MS = 0.25;                       // geodata unit (10 m) -> world unit
var ORIGIN_LAT = 25.5394, ORIGIN_LON = 87.5718, ER = 6378137, M2U = 0.025;
function project(lat, lon) {
  var mx = (lon - ORIGIN_LON) * Math.PI / 180 * ER * Math.cos(ORIGIN_LAT * Math.PI / 180);
  var my = -(lat - ORIGIN_LAT) * Math.PI / 180 * ER;
  return [mx * M2U, my * M2U];
}
var BB = (GEO.meta && GEO.meta.bbox) || [25.15, 87.05, 25.95, 88.05];
var NW = project(BB[2], BB[1]), SE = project(BB[0], BB[3]);
var X0 = NW[0], X1 = SE[0], Z0 = NW[1], Z1 = SE[1];
var EL = GEO.elevation, EW = EL.w, EH = EL.h, ELEV = EL.data;
var EMIN = EL.min, EMAX = EL.max;

function heightAt(x, z) {
  var u = (x - X0) / Math.max(0.001, X1 - X0), v = (z - Z0) / Math.max(0.001, Z1 - Z0);
  u = u < 0 ? 0 : (u > 0.999 ? 0.999 : u);
  v = v < 0 ? 0 : (v > 0.999 ? 0.999 : v);
  var fx = u * (EW - 1), fz = v * (EH - 1);
  var i = Math.floor(fx), j = Math.floor(fz);
  if (i > EW - 2) i = EW - 2; if (j > EH - 2) j = EH - 2;
  var tx = fx - i, tz = fz - j;
  var h00 = ELEV[j * EW + i], h10 = ELEV[j * EW + i + 1];
  var h01 = ELEV[(j + 1) * EW + i], h11 = ELEV[(j + 1) * EW + i + 1];
  return (h00 * (1 - tx) + h10 * tx) * (1 - tz) + (h01 * (1 - tx) + h11 * tx) * tz;
}
function poly(e) {
  var src = e.p || [], out = [], i, p;
  for (i = 0; i < src.length; i++) {
    p = src[i];
    out.push([p[0] * MS, p[1] * MS]);
  }
  return out;
}
function scaled(list) {
  var out = [], i, o;
  for (i = 0; i < list.length; i++) { o = poly(list[i]); if (o.length > 1) out.push(o); }
  return out;
}
var ROADS = [], RIVERS = [], RAILS = [], WATERS = [], PLACES = [];
(function prep() {
  var i, r;
  for (i = 0; i < GEO.roads.length; i++) {
    r = GEO.roads[i];
    var pts = poly(r);
    if (pts.length > 1) ROADS.push({ cls: r.c, name: r.n || '', ref: r.ref || '', pts: pts });
  }
  RAILS = scaled(GEO.railways || []);
  var rv = GEO.rivers || [];
  for (i = 0; i < rv.length; i++) {
    var p2 = poly(rv[i]);
    if (p2.length > 1) RIVERS.push({ name: rv[i].n || '', pts: p2 });
  }
  var wt = GEO.water || [];
  for (i = 0; i < wt.length; i++) {
    var p3 = poly(wt[i]);
    if (p3.length > 2) WATERS.push(p3);
  }
  var pl = GEO.places || [];
  for (i = 0; i < pl.length; i++) {
    PLACES.push({ name: pl[i].name || '', kind: pl[i].kind || 'town', x: pl[i].x * MS, z: pl[i].y * MS });
  }
})();

var KEY = {
  jct: [25.5394, 87.5718], mirchaibari: [25.5480, 87.5820], bazar_samiti: [25.5330, 87.5760],
  manihari_ghat: [25.3383, 87.6208], kursela: [25.4053, 87.2448], korha: [25.4875, 87.4562],
  pranpur: [25.5731, 87.6588], barsoi: [25.6447, 87.9236], purnia: [25.7771, 87.4753]
};
var A = {};
for (var k in KEY) { var c = project(KEY[k][0], KEY[k][1]); A[k] = new THREE.Vector3(c[0], heightAt(c[0], c[1]), c[1]); }

function roadWidth(cls) {
  if (cls === 'motorway' || cls === 'trunk') return 9;
  if (cls === 'primary') return 7;
  if (cls === 'secondary') return 5.5;
  if (cls === 'tertiary') return 4;
  return 3;
}
function roadColor(cls) {
  if (cls === 'motorway' || cls === 'trunk') return [0.085, 0.085, 0.095];
  if (cls === 'primary') return [0.10, 0.10, 0.11];
  if (cls === 'secondary') return [0.13, 0.12, 0.115];
  return [0.17, 0.16, 0.14];
}
function riverWidth(n) {
  var l = n.toLowerCase();
  if (l.indexOf('ganga') >= 0 || l.indexOf('ganges') >= 0) return 46;
  if ((l.indexOf('kosi') >= 0 || l.indexOf('koshi') >= 0) && (l.indexOf('river') >= 0 || l.length <= 8)) return 30;
  if (l.indexOf('kosi') >= 0 || l.indexOf('koshi') >= 0) return 8;
  if (l.indexOf('mahananda') >= 0) return 18;
  if (l.indexOf('canal') >= 0) return 7;
  return 6;
}

// ---------------------------------------------------------------- renderer
var canvas = document.getElementById('c');
var renderer = new THREE.WebGLRenderer({ canvas: canvas, antialias: false, powerPreference: 'high-performance', stencil: false });
renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 1.5));
renderer.setSize(window.innerWidth, window.innerHeight, false);
renderer.outputColorSpace = THREE.SRGBColorSpace;
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.toneMappingExposure = 1.05;
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFShadowMap;

var scene = new THREE.Scene();
var camera = new THREE.PerspectiveCamera(68, window.innerWidth / window.innerHeight, 0.15, 6500);

// sky gradient as an equirect background
var skyCanvas = document.createElement('canvas');
skyCanvas.width = 4; skyCanvas.height = 256;
var skyCtx = skyCanvas.getContext('2d');
var skyTex = new THREE.CanvasTexture(skyCanvas);
skyTex.colorSpace = THREE.SRGBColorSpace;
var skyDome = new THREE.Mesh(
  new THREE.SphereGeometry(4200, 20, 14),
  new THREE.MeshBasicMaterial({ map: skyTex, side: THREE.BackSide, depthWrite: false, fog: false })
);
skyDome.frustumCulled = false;
skyDome.renderOrder = -1;
scene.add(skyDome);
scene.background = new THREE.Color(0x0b0d12);

var fog = new THREE.FogExp2(0xd9a468, 0.0018);
scene.fog = fog;

var hemi = new THREE.HemisphereLight(0xbfd4ff, 0x5a4a33, 1.0);
scene.add(hemi);
var sun = new THREE.DirectionalLight(0xffc178, 2.6);
sun.castShadow = true;
sun.shadow.mapSize.width = 1024;
sun.shadow.mapSize.height = 1024;
sun.shadow.camera.left = -85; sun.shadow.camera.right = 85;
sun.shadow.camera.top = 85; sun.shadow.camera.bottom = -85;
sun.shadow.camera.near = 20; sun.shadow.camera.far = 560;
sun.shadow.bias = -0.0004;
sun.shadow.normalBias = 0.06;
sun.shadow.camera.updateProjectionMatrix();
scene.add(sun);
scene.add(sun.target);

// ---------------------------------------------------------------- mesh builders
function meshFrom(pos, col, mat) {
  var g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  if (col) g.setAttribute('color', new THREE.Float32BufferAttribute(col, 3));
  g.computeVertexNormals();
  var m = new THREE.Mesh(g, mat);
  m.matrixAutoUpdate = false;
  return m;
}
var matTerrain = new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 1.0, metalness: 0.0 });
var matRoad = new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.78, metalness: 0.0, polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -2 });
var matWater = new THREE.MeshStandardMaterial({ color: 0x3f88a8, roughness: 0.22, metalness: 0.22, transparent: true, opacity: 0.94, side: THREE.DoubleSide });
var matRailBed = new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.95 });
var matSteel = new THREE.MeshStandardMaterial({ color: 0x9aa0a8, roughness: 0.35, metalness: 0.85 });
var matBuilding = new THREE.MeshStandardMaterial({ roughness: 0.85, metalness: 0.02 });
var matTree = new THREE.MeshStandardMaterial({ color: 0x2e4a22, roughness: 0.9 });
var matTrunk = new THREE.MeshStandardMaterial({ color: 0x3d2c1e, roughness: 0.95 });
var matLampHead = new THREE.MeshStandardMaterial({ color: 0xffd79a, emissive: 0xffb457, emissiveIntensity: 2.2, roughness: 0.4 });

// ---- terrain
(function buildTerrain() {
  var pos = [], col = [], idx = [], i, j;
  for (j = 0; j < EH; j++) {
    var z = Z0 + (Z1 - Z0) * (j / (EH - 1));
    for (i = 0; i < EW; i++) {
      var x = X0 + (X1 - X0) * (i / (EW - 1));
      var y = ELEV[j * EW + i];
      pos.push(x, y, z);
      var n = Math.sin(x * 0.061) * Math.cos(z * 0.073) + 0.5 * Math.sin(x * 0.017 + 2.1) * Math.sin(z * 0.021);
      var t = Math.max(0, Math.min(1, n * 0.5 + 0.5));
      var hk = Math.max(0, Math.min(1, (y - EMIN) / Math.max(1, EMAX - EMIN)));
      var r = 0.20 + (0.44 - 0.20) * t * 0.6 + (0.50 - 0.20) * hk * 0.45;
      var g = 0.30 + (0.40 - 0.30) * t * 0.6 + (0.47 - 0.30) * hk * 0.45;
      var b = 0.15 + (0.23 - 0.15) * t * 0.6 + (0.34 - 0.15) * hk * 0.45;
      col.push(r, g, b);
    }
  }
  for (j = 0; j < EH - 1; j++) {
    for (i = 0; i < EW - 1; i++) {
      var a = j * EW + i, b2 = a + 1, c2 = a + EW, d2 = c2 + 1;
      idx.push(a, c2, d2, a, d2, b2);
    }
  }
  var g2 = new THREE.BufferGeometry();
  g2.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  g2.setAttribute('color', new THREE.Float32BufferAttribute(col, 3));
  g2.setIndex(idx);
  g2.computeVertexNormals();
  var m = new THREE.Mesh(g2, matTerrain);
  m.name = 'terrain';
  m.receiveShadow = true;
  m.matrixAutoUpdate = false;
  scene.add(m);
})();

// ---- ribbon helper (roads / rivers / rail bed)
function ribbon(dst, pts, width, rgb, yOff, shade) {
  var i;
  for (i = 0; i < pts.length - 1; i++) {
    var ax = pts[i][0], az = pts[i][1], bx = pts[i + 1][0], bz = pts[i + 1][1];
    var dx = bx - ax, dz = bz - az, len = Math.hypot(dx, dz);
    if (len < 0.05) continue;
    var nx = -dz / len * width * 0.5, nz = dx / len * width * 0.5;
    var a1x = ax - nx, a1z = az - nz, a2x = ax + nx, a2z = az + nz;
    var b1x = bx - nx, b1z = bz - nz, b2x = bx + nx, b2z = bz + nz;
    var a1y = heightAt(a1x, a1z) + yOff, a2y = heightAt(a2x, a2z) + yOff;
    var b1y = heightAt(b1x, b1z) + yOff, b2y = heightAt(b2x, b2z) + yOff;
    var k = shade ? 0.94 + 0.06 * Math.sin(ax * 0.11 + az * 0.07) : 1;
    var r = rgb[0] * k, g = rgb[1] * k, b = rgb[2] * k;
    dst.pos.push(a1x, a1y, a1z, a2x, a2y, a2z, b2x, b2y, b2z);
    dst.pos.push(a1x, a1y, a1z, b2x, b2y, b2z, b1x, b1y, b1z);
    for (var v = 0; v < 6; v++) dst.col.push(r, g, b);
  }
}
function emptyBatch() { return { pos: [], col: [] }; }

(function buildRoads() {
  var st = emptyBatch(), i;
  for (i = 0; i < ROADS.length; i++) ribbon(st, ROADS[i].pts, roadWidth(ROADS[i].cls), roadColor(ROADS[i].cls), 0.6, true);
  var m = meshFrom(st.pos, st.col, matRoad);
  m.name = 'roads';
  m.receiveShadow = true;
  scene.add(m);

  var ln = emptyBatch();
  for (i = 0; i < ROADS.length; i++) {
    var cl = ROADS[i].cls;
    if (cl === 'trunk' || cl === 'primary' || cl === 'motorway') ribbon(ln, ROADS[i].pts, 0.5, [0.85, 0.80, 0.55], 0.7, false);
  }
  if (ln.pos.length) scene.add(meshFrom(ln.pos, ln.col, new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.5 })));
})();

(function buildRails() {
  if (!RAILS.length) return;
  var bed = emptyBatch(), steel = emptyBatch(), i, j;
  for (i = 0; i < RAILS.length; i++) {
    ribbon(bed, RAILS[i], 7, [0.32, 0.29, 0.25], 0.30, true);
    for (var side = -1; side <= 1; side += 2) {
      var off = [];
      for (j = 0; j < RAILS[i].length; j++) {
        var a = RAILS[i][Math.max(0, j - 1)], b = RAILS[i][Math.min(RAILS[i].length - 1, j + 1)];
        var dx = b[0] - a[0], dz = b[1] - a[1], l = Math.hypot(dx, dz) || 1;
        off.push([RAILS[i][j][0] - dz / l * 1.6 * side, RAILS[i][j][1] + dx / l * 1.6 * side]);
      }
      ribbon(steel, off, 0.7, [0.62, 0.62, 0.66], 0.56, false);
    }
  }
  var rbm = meshFrom(bed.pos, bed.col, matRailBed); rbm.name = 'railbed'; scene.add(rbm);
  var rsm = meshFrom(steel.pos, steel.col, matSteel); rsm.name = 'railsteeel'; scene.add(rsm);
})();

(function buildRivers() {
  var i, st = emptyBatch();
  for (i = 0; i < RIVERS.length; i++) ribbon(st, RIVERS[i].pts, riverWidth(RIVERS[i].name), [0.13, 0.32, 0.42], 0.22, false);
  if (st.pos.length) { var rv = meshFrom(st.pos, st.col, matWater); rv.name = 'rivers'; scene.add(rv); }

  var wt = emptyBatch();
  for (i = 0; i < WATERS.length; i++) {
    var pts = WATERS[i], j;
    if (pts.length < 3 || pts.length > 60) continue;
    var bminx = 1e9, bmaxx = -1e9, bminz = 1e9, bmaxz = -1e9;
    for (j = 0; j < pts.length; j++) {
      if (pts[j][0] < bminx) bminx = pts[j][0];
      if (pts[j][0] > bmaxx) bmaxx = pts[j][0];
      if (pts[j][1] < bminz) bminz = pts[j][1];
      if (pts[j][1] > bmaxz) bmaxz = pts[j][1];
    }
    if (bmaxx - bminx > 150 || bmaxz - bminz > 150) continue;
    var contour = [];
    for (j = 0; j < pts.length; j++) contour.push(new THREE.Vector2(pts[j][0], pts[j][1]));
    var tris;
    try { tris = THREE.ShapeUtils.triangulateShape(contour, []); } catch (e) { tris = null; }
    if (!tris || !tris.length) continue;
    for (j = 0; j < tris.length; j++) {
      var t0 = pts[tris[j][0]], t1 = pts[tris[j][1]], t2 = pts[tris[j][2]];
      if (!t0 || !t1 || !t2) continue;
      wt.pos.push(t0[0], heightAt(t0[0], t0[1]) + 0.22, t0[1],
        t1[0], heightAt(t1[0], t1[1]) + 0.22, t1[1],
        t2[0], heightAt(t2[0], t2[1]) + 0.22, t2[1]);
      for (var v = 0; v < 3; v++) wt.col.push(0.14, 0.34, 0.44);
    }
  }
  if (wt.pos.length) { var wm = meshFrom(wt.pos, wt.col, matWater); wm.name = 'water'; scene.add(wm); }
})();

// ---- road proximity index (keeps buildings and trees off the carriageway)
var ROAD_CELL = 16, roadGrid = new Map();
(function indexRoads() {
  var i, j;
  for (i = 0; i < ROADS.length; i++) {
    var pts = ROADS[i].pts;
    for (j = 0; j < pts.length; j++) {
      var kx = Math.floor(pts[j][0] / ROAD_CELL), kz = Math.floor(pts[j][1] / ROAD_CELL);
      var key = kx + ':' + kz;
      var arr = roadGrid.get(key);
      if (!arr) { arr = []; roadGrid.set(key, arr); }
      arr.push(pts[j][0], pts[j][1]);
    }
  }
})();
function nearRoad(x, z, r) {
  var span = Math.ceil(r / ROAD_CELL);
  var cx = Math.floor(x / ROAD_CELL), cz = Math.floor(z / ROAD_CELL);
  for (var dz = -span; dz <= span; dz++) {
    for (var dx = -span; dx <= span; dx++) {
      var arr = roadGrid.get((cx + dx) + ':' + (cz + dz));
      if (!arr) continue;
      for (var i = 0; i < arr.length; i += 2) {
        if (Math.abs(arr[i] - x) < r && Math.abs(arr[i + 1] - z) < r) return true;
      }
    }
  }
  return false;
}

// ---- town buildings
var PALETTE = [0x9b8f7a, 0xa89a76, 0x87685a, 0xa3a39e, 0x75807c, 0xb8a884];
(function buildTowns() {
  var items = [], i, j;
  for (i = 0; i < PLACES.length; i++) {
    var pl = PLACES[i], cnt = 0, rad = 0;
    if (pl.kind === 'city') { cnt = 130; rad = 58; }
    else if (pl.kind === 'town') { cnt = 48; rad = 34; }
    else if (pl.kind === 'suburb' || pl.kind === 'neighbourhood') { cnt = 30; rad = 26; }
    else if (pl.kind === 'village') { cnt = 16; rad = 19; }
    if (!cnt) continue;
    var seed = 0, nm = pl.name;
    for (j = 0; j < nm.length; j++) seed = (seed * 31 + nm.charCodeAt(j)) & 0x7fffffff;
    var rnd = mulberry(seed || 7);
    for (j = 0; j < cnt; j++) {
      var ang = rnd() * Math.PI * 2, rr = Math.sqrt(rnd()) * rad;
      var px = pl.x + Math.cos(ang) * rr, pz = pl.z + Math.sin(ang) * rr;
      if (nearRoad(px, pz, 13)) continue;
      var w = 4.5 + rnd() * 6.5, d = 4.5 + rnd() * 5.5, h = 3 + rnd() * 8;
      if (pl.kind === 'city' && rnd() < 0.08) h = 14 + rnd() * 12;
      items.push([px, pz, w, h, d, rnd() * Math.PI, PALETTE[(rnd() * PALETTE.length) | 0]]);
    }
  }
  var geo = new THREE.BoxGeometry(1, 1, 1);
  var mesh = new THREE.InstancedMesh(geo, matBuilding, items.length);
  var m4 = new THREE.Matrix4(), q = new THREE.Quaternion(), sc = new THREE.Vector3(), pos = new THREE.Vector3();
  var col = new THREE.Color();
  for (i = 0; i < items.length; i++) {
    var it = items[i];
    q.setFromAxisAngle(new THREE.Vector3(0, 1, 0), it[5]);
    sc.set(it[2], it[3], it[4]);
    pos.set(it[0], heightAt(it[0], it[1]) + it[3] * 0.5, it[1]);
    m4.compose(pos, q, sc);
    mesh.setMatrixAt(i, m4);
    col.setHex(it[6]);
    mesh.setColorAt(i, col);
  }
  mesh.instanceMatrix.needsUpdate = true;
  if (mesh.instanceColor) mesh.instanceColor.needsUpdate = true;
  mesh.name = 'buildings';
  mesh.castShadow = true;
  mesh.receiveShadow = true;
  mesh.frustumCulled = false;
  scene.add(mesh);
})();

function mulberry(a) {
  return function () {
    a |= 0; a = a + 0x6D2B79F5 | 0;
    var t = Math.imul(a ^ a >>> 15, 1 | a);
    t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t;
    return ((t ^ t >>> 14) >>> 0) / 4294967296;
  };
}

// ---- trees
(function buildTrees() {
  var rnd = mulberry(20260417), items = [], guard = 0;
  while (items.length < 1200 && guard < 8000) {
    guard++;
    var x = X0 + rnd() * (X1 - X0), z = Z0 + rnd() * (Z1 - Z0);
    if (nearRoad(x, z, 9)) continue;
    items.push([x, z, 0.7 + rnd() * 0.9, rnd()]);
  }
  var tg = new THREE.CylinderGeometry(0.32, 0.46, 5, 5);
  var cg = new THREE.ConeGeometry(3.1, 7.4, 6);
  var trunks = new THREE.InstancedMesh(tg, matTrunk, items.length);
  var crowns = new THREE.InstancedMesh(cg, matTree, items.length);
  var m4 = new THREE.Matrix4(), q = new THREE.Quaternion(), sc = new THREE.Vector3(), p = new THREE.Vector3();
  for (var i = 0; i < items.length; i++) {
    var it = items[i], y = heightAt(it[0], it[1]), s = it[2];
    q.identity();
    sc.set(s, s, s);
    p.set(it[0], y + 2.5 * s, it[1]);
    m4.compose(p, q, sc); trunks.setMatrixAt(i, m4);
    p.set(it[0], y + 6.2 * s, it[1]);
    m4.compose(p, q, sc); crowns.setMatrixAt(i, m4);
  }
  trunks.instanceMatrix.needsUpdate = true;
  crowns.instanceMatrix.needsUpdate = true;
  crowns.frustumCulled = false; trunks.frustumCulled = false;
  trunks.name='trunks'; crowns.name='crowns'; scene.add(trunks); scene.add(crowns);
})();

// ---- street lamps (positions used by the dynamic light pool)
var LAMPS = [];
(function buildLamps() {
  var i, j;
  for (i = 0; i < ROADS.length; i++) {
    var r = ROADS[i];
    if (r.cls !== 'trunk' && r.cls !== 'primary' && r.cls !== 'secondary') continue;
    var acc = 0;
    for (j = 0; j < r.pts.length - 1; j++) {
      var a = r.pts[j], b = r.pts[j + 1];
      var dx = b[0] - a[0], dz = b[1] - a[1], len = Math.hypot(dx, dz);
      if (len < 0.001) continue;
      acc += len;
      if (acc < 70) continue;
      acc = 0;
      var nx = -dz / len, nz = dx / len, w = roadWidth(r.cls) * 0.5 + 1.6;
      LAMPS.push([b[0] + nx * w, heightAt(b[0] + nx * w, b[1] + nz * w), b[1] + nz * w]);
    }
  }
  var pg = new THREE.CylinderGeometry(0.16, 0.22, 9, 5);
  var hg = new THREE.BoxGeometry(1.6, 0.4, 0.7);
  var poles = new THREE.InstancedMesh(pg, matTrunk, LAMPS.length);
  var heads = new THREE.InstancedMesh(hg, matLampHead, LAMPS.length);
  var m4 = new THREE.Matrix4(), q = new THREE.Quaternion(), one = new THREE.Vector3(1, 1, 1), p = new THREE.Vector3();
  for (i = 0; i < LAMPS.length; i++) {
    q.identity();
    p.set(LAMPS[i][0], LAMPS[i][1] + 4.5, LAMPS[i][2]); m4.compose(p, q, one); poles.setMatrixAt(i, m4);
    p.set(LAMPS[i][0], LAMPS[i][1] + 8.9, LAMPS[i][2]); m4.compose(p, q, one); heads.setMatrixAt(i, m4);
  }
  poles.instanceMatrix.needsUpdate = true; heads.instanceMatrix.needsUpdate = true;
  poles.frustumCulled = false; heads.frustumCulled = false;
  scene.add(poles); scene.add(heads);
})();

var lampLights = [];
(function makeLampLights() {
  for (var i = 0; i < 6; i++) {
    var l = new THREE.PointLight(0xffb457, 0, 46, 1.8);
    l.position.set(0, -500, 0);
    scene.add(l);
    lampLights.push(l);
  }
})();

// ---- landmark structures (merged boxes)
var LM = { pos: [], col: [] };
function lmBox(x, y, z, w, h, d, hex, emissive) {
  var b = new THREE.BoxGeometry(w, h, d);
  b.translate(x, y + h * 0.5, z);
  var p = b.attributes.position.array, n = b.attributes.normal.array;
  var c = new THREE.Color(hex);
  var i;
  for (i = 0; i < p.length; i += 3) {
    LM.pos.push(p[i], p[i + 1], p[i + 2]);
    LM.col.push(c.r, c.g, c.b);
  }
  return b;
}
function lmAt(anchor, fn) { fn(anchor.x, anchor.y, anchor.z); }
(function landmarks() {
  // Katihar Junction station + goods platform
  lmAt(A.jct, function (x, y, z) {
    lmBox(x, y, z, 26, 0.8, 13, 0x8c8a80);
    lmBox(x, y, z - 7.5, 20, 7, 9, 0xb8ad94);
    lmBox(x, y + 7.0, z - 7.5, 22, 0.7, 11, 0x61524a);
    lmBox(x, y, z - 3.0, 7, 4, 0.5, 0x33383d);
  });
  // Bazar Samiti market sheds
  lmAt(A.bazar_samiti, function (x, y, z) {
    for (var i = 0; i < 4; i++) {
      var ox = -18 + i * 12;
      lmBox(x + ox, y + 3.2, z, 9, 0.5, 14, 0x706054);
      lmBox(x + ox - 3.6, y, z - 6, 0.5, 3.4, 0.5, 0x59554e);
      lmBox(x + ox + 3.6, y, z + 6, 0.5, 3.4, 0.5, 0x59554e);
    }
    lmBox(x + 28, y, z - 10, 10, 6, 8, 0x94826b);
  });
  // Mirchaibari substation
  lmAt(A.mirchaibari, function (x, y, z) {
    for (var i = 0; i < 3; i++) {
      var ox = -14 + i * 14;
      lmBox(x + ox, y, z, 1, 16, 1, 0x4c4f54);
      lmBox(x + ox, y + 15, z, 9, 0.8, 0.8, 0x43464a);
    }
    lmBox(x, y, z + 9, 6, 4, 4, 0x6b7066);
    lmBox(x, y + 6.5, z + 9, 1.2, 1.2, 1.2, 0xff5a40);
  });
  // Manihari Ghat steps, jetty, boats
  lmAt(A.manihari_ghat, function (x, y, z) {
    for (var i = 0; i < 5; i++) lmBox(x, y - 0.3 * i, z + 3 + i * 2.2, 22, 0.6, 2.2, 0x99948a);
    lmBox(x, y + 0.5, z + 18, 3, 1, 26, 0x59473a);
    lmBox(x - 16, y, z - 2, 8, 3.2, 6, 0x8c7a61);
    for (var b2 = 0; b2 < 3; b2++) lmBox(x + 8 + b2 * 5, y + 0.6, z + 22, 3, 1, 9, 0x4c5766);
  });
  // Kursela bridge on the NH-31 corridor
  lmAt(A.kursela, function (x, y, z) {
    lmBox(x, y + 7, z, 9, 1.2, 190, 0x70707a);
    for (var i = 0; i < 7; i++) lmBox(x, y, z - 85 + i * 28, 6, 7, 3, 0x616166);
    lmBox(x - 4.4, y + 8.6, z, 1, 2.4, 190, 0x8c8c94);
    lmBox(x + 4.4, y + 8.6, z, 1, 2.4, 190, 0x8c8c94);
  });
  // Barsoi cold storage
  lmAt(A.barsoi, function (x, y, z) {
    lmBox(x, y, z, 40, 12, 26, 0x857f78);
    lmBox(x, y + 12, z, 41, 0.8, 27, 0x4d4d4f);
    lmBox(x, y, z + 13.2, 9, 7, 0.6, 0x383d42);
    lmBox(x - 8, y + 9.5, z + 13.2, 2, 0.8, 0.4, 0xff4d38);
  });
  // Purnia checkpoint
  lmAt(A.purnia, function (x, y, z) {
    lmBox(x - 7, y, z, 4, 3, 4, 0xb2a88c);
    lmBox(x, y + 4.2, z, 12, 0.5, 0.4, 0x404040);
    lmBox(x - 7, y, z, 1, 4.4, 1, 0x4c4c50);
  });
  var mesh = meshFrom(LM.pos, LM.col, new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.8, metalness: 0.05 }));
  mesh.name = 'landmarks'; mesh.castShadow = true; mesh.receiveShadow = true;
  scene.add(mesh);
})();

// town name labels
var labels = [];
(function townLabels() {
  var list = [['KATIHAR JUNCTION', A.jct], ['MIRCHAIBARI', A.mirchaibari], ['BAZAR SAMITI', A.bazar_samiti],
  ['MANIHARI GHAT', A.manihari_ghat], ['KURSELA', A.kursela], ['KORHA', A.korha],
  ['PRANPUR', A.pranpur], ['BARSOI', A.barsoi], ['PURNIA', A.purnia]];
  for (var i = 0; i < list.length; i++) {
    var cv = document.createElement('canvas');
    cv.width = 512; cv.height = 128;
    var g = cv.getContext('2d');
    g.font = '700 56px -apple-system,Segoe UI,Roboto,sans-serif';
    g.textAlign = 'center'; g.textBaseline = 'middle';
    g.fillStyle = 'rgba(0,0,0,.55)';
    g.fillText(list[i][0], 256, 66);
    g.fillStyle = 'rgba(255,236,200,.96)';
    g.fillText(list[i][0], 256, 64);
    var tex = new THREE.CanvasTexture(cv);
    tex.colorSpace = THREE.SRGBColorSpace;
    var sp = new THREE.Sprite(new THREE.SpriteMaterial({ map: tex, transparent: true, depthWrite: false, fog: false }));
    var p = list[i][1];
    sp.position.set(p.x, p.y + 34, p.z);
    sp.scale.set(120, 30, 1);
    scene.add(sp);
    labels.push(sp);
  }
})();

// ---------------------------------------------------------------- actors
var player = {
  group: new THREE.Group(), legs: [], arms: [], phase: 0,
  x: A.jct.x + 15.7, z: A.jct.z + 114.2, yaw: 0, wish: { x: 0, z: 0 },
  sprinting: false, active: true, speed: 0
};
(function buildPlayer() {
  var jacket = 0x2a2f38, jeans = 0x222834, skin = 0x8c6650;
  function box(w, h, d, hex, x, y, z, parent) {
    var m = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), new THREE.MeshStandardMaterial({ color: hex, roughness: 0.72 }));
    m.position.set(x, y, z); m.castShadow = true;
    (parent || player.group).add(m);
    return m;
  }
  box(0.62, 0.78, 0.38, jacket, 0, 1.20, 0);
  box(0.66, 0.22, 0.42, 0x1b1f26, 0, 0.86, 0);
  box(0.30, 0.32, 0.30, skin, 0, 1.72, 0);
  box(0.34, 0.10, 0.36, 0x1b1f26, 0, 1.90, 0);
  box(0.18, 0.24, 0.12, 0x171a20, -0.30, 1.36, -0.20);
  var l = new THREE.Group(); l.position.set(-0.15, 0.86, 0); player.group.add(l);
  box(0.22, 0.86, 0.24, jeans, 0, -0.43, 0, l);
  var r = new THREE.Group(); r.position.set(0.15, 0.86, 0); player.group.add(r);
  box(0.22, 0.86, 0.24, jeans, 0, -0.43, 0, r);
  var al = new THREE.Group(); al.position.set(-0.40, 1.50, 0); player.group.add(al);
  box(0.16, 0.62, 0.20, jacket, 0, -0.31, 0, al);
  var ar = new THREE.Group(); ar.position.set(0.40, 1.50, 0); player.group.add(ar);
  box(0.16, 0.62, 0.20, jacket, 0, -0.31, 0, ar);
  player.legs = [l, r]; player.arms = [al, ar];
  player.group.position.set(player.x, heightAt(player.x, player.z) + 1.0, player.z);
  scene.add(player.group);
})();

function makeVehicle(kind) {
  var g = new THREE.Group();
  var wheels = [], lights = [];
  var wheelR = kind === 'bike' ? 0.34 : (kind === 'auto' ? 0.30 : 0.45);
  function box(w, h, d, hex, x, y, z, emissive) {
    var mat = new THREE.MeshStandardMaterial({ color: hex, roughness: 0.42, metalness: 0.3 });
    if (emissive) { mat.emissive = new THREE.Color(hex); mat.emissiveIntensity = 2.4; }
    var m = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), mat);
    m.position.set(x, y, z); m.castShadow = true; g.add(m);
    return m;
  }
  function wheel(x, y, z) {
    var pivot = new THREE.Group(); pivot.position.set(x, y, z); g.add(pivot);
    var m = new THREE.Mesh(new THREE.CylinderGeometry(wheelR, wheelR, 0.28, 10),
      new THREE.MeshStandardMaterial({ color: 0x0e0e11, roughness: 0.9 }));
    m.rotation.z = Math.PI / 2; pivot.add(m); wheels.push(pivot);
  }
  if (kind === 'bike') {
    box(0.42, 0.42, 1.9, 0x22242a, 0, 0.78, 0);
    box(0.34, 0.30, 0.8, 0x8a1f1f, 0, 1.06, -0.1);
    box(0.16, 0.30, 0.16, 0x2a2c33, 0, 1.22, 0.55);
    wheel(0, 0.34, 0.78); wheel(0, 0.34, -0.78);
  } else if (kind === 'auto') {
    box(1.55, 1.10, 2.4, 0x1a5c33, 0, 0.85, 0);
    box(1.50, 0.90, 1.1, 0x1e6638, 0, 1.75, -0.35);
    box(1.30, 0.55, 0.10, 0x8c9bab, 0, 1.80, 0.25);
    wheel(-0.75, 0.30, 0.85); wheel(0.75, 0.30, 0.85); wheel(0, 0.30, -0.95);
  } else {
    box(2.10, 0.85, 4.5, 0x33373d, 0, 0.85, 0);
    box(1.95, 0.80, 2.5, 0x2a2e34, 0, 1.65, -0.2);
    box(1.85, 0.55, 0.10, 0x6a7f92, 0, 1.70, 1.05);
    box(2.12, 0.30, 4.52, 0x1c1f24, 0, 0.42, 0);
    box(0.55, 0.22, 0.14, 0xfff3d0, -0.62, 0.95, 2.28, true);
    box(0.55, 0.22, 0.14, 0xfff3d0, 0.62, 0.95, 2.28, true);
    wheel(-1.02, 0.45, 1.45); wheel(1.02, 0.45, 1.45);
    wheel(-1.02, 0.45, -1.45); wheel(1.02, 0.45, -1.45);
  }
  for (var s = -1; s <= 1; s += 2) {
    var holder = new THREE.Group();
    holder.position.set(s * (kind === 'bike' ? 0.22 : 0.62), 0.95, 2.30);
    holder.rotation.y = Math.PI;
    g.add(holder);
    var sl = new THREE.SpotLight(0xffe2b0, 0, 58, 0.42, 0.88, 1.1);
    sl.position.set(0, 0, 0);
    var tgt = new THREE.Object3D();
    tgt.position.set(0, -1.2, -30);
    holder.add(tgt);
    sl.target = tgt;
    holder.add(sl);
    lights.push(sl);
  }
  scene.add(g);
  return {
    kind: kind, group: g, wheels: wheels, lights: lights, wheelR: wheelR,
    speed: 0, heading: 0, steer: 0, lean: 0,
    maxSpeed: kind === 'bike' ? 34 : (kind === 'auto' ? 22 : 31),
    accel: kind === 'bike' ? 20 : (kind === 'auto' ? 11 : 15),
    turn: kind === 'bike' ? 2.0 : (kind === 'auto' ? 1.7 : 1.5),
    ai: false, aiPath: [], aiIdx: 0, aiSpeed: 22, lit: false
  };
}
function placeVehicle(v, x, z, heading) {
  v.group.position.set(x, heightAt(x, z), z);
  v.heading = heading; v.group.rotation.y = heading;
}
var VEHICLES = [];
(function spawn() {
  var defs = [['suv', A.jct.x + 8.0, A.jct.z + 107.0, 0.5], ['bike', A.jct.x + 22.0, A.jct.z + 118.0, 1.2],
  ['auto', A.bazar_samiti.x + 12, A.bazar_samiti.z + 6, 2.4],
  ['suv', A.manihari_ghat.x - 10, A.manihari_ghat.z + 8, 3.0],
  ['bike', A.kursela.x + 6, A.kursela.z - 10, 0.2]];
  for (var i = 0; i < defs.length; i++) {
    var v = makeVehicle(defs[i][0]);
    placeVehicle(v, defs[i][1], defs[i][2], defs[i][3]);
    VEHICLES.push(v);
  }
})();

// ---------------------------------------------------------------- weather
var MODE = 'golden';
var RAIN_N = 1800, rainPts = null, rainPos = null;
(function buildRain() {
  var g = new THREE.BufferGeometry(), arr = new Float32Array(RAIN_N * 3), i;
  for (i = 0; i < RAIN_N; i++) {
    arr[i * 3] = (Math.random() - 0.5) * 180;
    arr[i * 3 + 1] = Math.random() * 45;
    arr[i * 3 + 2] = (Math.random() - 0.5) * 180;
  }
  g.setAttribute('position', new THREE.Float32BufferAttribute(arr, 3));
  var m = new THREE.PointsMaterial({ color: 0xa9c4e0, size: 0.85, transparent: true, opacity: 0.62, sizeAttenuation: true, depthWrite: false });
  rainPts = new THREE.Points(g, m);
  rainPts.frustumCulled = false;
  rainPts.visible = false;
  scene.add(rainPts);
  rainPos = arr;
})();

function paintSky(top, mid, bot) {
  var grd = skyCtx.createLinearGradient(0, 0, 0, 256);
  grd.addColorStop(0, top);
  grd.addColorStop(0.55, mid);
  grd.addColorStop(1, bot);
  skyCtx.fillStyle = grd;
  skyCtx.fillRect(0, 0, 4, 256);
  skyTex.needsUpdate = true;
}
function setMode(name, silent) {
  MODE = name;
  var chips = document.querySelectorAll('#modes button');
  for (var i = 0; i < chips.length; i++) chips[i].classList.toggle('on', chips[i].dataset.mode === name);
  if (name === 'monsoon') {
    sun.color.setHex(0xb9c8dc); sun.intensity = 1.25;
    sun.position.set(-120, 190, 90);
    hemi.color.setHex(0x9fb4cc); hemi.groundColor.setHex(0x4a4a44); hemi.intensity = 1.15;
    fog.color.setHex(0x8a929c); fog.density = 0.0042;
    paintSky('#3d4753', '#7d8792', '#8a929c');
    renderer.toneMappingExposure = 0.95;
    rainPts.visible = true;
  } else if (name === 'night') {
    sun.color.setHex(0x9db2ee); sun.intensity = 1.0;
    sun.position.set(-160, 120, -150);
    hemi.color.setHex(0x41578a); hemi.groundColor.setHex(0x1a2130); hemi.intensity = 1.45;
    fog.color.setHex(0x101827); fog.density = 0.0032;
    paintSky('#050810', '#0d1522', '#101827');
    renderer.toneMappingExposure = 1.35;
    rainPts.visible = false;
  } else {
    sun.color.setHex(0xffc178); sun.intensity = 2.35;
    sun.position.set(150, 105, 190);
    hemi.color.setHex(0xbfd4ff); hemi.groundColor.setHex(0x5a4a33); hemi.intensity = 1.0;
    fog.color.setHex(0xd9a468); fog.density = 0.0018;
    paintSky('#33538a', '#e8a34e', '#d9a468');
    renderer.toneMappingExposure = 1.05;
    rainPts.visible = false;
  }
  var lampsOn = name !== 'golden';
  for (var j = 0; j < lampLights.length; j++) lampLights[j].intensity = 0;
  matLampHead.emissiveIntensity = lampsOn ? 2.6 : 0.35;
  for (var v = 0; v < VEHICLES.length; v++) setLights(VEHICLES[v], lampsOn);
  if (driving) setLights(driving, true);
  if (!silent && hud.toastEl) toast(name.toUpperCase() + ' MODE');
}
function setLights(v, on) {
  v.lit = on;
  for (var i = 0; i < v.lights.length; i++) v.lights[i].intensity = on ? 95 : 0;
}

// ---------------------------------------------------------------- camera rig
var cam = { yaw: 0, pitch: 0.34, dist: 9.5, targetDist: 9.5, pos: new THREE.Vector3(), ready: false, shake: 0 };
function camFocus() {
  return driving ? driving.group.position : player.group.position;
}
function updateCamera(dt) {
  if (cut.playing) return;
  cam.dist += (cam.targetDist - cam.dist) * Math.min(1, dt * 5);
  var f = camFocus();
  var fx = f.x, fy = f.y + (driving ? 2.4 : 1.5), fz = f.z;
  var ce = Math.cos(cam.pitch), se = Math.sin(cam.pitch);
  var wx = fx + Math.sin(cam.yaw) * ce * cam.dist;
  var wy = fy + se * cam.dist;
  var wz = fz + Math.cos(cam.yaw) * ce * cam.dist;
  var g = heightAt(wx, wz) + 1.6;
  if (wy < g) wy = g;
  if (!cam.ready) { cam.pos.set(wx, wy, wz); cam.ready = true; }
  var k = Math.min(1, dt * 7);
  cam.pos.x += (wx - cam.pos.x) * k;
  cam.pos.y += (wy - cam.pos.y) * k;
  cam.pos.z += (wz - cam.pos.z) * k;
  var sh = cam.shake;
  camera.position.set(cam.pos.x + (Math.random() - 0.5) * sh, cam.pos.y + (Math.random() - 0.5) * sh, cam.pos.z + (Math.random() - 0.5) * sh);
  cam.shake = Math.max(0, sh - dt * 2.2);
  camera.lookAt(fx, fy, fz);
  var wantFov = 68 + Math.max(-6, Math.min(12, (cam.dist - 9.5) * 0.9));
  camera.fov += (wantFov - camera.fov) * Math.min(1, dt * 4);
  camera.updateProjectionMatrix();
}

// ---------------------------------------------------------------- HUD + input
var hud = {
  chapter: document.getElementById('chapter'), objective: document.getElementById('objective'),
  spk: document.getElementById('spk'), line: document.getElementById('line'),
  sub: document.getElementById('sub'), title: document.getElementById('title'),
  toastEl: document.getElementById('toast'), prompt: document.getElementById('prompt'),
  speed: document.getElementById('speed'), fps: document.getElementById('fps'),
  joy: document.getElementById('joy'), joybase: document.getElementById('joybase'), knob: document.getElementById('knob'),
  lbTop: document.getElementById('lb-top'), lbBot: document.getElementById('lb-bot'),
  radar: document.getElementById('radar'), loader: document.getElementById('loader'),
  bSprint: document.getElementById('b-sprint'), bEnter: document.getElementById('b-enter'),
  bLight: document.getElementById('b-light'), bCam: document.getElementById('b-cam'),
  bSkip: document.getElementById('b-skip')
};
var rctx = hud.radar.getContext('2d');
var toastT = 0, titleT = 0;
function toast(msg) { hud.toastEl.textContent = msg; hud.toastEl.style.opacity = 1; toastT = 3.0; }
function showTitle(main, sub) {
  hud.title.querySelector('h1').textContent = main;
  hud.title.querySelector('p').textContent = sub;
  hud.title.style.opacity = 0.86; titleT = 2.4;
}
function setObjective(t) { hud.objective.textContent = t; }
function setChapter(c, s) { hud.chapter.textContent = c; hud.objective.textContent = s; }
function setSubtitle(sp, line) {
  hud.spk.textContent = sp || '';
  hud.line.textContent = line || '';
  hud.sub.style.opacity = line ? 1 : 0;
}
var joy = { active: false, id: -1, base: { x: 0, y: 0 }, val: { x: 0, y: 0 }, cx: 0, cy: 0 };
var look = { id: -1, x: 0, y: 0, id2: -1, pinch: 0 };
var sprintHeld = false;

function setupInput() {
  var el = document.body;
  el.addEventListener('pointerdown', function (e) {
    if (e.target.closest && e.target.closest('button')) return;
    var w = window.innerWidth, h = window.innerHeight;
    if (cut.playing && e.clientX < w * 0.5 && e.clientY > h * 0.3) { /* allow joystick off during cutscene */ }
    if (e.clientX < w * 0.46 && e.clientY > h * 0.28 && !cut.playing) {
      if (joy.id < 0) {
        joy.id = e.pointerId; joy.active = true;
        joy.cx = e.clientX; joy.cy = e.clientY;
        var r = 150;
        hud.joybase.style.display = 'block';
        hud.joybase.style.left = (joy.cx - r / 2) + 'px';
        hud.joybase.style.top = (joy.cy - r / 2) + 'px';
      }
    } else if (!cut.playing) {
      if (look.id < 0) { look.id = e.pointerId; look.x = e.clientX; look.y = e.clientY; }
      else if (look.id2 < 0) { look.id2 = e.pointerId; look.pinch = Math.hypot(e.clientX - look.x, e.clientY - look.y); }
    }
  }, { passive: true });

  el.addEventListener('pointermove', function (e) {
    if (e.pointerId === joy.id) {
      var dx = e.clientX - joy.cx, dy = e.clientY - joy.cy;
      var len = Math.hypot(dx, dy), R = 75;
      if (len > R) { dx = dx / len * R; dy = dy / len * R; }
      joy.val.x = dx / R; joy.val.y = dy / R;
      hud.knob.style.transform = 'translate(' + dx + 'px,' + dy + 'px)';
    } else if (e.pointerId === look.id) {
      var rx = e.clientX - look.x, ry = e.clientY - look.y;
      look.x = e.clientX; look.y = e.clientY;
      cam.yaw -= rx * 0.006;
      cam.pitch = Math.max(0.02, Math.min(1.30, cam.pitch + ry * 0.0045));
    } else if (e.pointerId === look.id2) {
      var d = Math.hypot(e.clientX - look.x, e.clientY - look.y);
      cam.targetDist = Math.max(4, Math.min(30, cam.targetDist + (look.pinch - d) * 0.06));
      look.pinch = d;
    }
  }, { passive: true });

  function up(e) {
    if (e.pointerId === joy.id) {
      joy.id = -1; joy.active = false; joy.val.x = 0; joy.val.y = 0;
      hud.knob.style.transform = 'translate(0,0)';
      hud.joybase.style.display = 'none';
    }
    if (e.pointerId === look.id) look.id = -1;
    if (e.pointerId === look.id2) look.id2 = -1;
  }
  el.addEventListener('pointerup', up, { passive: true });
  el.addEventListener('pointercancel', up, { passive: true });

  // buttons
  function hold(btn, on, off) {
    btn.addEventListener('pointerdown', function (e) { e.preventDefault(); e.stopPropagation(); btn.classList.add('on'); on(); });
    var end = function (e) { btn.classList.remove('on'); if (off) off(); };
    btn.addEventListener('pointerup', end); btn.addEventListener('pointercancel', end);
    btn.addEventListener('pointerleave', end);
  }
  hold(hud.bSprint, function () { sprintHeld = true; if (player) player.sprinting = true; }, function () { sprintHeld = false; player.sprinting = false; });
  hud.bEnter.addEventListener('pointerdown', function (e) { e.preventDefault(); e.stopPropagation(); toggleVehicle(); });
  hud.bLight.addEventListener('pointerdown', function (e) { e.preventDefault(); e.stopPropagation(); honk(); });
  hud.bCam.addEventListener('pointerdown', function (e) {
    e.preventDefault(); e.stopPropagation();
    cam.targetDist = cam.targetDist > 16 ? 8.5 : (cam.targetDist > 11 ? 20 : 13);
  });
  hud.bSkip.addEventListener('pointerdown', function (e) { e.preventDefault(); e.stopPropagation(); cut.skip = true; });
  var chips = document.querySelectorAll('#modes button');
  for (var i = 0; i < chips.length; i++) {
    chips[i].addEventListener('pointerdown', function (e) {
      e.preventDefault(); e.stopPropagation(); setMode(this.dataset.mode);
    });
  }
  window.addEventListener('keydown', function (e) {
    if (e.repeat) return;
    if (e.key === 'e' || e.key === 'E') toggleVehicle();
    if (e.key === 'h' || e.key === 'H') honk();
    if (e.key === 'c' || e.key === 'C') cam.targetDist = cam.targetDist > 16 ? 8.5 : 20;
    if (e.key === ' ') { cut.skip = true; }
    if (e.key === '1') setMode('golden');
    if (e.key === '2') setMode('monsoon');
    if (e.key === '3') setMode('night');
  });
  window.addEventListener('resize', function () {
    renderer.setSize(window.innerWidth, window.innerHeight, false);
    camera.aspect = window.innerWidth / window.innerHeight;
    camera.updateProjectionMatrix();
  });
}
var keys = {};
window.addEventListener('keydown', function (e) { keys[e.key.toLowerCase()] = true; });
window.addEventListener('keyup', function (e) { keys[e.key.toLowerCase()] = false; });

var actx = null;
function honk() {
  try {
    if (!actx) actx = new (window.AudioContext || window.webkitAudioContext)();
    var o1 = actx.createOscillator(), o2 = actx.createOscillator(), g = actx.createGain();
    o1.type = 'square'; o1.frequency.value = 392; o2.type = 'square'; o2.frequency.value = 494;
    g.gain.value = 0.05;
    o1.connect(g); o2.connect(g); g.connect(actx.destination);
    var t = actx.currentTime;
    g.gain.setValueAtTime(0.05, t); g.gain.exponentialRampToValueAtTime(0.001, t + 0.28);
    o1.start(t); o2.start(t); o1.stop(t + 0.3); o2.stop(t + 0.3);
  } catch (err) { /* audio is optional */ }
  toast('HORN');
}

// ---------------------------------------------------------------- vehicles / player logic
var driving = null;
function toggleVehicle() {
  if (cut.playing) return;
  if (driving) {
    var fx = Math.sin(driving.heading + 1.6) * 3.4, fz = Math.cos(driving.heading + 1.6) * 3.4;
    player.x = driving.group.position.x + fx; player.z = driving.group.position.z + fz;
    player.group.position.set(player.x, heightAt(player.x, player.z) + 1.0, player.z);
    player.group.visible = true; player.active = true;
    setLights(driving, MODE !== 'golden');
    driving = null;
    hud.bEnter.textContent = 'ENTER';
    hud.speed.style.opacity = 0;
    toast('ON FOOT');
    return;
  }
  var best = null, bd = 7.5;
  for (var i = 0; i < VEHICLES.length; i++) {
    var d = VEHICLES[i].group.position.distanceTo(player.group.position);
    if (d < bd) { bd = d; best = VEHICLES[i]; }
  }
  if (!best) { toast('NO VEHICLE NEARBY'); return; }
  driving = best;
  player.active = false; player.group.visible = false;
  setLights(best, true);
  cam.yaw = best.heading;
  cam.ready = false;
  hud.bEnter.textContent = 'EXIT';
  toast('DRIVING · ' + best.kind.toUpperCase());
}
function tickVehicle(v, dt, throttle, steerIn, braking) {
  if (braking) v.speed = approach(v.speed, 0, 34 * dt);
  else if (Math.abs(throttle) > 0.06) v.speed = approach(v.speed, throttle * v.maxSpeed, v.accel * dt);
  else v.speed = approach(v.speed, 0, 4 * dt);
  v.steer += (steerIn - v.steer) * Math.min(1, dt * 8);
  var grip = Math.max(0, Math.min(1, Math.abs(v.speed) / v.maxSpeed));
  v.heading += v.steer * v.turn * dt * (0.35 + 0.65 * grip) * (v.speed >= 0 ? 1 : -1);
  v.group.position.x += Math.sin(v.heading) * v.speed * dt;
  v.group.position.z += Math.cos(v.heading) * v.speed * dt;
  v.group.position.y = heightAt(v.group.position.x, v.group.position.z);
  v.group.rotation.y = v.heading;
  v.lean += (-v.steer * 0.07 * grip - v.lean) * Math.min(1, dt * 6);
  v.group.rotation.z = v.lean;
  for (var i = 0; i < v.wheels.length; i++) v.wheels[i].rotation.x += v.speed * dt / v.wheelR;
}
function tickAI(v, dt) {
  if (!v.aiPath.length) { tickVehicle(v, dt, 0, 0, true); return; }
  var goal = v.aiPath[Math.min(v.aiIdx, v.aiPath.length - 1)];
  var dx = goal.x - v.group.position.x, dz = goal.z - v.group.position.z;
  if (Math.hypot(dx, dz) < 14) { v.aiIdx = Math.min(v.aiIdx + 1, v.aiPath.length - 1); goal = v.aiPath[v.aiIdx]; dx = goal.x - v.group.position.x; dz = goal.z - v.group.position.z; }
  var want = Math.atan2(dx, dz);
  var diff = wrap(want - v.heading);
  var steerIn = Math.max(-1, Math.min(1, diff * 1.6));
  var throttle = Math.max(0.15, Math.min(1, 1 - Math.abs(diff) * 0.9));
  v.speed = approach(v.speed, v.aiSpeed * throttle, v.accel * dt);
  v.steer += (steerIn - v.steer) * Math.min(1, dt * 6);
  v.heading += v.steer * v.turn * dt * 1.1;
  v.group.position.x += Math.sin(v.heading) * v.speed * dt;
  v.group.position.z += Math.cos(v.heading) * v.speed * dt;
  v.group.position.y = heightAt(v.group.position.x, v.group.position.z);
  v.group.rotation.y = v.heading;
  for (var i = 0; i < v.wheels.length; i++) v.wheels[i].rotation.x += v.speed * dt / v.wheelR;
}
function approach(a, b, d) { return a < b ? Math.min(a + d, b) : Math.max(a - d, b); }
function wrap(a) { while (a > Math.PI) a -= Math.PI * 2; while (a < -Math.PI) a += Math.PI * 2; return a; }

function updatePlayer(dt) {
  if (!player.active) return;
  var vx = joy.val.x, vy = joy.val.y;
  if (keys['w'] || keys['arrowup']) vy = -1;
  if (keys['s'] || keys['arrowdown']) vy = 1;
  if (keys['a'] || keys['arrowleft']) vx = -1;
  if (keys['d'] || keys['arrowright']) vx = 1;
  var len = Math.hypot(vx, vy);
  if (len > 1) { vx /= len; vy /= len; }
  var fx = -Math.sin(cam.yaw), fz = -Math.cos(cam.yaw);
  var rx = Math.cos(cam.yaw), rz = -Math.sin(cam.yaw);
  var wx = fx * (-vy) + rx * vx, wz = fz * (-vy) + rz * vx;
  var sp = player.sprinting ? 13.5 : 6.5;
  var k = Math.min(1, dt * 12);
  player.speed += (Math.hypot(wx, wz) * sp - player.speed) * k;
  if (player.speed > 0.05) {
    player.x += wx * player.speed * dt * (Math.hypot(wx, wz) > 0.01 ? 1 / Math.hypot(wx, wz) : 0);
    player.z += wz * player.speed * dt * (Math.hypot(wx, wz) > 0.01 ? 1 / Math.hypot(wx, wz) : 0);
  }
  player.group.position.x = player.x;
  player.group.position.z = player.z;
  player.group.position.y = heightAt(player.x, player.z) + 1.0;
  if (Math.hypot(wx, wz) > 0.05) {
    var face = Math.atan2(wx, wz);
    player.group.rotation.y += wrap(face - player.group.rotation.y) * Math.min(1, dt * 10);
  }
  var amp = Math.min(1, player.speed / 13.5);
  player.phase += dt * (6 + 9 * amp);
  var sw = Math.sin(player.phase) * 0.9 * amp;
  player.legs[0].rotation.x = sw; player.legs[1].rotation.x = -sw;
  player.arms[0].rotation.x = -sw * 0.8; player.arms[1].rotation.x = sw * 0.8;
}

// ---------------------------------------------------------------- story
function shot(a, b, look, dur, fov, sp, sub) {
  return { from: a, to: b, look: look, dur: dur, fov: fov || 58, sp: sp || '', sub: sub || '' };
}
function V(x, y, z) { return new THREE.Vector3(x, y, z); }
function at(a, dx, dy, dz) { return V(a.x + dx, a.y + dy, a.z + dz); }
function anchorV(name) { return A[name].clone(); }

function buildStory() {
  var jct = A.jct, mir = A.mirchaibari, ghat = A.manihari_ghat, kur = A.kursela, bar = A.barsoi, pur = A.purnia;
  return [
    {
      title: 'CH 1 · MIDNIGHT CARGO', place: 'Katihar Junction', mode: 'golden',
      intro: [
        shot(at(jct, -110, 78, -130), at(jct, -46, 34, -58), at(jct, 0, 8, 0), 5.0, 64, 'NARRATOR',
          'Katihar Junction, 01:40. The last rake of the night is not on the timetable.'),
        shot(at(jct, 34, 11, 28), at(jct, 12, 5, 12), at(jct, 0, 3.5, 0), 3.8, 46, 'RATHI (undercover)',
          'Eleven containers sealed at Bhagalpur. Nine on the manifest.'),
        shot(at(jct, 18, 5.0, -20), at(jct, 9, 3.4, -15), at(jct, 0, 2.4, -4), 3.6, 40, 'YARD HANDLER',
          'This rake leaves at two, sahab. With you or without you.'),
        shot(at(jct, 0, 60, 74), at(jct, 0, 26, 40), at(jct, 0, 4, 0), 3.4, 70, '',
          'Find the goods yard. Do not let it roll.')
      ],
      steps: [
        { kind: 'reach', at: 'jct', r: 20, text: 'Reach the goods yard at Katihar Junction' },
        {
          kind: 'cutscene', shots: [
            shot(at(jct, -15, 3.6, -24), at(jct, -8, 3.0, -17), at(jct, 0, 2.4, -6), 2.8, 42, 'COURIER',
              'Kaun ho tum? Get him off the rake! Go, go, go!'),
            shot(at(jct, 14, 8, 22), at(jct, 30, 5, 40), at(jct, 30, 2, 46), 2.4, 52, 'RATHI',
              'Control, cargo is running east on a bike. I am on it.')
          ]
        },
        { kind: 'chase', from: 'jct', path: ['mirchaibari'], speed: 21, r: 19, text: 'Run down the fleeing courier before Mirchaibari' },
        { kind: 'toast', text: 'LEAD RECOVERED — MIRCHAIBARI SUBSTATION' }
      ],
      outro: [
        shot(at(mir, -40, 26, -52), at(mir, -18, 12, -26), at(mir, 0, 8, 0), 3.6, 56, 'RATHI',
          'A substation receipt inside a cargo manifest. Somebody is buying darkness.'),
        shot(at(mir, 0, 40, 46), at(mir, 0, 16, 22), at(mir, 0, 9, 0), 2.8, 66, 'NARRATOR', 'Chapter 2 — Manihari Ghat.')
      ]
    },
    {
      title: 'CH 2 · GHAT AT FIRST LIGHT', place: 'Manihari Ghat', mode: 'golden',
      intro: [
        shot(at(ghat, -80, 42, 90), at(ghat, -30, 16, 40), at(ghat, 0, 4, 12), 4.4, 62, 'NARRATOR',
          'Manihari Ghat. The Ganga carries more than sand at four in the morning.'),
        shot(at(ghat, 16, 5, 24), at(ghat, 6, 3, 12), at(ghat, 0, 2.4, 6), 3.2, 44, 'RATHI',
          'Six boats moored, three with their lights killed. Those three.')
      ],
      steps: [
        { kind: 'reach', at: 'manihari_ghat', r: 40, text: 'Drive to Manihari Ghat and reach the jetty' },
        {
          kind: 'cutscene', shots: [
            shot(at(ghat, 10, 4, 20), at(ghat, 2, 3, 8), at(ghat, -2, 2, 4), 3.0, 40, 'BOATMAN',
              'Sahab, we only carry cement. — Cement that floats?'),
            shot(at(ghat, -16, 12, 26), at(ghat, -6, 7, 14), at(ghat, 0, 3, 8), 2.6, 50, 'RATHI',
              'The truck is moving. Take the embankment road and cut it off.')
          ]
        },
        { kind: 'chase', from: 'manihari_ghat', path: ['pranpur'], speed: 24, r: 20, text: 'Intercept the smuggling truck on the embankment road' },
        { kind: 'toast', text: 'CARGO SEIZED — 40 CRATES OF CONTRABAND' }
      ],
      outro: [
        shot(at(ghat, 30, 30, -40), at(ghat, 12, 12, -18), at(ghat, 0, 4, 0), 3.2, 58, 'RATHI',
          'Every crate is stamped for the same cold storage. Barsoi.')
      ]
    },
    {
      title: 'CH 3 · BLACKOUT', place: 'Mirchaibari', mode: 'night',
      intro: [
        shot(at(mir, -60, 34, 70), at(mir, -24, 14, 30), at(mir, 0, 9, 0), 4.0, 60, 'NARRATOR',
          'Mirchaibari, 22:10. The grid will fail in eleven minutes. On purpose.'),
        shot(at(mir, 6, 2.6, -12), at(mir, 2, 2.2, -6), at(mir, 0, 8, 0), 3.0, 40, 'RATHI',
          'Two breakers pulled, one relay swapped. This is not a fault, it is a schedule.')
      ],
      steps: [
        { kind: 'reach', at: 'mirchaibari', r: 32, text: 'Reach the Mirchaibari substation before the blackout' },
        {
          kind: 'cutscene', shots: [
            shot(at(mir, -12, 3, -18), at(mir, -5, 2.4, -9), at(mir, 0, 6, 0), 2.8, 42, 'SABOTEUR',
              'Cut it. Every camera in the district goes blind in thirty seconds.')
          ]
        },
        { kind: 'chase', from: 'mirchaibari', path: ['bazar_samiti'], speed: 25, r: 18, text: 'Chase the saboteur before the district goes dark' },
        { kind: 'toast', text: 'GRID SAVED — NINE MINUTES TO SPARE' }
      ],
      outro: [
        shot(at(mir, 0, 26, 40), at(mir, 0, 12, 20), at(mir, 0, 8, 0), 2.8, 62, 'NARRATOR', 'Chapter 4 — the Kosi bridge.')
      ]
    },
    {
      title: 'CH 4 · KOSI BRIDGE RUN', place: 'Kursela', mode: 'monsoon',
      intro: [
        shot(at(kur, -90, 46, 60), at(kur, -40, 20, 28), at(kur, 0, 7, 0), 4.2, 64, 'NARRATOR',
          'Kursela bridge, NH-31. Rain, one lane open, and a convoy that cannot stop.'),
        shot(at(kur, 14, 9, 26), at(kur, 6, 6, 12), at(kur, 0, 6, 0), 3.2, 50, 'RATHI',
          'Three trucks, no plates. If one clears the bridge I lose the case.')
      ],
      steps: [
        { kind: 'reach', at: 'kursela', r: 45, text: 'Get to the Kursela bridge on NH-31' },
        {
          kind: 'cutscene', shots: [
            shot(at(kur, -10, 4, -20), at(kur, -4, 3, -10), at(kur, 0, 7, 0), 2.4, 44, 'CONVOY DRIVER',
              'Move! Move! The bridge is clear, take it now!')
          ]
        },
        { kind: 'chase', from: 'kursela', path: ['korha'], speed: 30, r: 22, text: 'Run the convoy down before Korha' },
        { kind: 'toast', text: 'CONVOY STOPPED — LEDGER RECOVERED' }
      ],
      outro: [
        shot(at(kur, 0, 30, 50), at(kur, 0, 14, 24), at(kur, 0, 8, 0), 3.0, 64, 'RATHI',
          'Every route ends in one building. Barsoi cold storage.')
      ]
    },
    {
      title: 'CH 5 · SEEMANCHAL SHOWDOWN', place: 'Barsoi', mode: 'night',
      intro: [
        shot(at(bar, -70, 40, 70), at(bar, -26, 16, 28), at(bar, 0, 7, 0), 4.4, 62, 'NARRATOR',
          'Barsoi. The cold storage has been running at minus eighteen for four years.'),
        shot(at(bar, 12, 3.4, 22), at(bar, 4, 2.6, 12), at(bar, 0, 3, 4), 3.4, 44, 'THE SYNDICATE',
          'You are one man, one bike and a bad radio. Sit down.'),
        shot(at(bar, 0, 24, 34), at(bar, 0, 11, 18), at(bar, 0, 6, 0), 2.8, 58, 'RATHI',
          'One man is enough when the whole district is listening.')
      ],
      steps: [
        { kind: 'reach', at: 'barsoi', r: 36, text: 'Reach the Barsoi cold storage for the final raid' },
        {
          kind: 'cutscene', shots: [
            shot(at(bar, -6, 2.6, -14), at(bar, -2, 2.2, -6), at(bar, 0, 2.6, 0), 3.0, 40, 'RATHI',
              'Arjun Rathi, Bihar Police. This building is sealed.')
          ]
        },
        { kind: 'toast', text: 'SYNDICATE BROKEN — CASE CLOSED' }
      ],
      outro: [
        shot(at(bar, 40, 30, -50), at(bar, 16, 12, -22), at(bar, 0, 6, 0), 3.6, 60, 'NARRATOR',
          'Five chapters. One district. The Seemanchal sleeps a little lighter.'),
        shot(at(pur, -40, 40, 60), at(pur, -14, 16, 24), at(pur, 0, 5, 0), 3.4, 64, 'NARRATOR',
          'Katihar · Manihari · Kursela · Korha · Pranpur · Barsoi · Purnia')
      ]
    }
  ];
}
var STORY = buildStory();

// ---------------------------------------------------------------- cutscene
var cut = { playing: false, shots: [], i: 0, t: 0, skip: false, onDone: null, lb: 0 };
function playCutscene(shots, onDone) {
  cut.playing = true; cut.shots = shots; cut.i = 0; cut.t = 0; cut.skip = false; cut.onDone = onDone;
  player.active = false;
  hud.bSkip.style.display = 'flex';
  if (shots.length) beginShot();
}
function beginShot() {
  var s = cut.shots[cut.i];
  setSubtitle(s.sp, s.sub);
  camera.position.copy(s.from);
  camera.lookAt(s.look);
  camera.fov = s.fov;
  camera.updateProjectionMatrix();
  if (s.mode) setMode(s.mode, true);
}
function updateCutscene(dt) {
  if (!cut.playing) return;
  cut.lb += (1 - cut.lb) * Math.min(1, dt * 4);
  if (cut.skip) { endCutscene(); return; }
  var s = cut.shots[cut.i];
  cut.t += dt;
  var k = Math.min(1, cut.t / s.dur);
  var e = k * k * (3 - 2 * k);
  camera.position.lerpVectors(s.from, s.to, e);
  var lx = s.look.x, ly = s.look.y, lz = s.look.z;
  camera.lookAt(lx, ly, lz);
  if (cut.t >= s.dur) {
    cut.i++; cut.t = 0;
    if (cut.i >= cut.shots.length) endCutscene();
    else beginShot();
  }
}
function endCutscene() {
  cut.playing = false;
  hud.bSkip.style.display = 'none';
  setSubtitle('', '');
  var cb = cut.onDone; cut.onDone = null;
  cam.ready = false;
  if (cb) cb();
}

// ---------------------------------------------------------------- missions
var mission = { chapter: 0, step: 0, state: 'boot', hold: 0, chase: null, marker: null, done: false };
var markerGroup = null;
function makeMarker(p) {
  removeMarker();
  markerGroup = new THREE.Group();
  markerGroup.position.set(p.x, heightAt(p.x, p.z), p.z);
  var ring = new THREE.Mesh(new THREE.TorusGeometry(6.8, 0.7, 6, 28),
    new THREE.MeshStandardMaterial({ color: 0xff9430, emissive: 0xff7a12, emissiveIntensity: 2.4, roughness: 0.4 }));
  ring.rotation.x = Math.PI / 2; ring.position.y = 0.8;
  markerGroup.add(ring);
  var beam = new THREE.Mesh(new THREE.CylinderGeometry(1.6, 3.4, 70, 10, 1, true),
    new THREE.MeshBasicMaterial({ color: 0xff9a3c, transparent: true, opacity: 0.16, side: THREE.DoubleSide, depthWrite: false }));
  beam.position.y = 35;
  markerGroup.add(beam);
  scene.add(markerGroup);
  mission.marker = markerGroup;
}
function removeMarker() {
  if (markerGroup) { scene.remove(markerGroup); markerGroup = null; }
  mission.marker = null;
}
function startChapter(i) {
  mission.chapter = i; mission.step = 0;
  if (i >= STORY.length) { endGame(); return; }
  var c = STORY[i];
  setMode(c.mode || 'golden', true);
  setChapter(c.title, c.place);
  showTitle(c.title, c.place);
  clearChase();
  mission.state = 'intro';
  playCutscene(c.intro, function () {
    mission.state = 'play';
    player.active = true;
    stepBegin();
  });
}
function stepBegin() {
  var c = STORY[mission.chapter];
  if (mission.step >= c.steps.length) { endChapter(); return; }
  var s = c.steps[mission.step];
  if (s.kind === 'reach') {
    makeMarker(A[s.at]);
    setObjective(s.text);
  } else if (s.kind === 'chase') {
    spawnChase(s.from, s.path, s.speed);
    setObjective(s.text);
  } else if (s.kind === 'cutscene') {
    mission.state = 'midcut';
    playCutscene(s.shots, function () {
      mission.state = 'play';
      player.active = true;
      mission.step++;
      stepBegin();
    });
  } else if (s.kind === 'toast') {
    toast(s.text);
    mission.step++;
    stepBegin();
  } else if (s.kind === 'mode') {
    setMode(s.mode, true);
    mission.step++;
    stepBegin();
  }
}
function endChapter() {
  removeMarker(); clearChase();
  var c = STORY[mission.chapter];
  mission.state = 'outro';
  playCutscene(c.outro, function () {
    startChapter(mission.chapter + 1);
  });
}
function endGame() {
  mission.state = 'free'; mission.done = true;
  removeMarker(); clearChase();
  setChapter('CASE CLOSED', 'Free roam the Seemanchal');
  showTitle('CASE CLOSED', 'Free roam · switch weather · drive anywhere');
  setObjective('Free roam: Katihar, Manihari, Kursela, Korha, Pranpur, Barsoi, Purnia.');
}
function spawnChase(fromName, path, speed) {
  clearChase();
  var start = A[fromName];
  var v = makeVehicle('suv');
  placeVehicle(v, start.x + 18, start.z + 26, 0);
  v.ai = true; v.aiSpeed = speed;
  v.aiPath = path.map(function (n) { return A[n].clone(); });
  v.aiIdx = 0;
  setLights(v, true);
  VEHICLES.push(v);
  mission.chase = v;
  mission.hold = 0;
}
function clearChase() {
  if (mission.chase) {
    var i = VEHICLES.indexOf(mission.chase);
    if (i >= 0) VEHICLES.splice(i, 1);
    scene.remove(mission.chase.group);
    mission.chase = null;
  }
}
function checkStep(dt) {
  if (mission.state !== 'play') return;
  var c = STORY[mission.chapter];
  if (mission.step >= c.steps.length) return;
  var s = c.steps[mission.step];
  var f = camFocus();
  if (s.kind === 'reach') {
    var p = A[s.at];
    if (Math.hypot(f.x - p.x, f.z - p.z) < s.r) {
      mission.step++; removeMarker(); stepBegin();
    }
  } else if (s.kind === 'chase' && mission.chase) {
    var d = mission.chase.group.position.distanceTo(f);
    setObjective(s.text + '  [' + Math.round(d) + ' m]');
    if (d < s.r) {
      mission.hold += dt;
      if (mission.hold > 0.5) {
        clearChase(); mission.hold = 0; mission.step++; stepBegin();
      }
    } else mission.hold = 0;
  }
}

// ---------------------------------------------------------------- per-frame world
var lampTimer = 0;
function updateLamps(dt) {
  lampTimer -= dt;
  if (lampTimer > 0) return;
  lampTimer = 0.3;
  if (MODE === 'golden' || !LAMPS.length) {
    for (var i = 0; i < lampLights.length; i++) lampLights[i].intensity = 0;
    return;
  }
  var f = camFocus();
  var near = [];
  for (var j = 0; j < LAMPS.length; j++) {
    var dx = LAMPS[j][0] - f.x, dz = LAMPS[j][2] - f.z, d2 = dx * dx + dz * dz;
    if (d2 < 70000) near.push([d2, j]);
  }
  near.sort(function (a, b) { return a[0] - b[0]; });
  for (var k = 0; k < lampLights.length; k++) {
    if (k < near.length) {
      var lp = LAMPS[near[k][1]];
      lampLights[k].position.set(lp[0], lp[1] + 8.4, lp[2]);
      lampLights[k].intensity = 340;
    } else lampLights[k].intensity = 0;
  }
}
function updateRain(dt) {
  if (!rainPts.visible) return;
  var p = rainPos, i;
  var cx = camera.position.x, cy = camera.position.y, cz = camera.position.z;
  for (i = 0; i < RAIN_N; i++) {
    p[i * 3 + 1] -= 42 * dt;
    if (p[i * 3 + 1] < -8) {
      p[i * 3 + 1] = 42;
      p[i * 3] = (Math.random() - 0.5) * 180;
      p[i * 3 + 2] = (Math.random() - 0.5) * 180;
    }
  }
  rainPts.geometry.attributes.position.needsUpdate = true;
  rainPts.position.set(cx, cy, cz);
}
function updateSunShadow() {
  var f = camFocus();
  sun.position.set(f.x + (MODE === 'night' ? -160 : 150), f.y + 105, f.z + (MODE === 'night' ? -150 : 190));
  sun.target.position.set(f.x, f.y, f.z);
  sun.target.updateMatrixWorld();
}
function drawRadar() {
  var w = hud.radar.width, h = hud.radar.height, c = w / 2, R = w * 0.46;
  rctx.clearRect(0, 0, w, h);
  rctx.beginPath(); rctx.arc(c, c, R, 0, Math.PI * 2);
  rctx.fillStyle = 'rgba(6,10,16,.55)'; rctx.fill();
  rctx.strokeStyle = 'rgba(255,194,94,.45)'; rctx.lineWidth = 2; rctx.stroke();
  rctx.beginPath(); rctx.arc(c, c, R * 0.5, 0, Math.PI * 2);
  rctx.strokeStyle = 'rgba(255,194,94,.18)'; rctx.lineWidth = 1; rctx.stroke();
  var f = camFocus();
  var scale = 0.55;
  function blip(x, z, col, rad) {
    var dx = (x - f.x) * scale, dz = (z - f.z) * scale;
    var l = Math.hypot(dx, dz);
    if (l > R - 6) { dx = dx / l * (R - 6); dz = dz / l * (R - 6); }
    rctx.beginPath(); rctx.arc(c + dx, c + dz, rad || 4, 0, Math.PI * 2);
    rctx.fillStyle = col; rctx.fill();
  }
  if (markerGroup) blip(markerGroup.position.x, markerGroup.position.z, '#ff9a2e', 5);
  if (mission.chase) blip(mission.chase.group.position.x, mission.chase.group.position.z, '#ff3b30', 5);
  for (var i = 0; i < VEHICLES.length; i++) {
    if (VEHICLES[i] !== driving) blip(VEHICLES[i].group.position.x, VEHICLES[i].group.position.z, 'rgba(140,200,255,.9)', 3);
  }
  rctx.beginPath(); rctx.arc(c, c, 4, 0, Math.PI * 2);
  rctx.fillStyle = '#ffffff'; rctx.fill();
}

// ---------------------------------------------------------------- main loop
var last = performance.now(), acc = 0, frames = 0, fpsShown = 0, slowT = 0, quality = 1.5;
function frame(now) {
  requestAnimationFrame(frame);
  var dt = Math.min(0.05, (now - last) / 1000);
  last = now;
  acc += dt; frames++;
  if (acc >= 0.5) {
    fpsShown = Math.round(frames / acc);
    hud.fps.textContent = fpsShown + ' FPS · ' + VERSION;
    acc = 0; frames = 0;
    if (fpsShown < 42 && quality > 1.0) {
      slowT += 0.5;
      if (slowT > 2) { quality = 1.0; renderer.setPixelRatio(1.0); slowT = 0; }
    } else slowT = 0;
  }
  if (cut.playing) {
    updateCutscene(dt);
  } else {
    updatePlayer(dt);
    if (driving) {
      var throttle = -joy.val.y;
      if (keys['w'] || keys['arrowup']) throttle = 1;
      if (keys['s'] || keys['arrowdown']) throttle = -0.6;
      var steerIn = joy.val.x;
      if (keys['a'] || keys['arrowleft']) steerIn = -1;
      if (keys['d'] || keys['arrowright']) steerIn = 1;
      tickVehicle(driving, dt, throttle, steerIn, sprintHeld);
      hud.speed.textContent = Math.round(Math.abs(driving.speed) * 3.6) + ' km/h';
      hud.speed.style.opacity = 1;
      if (driving.speed > 16) cam.yaw += wrap(driving.heading - cam.yaw) * Math.min(1, dt * 0.9);
    }
    if (mission.chase) tickAI(mission.chase, dt);
    checkStep(dt);
    updateCamera(dt);
  }
  // marker spin
  if (markerGroup) markerGroup.rotation.y += dt * 0.8;
  updateLamps(dt);
  updateRain(dt);
  updateSunShadow();
  // hud timers
  if (toastT > 0) { toastT -= dt; if (toastT <= 0) hud.toastEl.style.opacity = 0; }
  if (titleT > 0) { titleT -= dt; if (titleT <= 0) hud.title.style.opacity = 0; }
  var lbH = (cut.lb * 11) + '%';
  hud.lbTop.style.height = lbH; hud.lbBot.style.height = lbH;
  // prompts
  if (!cut.playing && !driving) {
    var near = null, bd = 7.5;
    for (var i = 0; i < VEHICLES.length; i++) {
      var d = VEHICLES[i].group.position.distanceTo(player.group.position);
      if (d < bd) { bd = d; near = VEHICLES[i]; }
    }
    hud.prompt.textContent = near ? 'Tap ENTER to drive the ' + near.kind : '';
    hud.prompt.style.opacity = near ? 1 : 0;
  } else { hud.prompt.style.opacity = 0; }
  drawRadar();
  skyDome.position.copy(camera.position);
  renderer.render(scene, camera);
}

// ---------------------------------------------------------------- boot
setMode('golden', true);
setupInput();
hud.bSkip.style.display = 'none';
player.group.position.set(player.x, heightAt(player.x, player.z) + 1.0, player.z);
cam.ready = false;
showTitle('KATIHAR', 'SEEMANCHAL 3D · an undercover thriller');
mission.state = 'boot';
startChapter(0);
requestAnimationFrame(frame);
setTimeout(function () { hud.loader.classList.add('hide'); }, 350);
setTimeout(function () { if (hud.loader.parentNode) hud.loader.parentNode.removeChild(hud.loader); }, 1200);
window.KATIHAR = {
  scene: scene, camera: camera, player: player, setMode: setMode, story: STORY, A: A, heightAt: heightAt,
  // small test hooks (also handy for debugging on a phone via remote console)
  state: function () {
    return {
      chapter: mission.chapter, step: mission.step, state: mission.state,
      chase: !!mission.chase, marker: !!markerGroup, driving: !!driving,
      objective: hud.objective.textContent
    };
  },
  skip: function () { cut.skip = true; },
  teleport: function (x, z) {
    player.x = x; player.z = z;
    player.group.position.set(x, heightAt(x, z) + 1, z);
  },
  markerPos: function () { return markerGroup ? [markerGroup.position.x, markerGroup.position.z] : null; },
  chasePos: function () { return mission.chase ? [mission.chase.group.position.x, mission.chase.group.position.z] : null; }
};
})();
