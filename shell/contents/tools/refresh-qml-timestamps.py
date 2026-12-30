#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""Refresh only this user's Smooth Shell QML/JS source mtimes.

A reproducible plasmoid ZIP intentionally has fixed entry timestamps. Qt's disk
cache can match those old timestamps at the same installed URL on upgrade.
Never remove cache directories; refresh the widget's own source timestamps.
"""
import argparse
import json
import os
from pathlib import Path
import stat
import time

ID = "online.zombold.smoothshell"
FLAGS = os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC
DIR_FLAGS = FLAGS | os.O_DIRECTORY

def checked(fd, regular=False):
    st = os.fstat(fd)
    if st.st_uid != os.getuid() or (regular and (not stat.S_ISREG(st.st_mode) or st.st_nlink != 1)):
        raise ValueError("unsafe package entry")
    return st

def refresh(package):
    # Reject symlinks/hardlinks, including source directories and metadata.
    root = os.open(package, DIR_FLAGS)
    opened = []
    try:
        checked(root)
        meta = os.open("metadata.json", FLAGS, dir_fd=root)
        try:
            st = checked(meta, True)
            if st.st_size > 65536:
                raise ValueError("unsafe package metadata")
            manifest = json.loads(os.read(meta, 65537))
            if manifest.get("KPlugin", {}).get("Id") != ID:
                raise ValueError("not a Smooth Shell package")
        finally:
            os.close(meta)
        contents = os.open("contents", DIR_FLAGS, dir_fd=root)
        try:
            checked(contents)
            ui = os.open("ui", DIR_FLAGS, dir_fd=contents)
            try:
                checked(ui)
                # Read only own ui directory. fwalk never follows symlink dirs.
                for _, dirs, names, directory in os.fwalk(".", dir_fd=ui, follow_symlinks=False):
                    checked(directory)
                    for name in dirs:
                        s = os.stat(name, dir_fd=directory, follow_symlinks=False)
                        if not stat.S_ISDIR(s.st_mode) or s.st_uid != os.getuid():
                            raise ValueError("unsafe source directory")
                    for name in names:
                        if not name.endswith((".qml", ".js")):
                            continue
                        fd = os.open(name, FLAGS, dir_fd=directory)
                        try:
                            s = checked(fd, True)
                            opened.append((fd, s))
                        except BaseException:
                            os.close(fd)
                            raise
            finally:
                os.close(ui)
        finally:
            os.close(contents)
        if not opened:
            raise ValueError("no QML/JS source")
        # A distinct timestamp even on rapid repeated invocations. Jumping only
        # one second past the current value handles coarse filesystem precision.
        stamp = max(time.time_ns(), max(s.st_mtime_ns for _, s in opened) + 1_000_000_000)
        touched = []
        try:
            for fd, s in opened:
                os.utime(fd, ns=(s.st_atime_ns, stamp))
                touched.append((fd, s))
        except BaseException:
            for fd, s in touched:
                os.utime(fd, ns=(s.st_atime_ns, s.st_mtime_ns))
            raise
        return len(opened)
    finally:
        for fd, _ in opened:
            os.close(fd)
        os.close(root)

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--staged-package", type=Path, help=argparse.SUPPRESS)
    arg = parser.parse_args()
    data = Path(os.environ.get("XDG_DATA_HOME") or Path.home()/".local/share")
    package = arg.staged_package or data/"plasma/plasmoids"/ID
    try:
        if not package.is_absolute() or ".." in package.parts:
            raise ValueError("invalid package path")
        print(f"Refreshed {refresh(package)} Smooth Shell QML/JS source timestamps.")
        return 0
    except (OSError, ValueError, TypeError, AttributeError):
        print("Smooth Shell QML timestamp refresh refused; package or source path was unsafe or unavailable.", file=__import__("sys").stderr)
        return 2

if __name__ == "__main__":
    raise SystemExit(main())
