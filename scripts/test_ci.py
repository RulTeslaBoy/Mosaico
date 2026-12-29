import unittest
import re
from pathlib import Path
from select_simulator import choose as simulator
from select_xcode import choose as xcode


class SelectionTests(unittest.TestCase):
    def test_xcode_version(self):
        self.assertEqual(xcode([("default", "Xcode 27.0"), ("a", "Xcode 26.9"),
                                ("b", "Xcode 26.10\nBuild version X"),
                                ("beta", "Xcode 26.11")]), "b")

    def test_no_xcode(self):
        with self.assertRaises(RuntimeError):
            xcode([("default", "Xcode 27.0")])

    def test_simulator_version(self):
        def device(name, udid, available=True):
            return dict(name=name, udid=udid, isAvailable=available)
        self.assertEqual(simulator({
            "runtime.iOS-27-0": [device("iPhone", "wrong")],
            "runtime.iOS-26-1": [device("iPhone Pro", "old")],
            "runtime.iOS-26-2": [device("iPad", "tablet"), device("iPhone", "ready"),
                                 device("iPhone Pro", "missing", False)]}), "ready")

    def test_ipad(self):
        devices = {"runtime.iOS-26-3": [
            dict(name="iPhone", udid="phone", isAvailable=True),
            dict(name="iPad Pro", udid="offline", isAvailable=False),
            dict(name="iPad Air", udid="tablet", isAvailable=True)]}
        self.assertEqual(simulator(devices, "iPad"), "tablet")
        self.assertEqual(simulator(devices), "phone")

    def test_languages(self):
        root = Path(__file__).resolve().parents[1]
        keys = set()
        for folder in ("App", "Core", "Services", "Features", "DesignSystem"):
            for source in (root / folder).rglob("*.swift"):
                keys.update(re.findall(r'tr\("([^"]+)"\)', source.read_text()))
        reference = None
        for code in ("es", "en", "zh-Hans"):
            lines = (root / "App" / (code + ".lproj") / "Localizable.strings").read_text().splitlines()
            table = set()
            for line in lines:
                match = re.fullmatch(r'"([^"]+)" = "([^"]+)";', line)
                self.assertIsNotNone(match, line)
                self.assertNotIn(match[1], table)
                table.add(match[1])
            self.assertFalse(keys - table, keys - table)
            if reference is None:
                reference = table
            self.assertEqual(table, reference)

    def test_no_simulator(self):
        with self.assertRaises(RuntimeError):
            simulator({})


if __name__ == "__main__":
    unittest.main()
