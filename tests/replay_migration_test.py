import json
from pathlib import Path
import struct
import sys
import tempfile
import unittest
from datetime import datetime

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from migrate_replay_matches import migrate, plan


class ReplayMigrationTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.folder = Path(tmp.name)
        self.stamp = "2026-12-22 13-12-00"

    def game(self, number, players=("a", "b"), minutes=None):
        start = int(datetime(2026, 12, 22, 13, minutes or number).timestamp())
        names = b"".join(p.encode("utf-16-le").ljust(40, b"\0") for p in players)
        data = struct.pack("<4s7I", b"yrp1", 0x1362, 16, 0, 0, start, 0, 0)
        data += names + struct.pack("<8I", 8000, 5, 1, 0, 0, 0, 0, 0)
        path = self.folder / (self.stamp + ("" if number == 1 else f" ({number})") + ".yrp")
        path.write_bytes(data)
        return path

    def test_skip_ambiguous(self):
        self.game(1)
        self.game(3)
        self.assertFalse(list(plan(self.folder)))
        self.game(2, ("a", "c"))
        self.assertFalse(list(plan(self.folder)))
        self.game(2, minutes=4)
        self.assertFalse(list(plan(self.folder)))
        self.game(2)
        (self.folder / "2026-12-22 13-02-00 G2.yrp").write_bytes(b"existing")
        self.assertFalse(list(plan(self.folder)))
        self.assertEqual(len(list(self.folder.glob("*.yrp"))), 4)

    def test_convert_once(self):
        originals = [self.game(1), self.game(2, ("b", "a")), self.game(3)]
        data = [p.read_bytes() for p in originals]
        self.assertEqual(len(migrate(self.folder)), 3)
        self.assertTrue(all(p.exists() for p in originals))
        if sys.platform == "win32":
            entries = migrate(self.folder, True)
            self.assertEqual(len({item["match"] for item in entries}), 1)
            self.assertEqual([item["game"] for item in entries], [1, 2, 3])
            self.assertEqual([(self.folder / item["new"]).read_bytes() for item in entries], data)
            self.assertEqual(json.loads((self.folder / "replay-matches.json").read_text()), entries)
            self.assertFalse(migrate(self.folder, True))
