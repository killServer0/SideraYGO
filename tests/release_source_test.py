import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import zipfile

from tools import check_release_source as check


def archive(files):
    raw = io.BytesIO()
    with zipfile.ZipFile(raw, "w") as output:
        for name, data in files.items():
            output.writestr(name, data)
    return raw.getvalue()


class ReleaseSourceTest(unittest.TestCase):
    def test_lost_overlay_and_missing_feature_tests(self):
        base = {"client-qt/qml/Main.qml": b"interval: 120"}
        shipped = {"client-qt/qml/Main.qml": b'interval: 50\nobjectName: "showKnownArt"',
                   "client-qt/src/chain_candidates.h": b"helper",
                   "client-qt/tests/x.qml": b"function test_columns() {}"}
        candidate = {**base, "client-qt/tests/x.qml": b""}
        self.assertEqual(check.losses(shipped, base, candidate), {
            "overlay:client-qt/qml/Main.qml", "file:client-qt/src/chain_candidates.h",
            "overlay:client-qt/tests/x.qml", "qml:showKnownArt", "test:client-qt/tests/x.qml:columns"})
        self.assertFalse(check.losses(shipped, base, shipped))

    def test_client_binary(self):
        names = " ".join(check.REQUIRED)
        check.check_package(names.encode("utf-16-le"))
        with self.assertRaisesRegex(ValueError, "showKnownArt"):
            check.check_package(names.replace("showKnownArt", "").encode("utf-16-le"))

    def test_preflight(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder)
            old = archive({"client-qt/main.qml": 'objectName: "first"'})
            (path / "source-12.zip").write_bytes(old)
            (path / "inputs.json").write_text(json.dumps({
                "sourceCommit": "f" * 40, "build": 12, "sourceSha256": check.digest(old)}))
            exe = " ".join(check.REQUIRED).encode("utf-16-le")
            with self.assertRaisesRegex(ValueError, "preceding"):
                check.prepare(path, 14, exe)
            current = {"client-qt/main.qml": 'objectName: "second"'}
            with patch.object(check, "git", side_effect=[old, b"dirty"]):
                with self.assertRaisesRegex(ValueError, "pending changes"):
                    check.prepare(path, 13, exe)
            with patch.object(check, "git", side_effect=[old, b"", b"f" * 40, archive(current)]):
                with self.assertRaisesRegex(ValueError, "qml:first"):
                    check.prepare(path, 13, exe)
            current["docs/release-notes/13.removals.txt"] = "qml:first"
            with patch.object(check, "git", side_effect=[old, b"", b"f" * 40, archive(current), b""]):
                snap, inputs = check.prepare(path, 13, exe)
                self.assertEqual(inputs["reviewedRemovals"], ["qml:first"])
                self.assertEqual(check.digest(snap), inputs["sourceSha256"])
            (path / "source-12.zip").write_bytes(old + b"x")
            with self.assertRaisesRegex(ValueError, "checksum"):
                check.prepare(path, 13, exe)
