#!/usr/bin/env python3
"""Export just the runtime project and assemble the static browser game."""
import gzip
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "build" / "web"
GODOT = os.getenv("GODOT") or shutil.which("godot") or "/Applications/Godot.app/Contents/MacOS/Godot"


def run(project, *args):
    proc = subprocess.run(
        [GODOT, "--headless", "--log-file", str(project.parent / "godot.log"),
         "--path", str(project), *map(str, args)],
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
    )
    if proc.returncode or re.search(r"SCRIPT ERROR:|ERROR: (Failed|Cannot open|Error loading)", proc.stdout):
        raise SystemExit(proc.stdout)


def assemble(raw, site):
    html = (raw / "game.html").read_text()
    config = json.loads(re.search(r"const GODOT_CONFIG = (.+);", html)[1])
    config["ensureCrossOriginIsolationHeaders"] = False
    (site / "game.config.js").write_text("window.SMASH_CONFIG = " + json.dumps(config) + ";\n")
    # Keep the Godot loader intact. Caddy serves the gzip sidecars when
    # supported, and plain HTTP servers can still serve the original files.
    shutil.copyfile(raw / "game.js", site / "game.js")
    for key in ("game.wasm", "game.pck"):
        data = (raw / key).read_bytes()
        if config["fileSizes"][key] != len(data):
            raise SystemExit("Mismatched export size for " + key)
        shutil.copyfile(raw / key, site / key)
        (site / (key + ".gz")).write_bytes(gzip.compress(data, compresslevel=7, mtime=0))
    for name in ("game.audio.worklet.js", "game.audio.position.worklet.js"):
        shutil.copyfile(raw / name, site / name)
    for name in ("index.html", "styles.css", "loader.js", "touch.js", "install.js",
                 "manifest.webmanifest", "icon-192.png", "icon-512.png"):
        shutil.copyfile(ROOT / "web" / name, site / name)
    shutil.copyfile(ROOT / "docs/screenshots/replay.png", site / "poster.png")
    shutil.copyfile(ROOT / "assets/icon.svg", site / "icon.svg")
    for item in site.iterdir():
        if item.stat().st_size == 0:
            raise SystemExit(f"Invalid static asset size for {item.name}")

    assets = sorted(p for p in site.iterdir() if p.suffix != ".gz")
    worker = (ROOT / "web/sw.js").read_text()
    revision = hashlib.sha256(worker.encode())
    for asset in assets:
        revision.update(asset.name.encode())
        revision.update(asset.read_bytes())
    paths = ["/" + asset.name for asset in assets]
    (site / "sw.js").write_text(
        f'const REVISION = "{revision.hexdigest()}";\nconst ASSETS = {json.dumps(paths)};\n' + worker
    )


def main():
    version = subprocess.check_output([GODOT, "--version"], text=True).strip()
    if not version.startswith("4.8.stable."):
        raise SystemExit(f"Use Godot 4.8 stable (found {version})")
    with tempfile.TemporaryDirectory(prefix="smash-web-") as work:
        project, raw, site = [Path(work) / name for name in ("project", "raw", "site")]
        for folder in (project, raw, site):
            folder.mkdir()
        for name in ("assets", "data", "scenes", "src"):
            shutil.copytree(ROOT / name, project / name)
        for name in ("project.godot", "export_presets.cfg"):
            shutil.copyfile(ROOT / name, project / name)
        run(project, "--import")
        run(project, "--script", ROOT / "tools/macos/notices.gd", "--", site / "GODOT_COPYRIGHT.txt")
        run(project, "--export-release", "Web", raw / "game.html")
        assemble(raw, site)
        OUT.mkdir(parents=True, exist_ok=True)
        # Retire files from the previous generated web layout.
        for name in ("game.pck.bin", "game.wasm.bin", "_headers"):
            (OUT / name).unlink(missing_ok=True)
        extras = {p.name for p in OUT.iterdir()} - {p.name for p in site.iterdir()} - {".DS_Store"}
        if extras:
            raise SystemExit(f"Unexpected files in {OUT}. Move these before publishing: {extras}")
        shutil.copytree(site, OUT, dirs_exist_ok=True)
        total = sum(item.stat().st_size for item in site.iterdir())
        print(f"Built {OUT} ({total / 1024**2:.1f} MiB)")


if __name__ == "__main__":
    main()
