"""Spuštění ze složky server/:  python -m unittest discover tests"""

import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from app.places import Places  # noqa: E402
from app.storage import LOGIN_WINDOW_S, MAX_LOGIN_FAILURES, ScanStorage  # noqa: E402


class OstravaRulesTest(unittest.TestCase):
    def setUp(self):
        self.places = Places()

    def _container(self, address, *accepts):
        return {"kind": "container", "address": address, "accepts": list(accepts)}

    def test_plastic_container_takes_metal_and_cartons_only_in_ostrava(self):
        for category in ("kovy", "kartony"):
            self.assertTrue(self.places._accepts(self._container("Ostrava – Poruba", "plastic"), category))
            self.assertFalse(self.places._accepts(self._container("Ostravská 1, Opava", "plastic"), category))
            self.assertFalse(self.places._accepts(self._container("Ostrava – Poruba", "glass"), category))

    def test_nearest_in_ostrava_is_same_as_plastic(self):
        plast = self.places.nearest("plast", 49.8356, 18.2923)[0]["id"]
        for category in ("kovy", "kartony"):
            self.assertEqual(self.places.nearest(category, 49.8356, 18.2923)[0]["id"], plast)


class LoginLimitTest(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.storage = ScanStorage(Path(self._tmp.name))

    def test_blocks_after_limit_and_releases_after_window(self):
        for _ in range(MAX_LOGIN_FAILURES):
            self.assertEqual(self.storage.reserve_login_attempt("a", now=1000), 0)
        self.assertGreater(self.storage.reserve_login_attempt("a", now=1001), 0)
        self.assertEqual(self.storage.reserve_login_attempt("b", now=1001), 0)
        self.assertEqual(self.storage.reserve_login_attempt("a", now=1000 + LOGIN_WINDOW_S), 0)

    def test_success_clears_failures(self):
        for _ in range(MAX_LOGIN_FAILURES):
            self.storage.reserve_login_attempt("a")
        self.storage.clear_login_attempts("a")
        self.assertEqual(self.storage.reserve_login_attempt("a"), 0)


if __name__ == "__main__":
    unittest.main()
