#!/usr/bin/env python3
"""Ficheros de las versiones publicadas en GitHub, al sacar una nueva.

  release_files.py patches <versión nueva> <carpeta>
      Diferencias para Android desde las 2 últimas versiones normales y las 4
      últimas betas (desde la 2.0.0), una por procesador y por APK de origen
      (el .update de ese procesador y el APK completo). La app baja la que
      coincide con el APK que tiene instalado.

  release_files.py prune <versión nueva> [--dry-run]
      Borra los ficheros (no la versión ni sus notas) de las versiones con 2
      versiones normales o más por delante, y de sus betas. Con la 1.9.0 se
      quedan 1.9.0 y 1.8.0 (y las betas de en medio).

Usa gh con GH_TOKEN; el repositorio, el de branding.json.
"""
import hashlib
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REPO = json.loads((ROOT / "fluxer" / "branding.json").read_text(encoding="utf-8"))["updatesGithubRepo"]
ABIS = ["arm64-v8a", "armeabi-v7a"]
PATCH_FROM = (2, 0, 0, float("inf"))  # lo anterior a la 2.0.0, sin diferencias
NORMAL_SOURCES = 2
BETA_SOURCES = 4
KEEP_NORMAL = 2


def parse(tag: str):
    m = re.fullmatch(r"v?(\d+)\.(\d+)\.(\d+)(?:-beta\.(\d+))?", tag)
    if not m:
        return None
    x, y, z, beta = m.groups()
    return (int(x), int(y), int(z), int(beta) if beta else float("inf"))


def releases() -> list[dict]:
    out = subprocess.run(
        ["gh", "api", "--paginate", f"repos/{REPO}/releases?per_page=100",
         "--jq", ".[] | {tag_name, draft, assets: [.assets[] | {id, name, size}]}"],
        check=True, capture_output=True, text=True,
    ).stdout
    items = [json.loads(line) for line in out.splitlines() if line.strip()]
    result = []
    for r in items:
        v = parse(r["tag_name"])
        if v and not r.get("draft"):
            result.append({**r, "v": v})
    return sorted(result, key=lambda r: r["v"], reverse=True)


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def patches(version: str, dist: Path) -> None:
    current = parse(version)
    older = [r for r in releases() if PATCH_FROM <= r["v"] < current]
    normals = [r for r in older if r["v"][3] == float("inf")][:NORMAL_SOURCES]
    betas = [r for r in older if r["v"][3] != float("inf")][:BETA_SOURCES]
    targets = {abi: dist / f"FluxerPlayer_Android_{abi}.update" for abi in ABIS}
    for abi, t in targets.items():
        if not t.exists():
            print(f"Sin {t.name}: no hay diferencias")
            return
    made = 0
    with tempfile.TemporaryDirectory() as tmp:
        for r in normals + betas:
            names = {a["name"]: a for a in r["assets"]}
            for source_name in [f"FluxerPlayer_Android_{abi}.update" for abi in ABIS] + ["FluxerPlayer_Android.apk"]:
                if source_name not in names:
                    continue
                src = Path(tmp) / r["tag_name"] / source_name
                src.parent.mkdir(exist_ok=True)
                subprocess.run(["gh", "release", "download", r["tag_name"], "-R", REPO, "-p", source_name,
                                "-D", str(src.parent), "--clobber"], check=True)
                h = sha256(src)[:16]
                for abi in ABIS:
                    # Un .update solo lleva a su mismo procesador; el completo, a los dos.
                    if source_name.endswith(".update") and f"_{abi}." not in source_name:
                        continue
                    out = dist / f"FluxerPlayer_Android_{abi}_{h}.patch"
                    if out.exists():
                        continue
                    subprocess.run([sys.executable, str(ROOT / "fluxer" / "make_patch.py"), str(src), str(targets[abi]), str(out)], check=True)
                    # Comprobar que rehace exactamente el .update.
                    check = Path(tmp) / "check.apk"
                    subprocess.run([sys.executable, str(ROOT / "fluxer" / "make_patch.py"), "--apply", str(src), str(out), str(check)], check=True)
                    if sha256(check) != sha256(targets[abi]):
                        sys.exit(f"{out.name}: no rehace el APK")
                    check.unlink()
                    # Si casi no ahorra, no vale la pena.
                    if out.stat().st_size > targets[abi].stat().st_size * 0.9:
                        out.unlink()
                        continue
                    made += 1
                    print(f"{r['tag_name']} {source_name} -> {abi}: {out.stat().st_size / 1e6:.1f} MB")
                src.unlink()
    print(f"{made} ficheros de diferencias")


def prune(version: str, dry_run: bool) -> None:
    current = parse(version)
    if current[3] != float("inf"):
        print("Beta: no se borra nada")
        return
    all_releases = releases()
    normals = [r for r in all_releases if r["v"][3] == float("inf") and r["v"] <= current]
    if len(normals) <= KEEP_NORMAL:
        print("Nada que borrar")
        return
    cutoff = normals[KEEP_NORMAL]["v"]
    total = 0
    for r in all_releases:
        if r["v"] > cutoff or not r["assets"]:
            continue
        for a in r["assets"]:
            total += a["size"]
            print(f"{'Se borraría' if dry_run else 'Borrado'}: {r['tag_name']} {a['name']} ({a['size'] / 1e6:.0f} MB)")
            if not dry_run:
                subprocess.run(["gh", "api", "-X", "DELETE", f"repos/{REPO}/releases/assets/{a['id']}"], check=True)
    print(f"Total: {total / 1e9:.1f} GB")


if __name__ == "__main__":
    args = sys.argv[1:]
    if len(args) == 3 and args[0] == "patches":
        patches(args[1], Path(args[2]))
    elif len(args) in (2, 3) and args[0] == "prune":
        prune(args[1], dry_run=args[2:] == ["--dry-run"])
    else:
        sys.exit(__doc__)
