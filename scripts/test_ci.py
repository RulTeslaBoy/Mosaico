import unittest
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

    def test_no_simulator(self):
        with self.assertRaises(RuntimeError):
            simulator({})


if __name__ == "__main__":
    unittest.main()
