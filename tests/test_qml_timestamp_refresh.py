#!/usr/bin/env python3
import importlib.util
import pathlib
import tempfile
import unittest
import os
import hashlib
import json
P=pathlib.Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location("refresh",P/"scripts/refresh-qml-timestamps.py")
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)

class Refresh(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory()
        self.root=pathlib.Path(self.tmp.name)/"package";self.ui=self.root/"contents/ui";self.ui.mkdir(parents=True)
        (self.root/"metadata.json").write_text(json.dumps({"KPlugin":{"Id":m.ID}}))
        self.qml=self.ui/"main.qml";self.qml.write_text("import QtQuick\nItem {}")
        self.js=self.ui/"logic.js";self.js.write_text("function one(){return 1}")
        self.other=self.ui/"native.so";self.other.write_bytes(b"untouched")
        self.old=315532800000000000
        for p in (self.qml,self.js,self.other):os.utime(p,ns=(self.old,self.old))
    def tearDown(self):
        self.tmp.cleanup()
    def test_only_own_qml_js(self):
        a,b,c=[p.read_bytes() for p in (self.qml,self.js,self.other)]
        for p in (self.qml,self.js,self.other):os.utime(p,ns=(self.old,self.old))
        self.assertEqual(m.refresh(self.root),2)
        for p in (self.qml,self.js):
            self.assertGreater(p.stat().st_mtime_ns,self.old)
            self.assertEqual(p.stat().st_atime_ns,self.old)
        self.assertEqual(self.other.stat().st_mtime_ns,self.old)
        self.assertEqual([p.read_bytes() for p in (self.qml,self.js,self.other)],[a,b,c])
        prev=self.qml.stat().st_mtime_ns
        m.refresh(self.root)
        self.assertGreater(self.qml.stat().st_mtime_ns,prev)
    def test_other_package(self):
        (self.root/"metadata.json").write_text('{"KPlugin":{"Id":"other"}}')
        with self.assertRaises(ValueError):m.refresh(self.root)
        self.assertEqual(self.qml.stat().st_mtime_ns,self.old)
    def test_symlink_refused(self):
        (self.ui/"outside.js").symlink_to(self.other)
        with self.assertRaises(OSError):m.refresh(self.root)
        self.assertEqual(self.other.stat().st_mtime_ns,self.old)
        self.assertEqual(self.qml.stat().st_mtime_ns,self.old)
    def test_hardlink_refused(self):
        os.link(self.other,self.ui/"outside.js")
        with self.assertRaises(ValueError):m.refresh(self.root)
        self.assertEqual(self.other.stat().st_mtime_ns,self.old)
        self.assertEqual(self.qml.stat().st_mtime_ns,self.old)
    def test_symlink_directory_refused(self):
        (self.ui/"outside").symlink_to(self.root,target_is_directory=True)
        with self.assertRaises(ValueError):m.refresh(self.root)
        self.assertEqual(self.qml.stat().st_mtime_ns,self.old)

if __name__=="__main__":unittest.main()
