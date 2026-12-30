#!/usr/bin/env python3
"""Installer message locale and package-only behavior, using temporary fake XDG data."""
# SPDX-License-Identifier: GPL-3.0-only
from pathlib import Path
import json
import os
import shutil
import subprocess
import tempfile
import unittest

PROJECT = Path(__file__).resolve().parents[1]
SCRIPT = PROJECT / "scripts"
APP_ID = "online.zombold.smoothshell"


class CliLocale(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.data = self.root / "xdg"
        self.data.mkdir()
        self.env = {k: v for k, v in os.environ.items()
                    if k not in {"LC_ALL", "LC_MESSAGES", "LANG", "LANGUAGE"}}
        self.env.update(HOME=str(self.root), XDG_DATA_HOME=str(self.data))
        self.install_tree = self.root / "source"
        (self.install_tree / "scripts").mkdir(parents=True)
        shutil.copy2(SCRIPT / "install-user.sh", self.install_tree / "scripts")
    def run_script(self, name, args=(), locale=None, stdin=None, isolated_install=False):
        source = self.install_tree / "scripts" if isolated_install else SCRIPT
        return subprocess.run(["sh", str(source / name), *map(str, args)],
                              env={**self.env, **(locale or {})},
                              input=stdin, text=True, capture_output=True, check=False)

    def test_locale_precedence_and_fallback(self):
        cases = [
            ({}, False),
            ({"LANG": "ru_RU.UTF-8"}, True),
            ({"LANG": "ru"}, True),
            ({"LANG": "en_US.UTF-8"}, False),
            ({"LANG": "de_DE.UTF-8"}, False),
            ({"LANG": "ru", "LC_MESSAGES": "en_US"}, False),
            ({"LANG": "en", "LC_MESSAGES": "ru_RU"}, True),
            ({"LANG": "ru", "LC_ALL": "C", "LANGUAGE": "ru"}, False),
            ({"LANG": "ru", "LC_ALL": "C.UTF-8", "LANGUAGE": "ru"}, False),
            ({"LANG": "en", "LC_MESSAGES": "en", "LC_ALL": "ru_RU"}, True),
            ({"LANG": "en_US.UTF-8", "LANGUAGE": "fr:ru:en"}, True),
            ({"LANG": "ru_RU.UTF-8", "LANGUAGE": "en:ru"}, False),
            ({"LANG": "fr_FR.UTF-8", "LANGUAGE": "fr:de"}, False),
        ]
        for env, russian in cases:
            with self.subTest(env=env):
                restore = self.run_script("restore-package.sh", locale=env)
                self.assertEqual(restore.returncode, 1)
                self.assertEqual(restore.stdout, "")
                self.assertIn("Укажите" if russian else "Specify", restore.stderr)
                install = self.run_script("install-user.sh", locale=env, isolated_install=True)
                self.assertEqual(install.returncode, 1)
                self.assertEqual(install.stdout, "")
                self.assertIn("Выполните" if russian else "Run scripts/build.sh", install.stderr)
                uninstall = self.run_script("uninstall-user.sh", locale=env, stdin="n\n")
                self.assertEqual(uninstall.returncode, 0)
                self.assertIn("Убрать" if russian else "Remove the installed", uninstall.stdout)
                self.assertIn("[y/N] ", uninstall.stdout)
                self.assertEqual(list(self.data.iterdir()), [])

    def create_package(self, path, value):
        path.mkdir(parents=True)
        (path / "metadata.json").write_text(json.dumps({"Id": APP_ID}))
        (path / "dummy").write_text(value)

    def test_restore_and_uninstall_both_languages(self):
        for lang, restored, backup_msg in [
            ("en_US.UTF-8", "Restored only package", "Backup:"),
            ("ru_RU.UTF-8", "Восстановлен только пакет", "Резерв:"),
        ]:
            with self.subTest(lang=lang):
                self.data = self.root / lang
                self.data.mkdir()
                self.env["XDG_DATA_HOME"] = str(self.data)
                backup = self.data / "smooth-plasma-backups" / "shell-test"
                installed = self.data / "plasma/plasmoids" / APP_ID
                self.create_package(backup, "previous")
                self.create_package(installed, "new")
                config = self.data / "unrelated-settings"
                config.write_text("unchanged")
                unknown = self.data / "smooth-plasma-backups" / "other-test"
                unknown.mkdir()
                bad = self.run_script("restore-package.sh", (unknown,), {"LANG": lang})
                self.assertEqual(bad.returncode, 1)
                self.assertIn("Unknown backup" if lang.startswith("en") else "Неизвестный резерв", bad.stderr)
                self.assertEqual((installed / "dummy").read_text(), "new")
                res = self.run_script("restore-package.sh", (backup,), {"LANG": lang})
                self.assertEqual(res.returncode, 0, res.stderr)
                self.assertIn(restored, res.stdout)
                self.assertEqual((installed / "dummy").read_text(), "previous")
                self.assertEqual(config.read_text(), "unchanged")
                res = self.run_script("uninstall-user.sh", locale={"LANG": lang}, stdin="y\n")
                self.assertEqual(res.returncode, 0, res.stderr)
                self.assertIn(backup_msg, res.stdout)
                self.assertFalse(installed.exists())
                self.assertEqual(config.read_text(), "unchanged")
                archived = list((self.data / "smooth-plasma-backups").glob("uninstall-*"))
                self.assertEqual(len(archived), 1)
                self.assertEqual((archived[0] / "shell/dummy").read_text(), "previous")

    def test_shell_syntax(self):
        for path in [*SCRIPT.glob("*.sh"), PROJECT / "switcher/install-local.sh"]:
            with self.subTest(path=path.name):
                self.assertEqual(subprocess.run(["sh", "-n", str(path)], capture_output=True).returncode, 0)


if __name__ == "__main__":
    unittest.main(verbosity=2)
