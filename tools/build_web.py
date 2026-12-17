#!/usr/bin/env python3
"""Bundle web/shell.html + vendored three.js + baked geodata + game code
into one self-contained, zero-dependency docs/index.html."""
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SHELL = os.path.join(ROOT, "web", "shell.html")
THREE = os.path.join(ROOT, "web", "vendor", "three.min.js")
GAME = os.path.join(ROOT, "web", "game.js")
GEO = os.path.join(ROOT, "data", "katihar_geo.json")
OUT = os.path.join(ROOT, "docs", "index.html")


def main():
    shell = open(SHELL, encoding="utf-8").read()
    three = open(THREE, encoding="utf-8").read()
    game = open(GAME, encoding="utf-8").read()
    geo = json.load(open(GEO, encoding="utf-8"))

    # the vendored r158 build opens with a console.warn banner statement;
    # drop exactly that statement (a naive comment trim would eat real code)
    if three.startswith("console.warn("):
        end = three.find(");")
        if 0 < end < 400:
            three = three[end + 2:].lstrip(";\n")

    html = shell.replace("/*__THREE__*/", three)
    html = html.replace("/*__GEO__*/", json.dumps(geo, separators=(",", ":")))
    html = html.replace("/*__GAME__*/", game)

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    tmp = OUT + ".tmp"
    with open(tmp, "w", encoding="utf-8") as fh:
        fh.write(html)
    os.replace(tmp, OUT)
    print(f"{OUT}  {os.path.getsize(OUT)/1024/1024:.2f} MB")


if __name__ == "__main__":
    main()
