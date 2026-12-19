#!/usr/bin/env python3
"""The keyboard layouts that Setup > Keyboard > Keyboard Inputs offers: plain data, read without
running anything, and turned into the layouts that Hyprland gets."""
import importlib
import os
import pathlib
import sys
import tempfile
import unittest
from unittest import mock

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
D = os.path.join(ROOT, "desktop")


class Layouts(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        sys.dont_write_bytecode = True
        with mock.patch.dict(os.environ, OMARCHY_PATH=D), mock.patch.object(sys, "path", [os.path.join(D, "default/input-methods")] + sys.path):
            cls.setup = importlib.import_module("typing_setup")
        with mock.patch("subprocess.run", side_effect=AssertionError("reading the layouts runs a program")):
            cls.catalog = cls.setup.keyboard_catalog()

    def test_catalog(self):
        for key, label in {"us": "English (US)", "us:dvorak": "English (US, Dvorak)", "us:colemak": "English (US, Colemak)",
                           "gb": "English (UK)", "bg:phonetic": "Bulgarian", "cz:qwerty": "Czech", "ch:fr": "French (Switzerland)",
                           "ch": "German (Switzerland)", "kr:kr104": "Korean", "la": "Lao", "rs:latin": "Serbian", "ua": "Ukrainian"}.items():
            self.assertEqual(self.catalog.get(key), label, key)
        self.assertEqual(len(self.catalog), 48)

    def test_data(self):
        with open(os.path.join(D, "default/input-methods/keyboard-layouts.tsv"), encoding="utf-8") as f:
            lines = f.read().splitlines()
        self.assertIn("setup-form.sh", lines[0])
        rows = {line.split("\t")[0]: line.split("\t")[1:] for line in lines[1:]}
        self.assertEqual(len(rows), len(lines) - 1)
        self.assertEqual({len(row) for row in rows.values()}, {2})
        self.assertEqual(rows["English (US)"], ["us", "-"])
        self.assertEqual(rows["Bulgarian"], ["bg", "phonetic"])

    def read_rows(self, text):
        with tempfile.TemporaryDirectory() as d:
            path = pathlib.Path(d, "default/input-methods")
            path.mkdir(parents=True)
            (path / "keyboard-layouts.tsv").write_text(text, encoding="utf-8")
            with mock.patch.object(self.setup.setup, "ROOT", pathlib.Path(d)):
                return self.setup.keyboard_catalog()

    def test_blank_lines(self):
        self.assertEqual(self.read_rows("# c\n\nDanish\tdk\t-\n  \nLao\tla\t-\n"), {"dk": "Danish", "la": "Lao"})

    def test_malformed_line(self):
        for line in ("Danish dk -", "Danish\tdk", "Danish\tdk\t-\tx"):
            with self.assertRaisesRegex(ValueError, r"keyboard-layouts\.tsv:3: .*Danish"):
                self.read_rows("# c\nLao\tla\t-\n" + line + "\n")

    def test_values(self):
        for selected, want in ((["us"], ("us", "")), (["us:dvorak"], ("us", "dvorak")), (["us", "dk"], ("us,dk", ",")),
                               (["bg:phonetic"], ("us,bg", ",phonetic")), (["ua", "us"], ("us,ua", ",")), (["de", "ru"], ("de,ru", ","))):
            self.assertEqual(self.setup.keyboard_values(selected), want, selected)

    def test_unknown(self):
        """A layout that is in use but not in the list keeps its own name."""
        rows = self.setup.picker_rows(self.catalog, ["xx:odd", "us"])
        self.assertEqual(list(rows)[:2], ["xx:odd", "us"])
        self.assertEqual(rows["xx:odd"], "\txx:odd")
        self.assertEqual(self.setup.keyboard_values(["xx:odd"]), ("xx", "odd"))


if __name__ == "__main__":
    unittest.main()
