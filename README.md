# Katihar: Seemanchal 3D

A mobile-playable 3D open-world thriller set in **Katihar, Bihar** and the
surrounding Seemanchal towns — Manihari, Kursela, Korha, Pranpur, Barsoi and
Purnia. Built from **real OpenStreetMap + SRTM geodata**, shipped two ways:

| Format | Where | How to play |
| --- | --- | --- |
| **Installable Android APK** | [Releases → `apk-latest`](https://github.com/sahilkumars98755-del/katihar-open-world-3d/releases/tag/apk-latest) | Open the link on your phone, download `katihar-seemanchal-3d.apk`, allow "install from unknown sources", install, play. |
| **Instant browser build** | **[Play now](https://sahilkumars98755-del.github.io/katihar-open-world-3d/)** · `docs/index.html` · [Google Drive copy](https://drive.google.com/file/d/1kFrGhrROCCD87h5Lf69BYi7H51MXjTg3/view) | Open the link or the single HTML file on any phone browser. No install, no server, no network needed. |

Story & Mission Bible: [Google Doc](https://docs.google.com/document/d/1MF0EPqMBH-rQvXIhPxmpIq43lrV5VbSl-H96txHFggQ/edit).

GitHub Pages serves `docs/` at
<https://sahilkumars98755-del.github.io/katihar-open-world-3d/> — every push
rebuilds it. The `Deploy Browser Build` workflow is a manual alternative that
rebuilds `docs/index.html` from `web/` before publishing.

Both builds share the same world, story, vehicles and weather modes.

---

## What is in the game

**Open world (≈2.5 km × 2.2 km compressed Seemanchal).**
SRTM 30 m terrain, 1,119 OSM road ways, 961 railway ways through Katihar
Junction, 321 river ways (Ganga, Kosi, Mahananda, Kankai, Kosi Dhar), 272 ponds
and lakes, 101 places, town clusters, farmland trees, streetlights and nine
named landmarks: Katihar Junction station and goods yard, Bazar Samiti market,
Mirchaibari substation, Manihari Ghat, the Kursela bridge over the Kosi, the
Barsoi cold storage and the Purnia checkpoint.

**Five playable chapters** — a fictional undercover thriller (officer Arjun
Rathi, call sign RATHI) inspired by real Bihar news themes: cargo theft,
river smuggling, grid sabotage, highway convoys and a cold-storage syndicate.

1. **Midnight Cargo** — Katihar Junction, intercept the 01:40 rake.
2. **Ghat at First Light** — Manihari Ghat, bust the river run.
3. **Blackout** — Mirchaibari, stop the substation sabotage before the district goes dark.
4. **Kosi Bridge Run** — NH-31 / Kursela bridge convoy chase.
5. **Seemanchal Showdown** — Barsoi cold storage, final raid.

**Scripted 3D cutscenes** before and after every mission: letterbox bars,
eased camera pans and tracks, speaker-labelled subtitles, and lighting shifts
that follow the story (golden hour → night → monsoon).

**Drivable vehicles** — SUV, motorcycle and EV auto. On foot you can sprint,
enter and exit any vehicle within range, and free-roam after chapter 5.

**Three lighting modes** — Golden Hour, Monsoon (rain, heavy fog) and Night
(blue moonlight, dynamic streetlights, vehicle headlights).

---

## Controls

| Action | Touch | Keyboard |
| --- | --- | --- |
| Move / steer | left virtual joystick (appears where you touch) | `WASD` / arrows |
| Orbit camera | drag on the right side, pinch to zoom | mouse drag |
| Sprint / brake | **SPRINT** | hold |
| Enter / exit vehicle | **ENTER / EXIT** | `E` |
| Horn | **LIGHTS** button | `H` |
| Camera distance | **CAM** | `C` |
| Skip cutscene | **SKIP** | `Space` |
| Weather | chips top-right | `1` `2` `3` |

---

## Repository layout

```
project.godot            Godot 4.3 mobile project (GL Compatibility)
export_presets.cfg       Android export preset (debug APK, arm64 + armeabi-v7a)
scenes/main.tscn         entry scene (everything else is generated in code)
scripts/
  game.gd                world orchestration, story chapters, cutscene flow, weather
  world.gd               terrain / roads / rail / rivers / towns / landmarks meshes
  geo.gd                 geodata loader, projection, bilinear height sampling
  player.gd              on-foot character controller and animation
  vehicle.gd             arcade SUV / motorcycle / auto + AI chase driver
  camera_rig.gd          drag-orbit third-person camera
  hud.gd                 touch HUD, joystick, buttons, radar, subtitles
  cutscene.gd            cinematic camera player
data/katihar_geo.json    baked OSM + SRTM world data (refreshed by CI)
tools/fetch_geo.py       Overpass + SRTM fetcher (runs in GitHub Actions)
tools/build_web.py       bundles web/ into the single-file docs/index.html
web/shell.html, game.js  browser build sources
docs/index.html          the shipped, self-contained browser game (1.2 MB)
.github/workflows/
  build-apk.yml          builds + verifies + releases the APK on every push
  fetch-geo.yml          refreshes the OSM/SRTM dataset
```

## Building

**Android APK** — every push to `main` runs `.github/workflows/build-apk.yml`,
which installs Godot 4.3 + export templates + the Android SDK, exports the debug
APK, verifies its signature, ABIs and packaged geodata, uploads it as a workflow
artifact and publishes it to the `apk-latest` release. Locally:

```bash
godot --headless --editor --quit                 # import resources
godot --headless --export-debug "Android" build/katihar-seemanchal-3d.apk
```

**Browser build** — edit `web/game.js` (or `web/shell.html`), then:

```bash
python3 tools/build_web.py                       # writes docs/index.html
```

**Geodata** — `python3 tools/fetch_geo.py` (needs internet access to Overpass
and the AWS SRTM bucket). Runs automatically when `tools/fetch_geo.py` changes.

---

## Data credits

* Map data © **OpenStreetMap** contributors, [ODbL](https://www.openstreetmap.org/copyright).
* Elevation: **NASA SRTM** 30 m tiles via the AWS Terrain Tiles dataset.
* Engine: [Godot 4.3](https://godotengine.org) (MIT) and [three.js](https://threejs.org) r158 (MIT).

All characters, organisations and events are fictional. Place names and
geography are real.
