#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""Merge only known translated QML into an explicit disposable package staging root."""
import argparse,hashlib,json,pathlib
p=argparse.ArgumentParser()
p.add_argument("--generated",required=True,type=pathlib.Path)
p.add_argument("--package-stage",required=True,type=pathlib.Path)
a=p.parse_args()
g=a.generated.resolve();stage=a.package_stage.resolve()
# Explicit staging root must not be the project checkout (Cargo.toml).
if not stage.is_dir() or (stage/"Cargo.toml").exists():raise SystemExit("Use a separate package staging root, not the project checkout")
m=json.loads((g/"source-manifest.json").read_text())
files=list((g/"qml-source").rglob("*.qml"))
language_paths={"shell/contents/ui/SmoothLanguage.js","plasmoid/contents/ui/SmoothLanguage.js"}
language_manifest=json.loads((g/"language-manifest.json").read_text())
if language_manifest.get("format")!=1 or set(language_manifest.get("assets",{}))!=language_paths:raise SystemExit("Invalid generated language manifest")
for rel,digest in language_manifest["assets"].items():
    src=g/"qml-source"/rel
    if src.is_symlink() or not src.is_file() or hashlib.sha256(src.read_bytes()).hexdigest()!=digest:raise SystemExit("Generated language asset mismatch: "+rel)
    files.append(src)
if not files:raise SystemExit("No translated QML")
planned=[]
for src in files:
    rel=src.relative_to(g/"qml-source").as_posix()
    if rel not in m or not rel.startswith(("shell/","plasmoid/")):raise SystemExit("Unexpected translated path: "+rel)
    dst=stage/rel
    if dst.is_symlink() or not dst.is_file() or not dst.resolve().is_relative_to(stage):raise SystemExit("Missing/unsafe staged source: "+rel)
    if hashlib.sha256(dst.read_bytes()).hexdigest()!=m[rel]:raise SystemExit("Source version mismatch; regenerate: "+rel)
    planned.append((src,dst))
# Every destination is verified before any write.
for src,dst in planned:dst.write_bytes(src.read_bytes())
print(f"Verified and merged {len(planned)} translated QML/language files into package staging only")
