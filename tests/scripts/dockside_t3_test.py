"""Compare T3's latest-run lookups using only synthetic databases."""
import os
from pathlib import Path
import sqlite3
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts"))
import dockside_t3


class LatestRuns(unittest.TestCase):
    def database(self, suffix=""):
        home = Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.enterContext(patch.dict(os.environ, T3CODE_HOME=str(home)))
        (home / "userdata").mkdir()
        db = sqlite3.connect(home / "userdata/statev2.sqlite")
        self.addCleanup(db.close)
        db.executescript("""
          CREATE TABLE orchestration_v2_projection_threads
            (thread_id TEXT PRIMARY KEY, title, payload_json, updated_at, archived_at, deleted_at);
          CREATE TABLE orchestration_v2_projection_runtime_requests (thread_id, status, kind);
          CREATE TABLE orchestration_v2_projection_runs
            (run_id TEXT PRIMARY KEY, thread_id TEXT, status, completed_at, ordinal INTEGER) """ + suffix + """;
          INSERT INTO orchestration_v2_projection_threads VALUES
            ('a','Active','{}','1',NULL,NULL), ('b','Done','{}','2',NULL,NULL),
            ('c','Empty','{}','3',NULL,NULL), ('d','Hidden','{}','4',1,NULL);
          INSERT INTO orchestration_v2_projection_runs VALUES
            ('1','a','running',NULL,2), ('2','a','failed','5',2), ('3','a','completed','9',1),
            ('4','b','running',NULL,1), ('5','b','completed','6',3), ('6','d','running',NULL,1);
        """)
        return db

    def test_indexed_lookup_matches_grouped_scan_with_duplicate_ordinals(self):
        db = self.database()
        db.executescript("""
          INSERT INTO orchestration_v2_projection_threads VALUES ('e','Legacy','{}','1',NULL,NULL);
          INSERT INTO orchestration_v2_projection_runs VALUES
            ('7','e','running',NULL,NULL), ('8','e','completed','4',NULL);
        """)
        self.assertTrue(dockside_t3._latest_runs(db)[0])
        expected = dockside_t3.t3_threads()
        self.assertEqual([(r["id"], r["run"], r["completedAt"]) for r in expected],
                         [("a", "running", None), ("b", "completed", "6"),
                          ("e", "completed", "4"), ("c", None, None)])
        self.assertEqual((expected[0]["strongest"], expected[0]["workingCount"]), (2, 1))
        for order in ("DESC", "ASC"):
            with self.subTest(order=order):
                db.execute("CREATE INDEX latest ON orchestration_v2_projection_runs(thread_id,ordinal " + order + ")")
                self.assertFalse(dockside_t3._latest_runs(db)[0])
                self.assertEqual(dockside_t3.t3_threads(), expected)
                db.execute("DROP INDEX latest")

    def test_incompatible_indexes_keep_the_grouped_scan(self):
        db = self.database()
        grouped = dockside_t3._latest_runs(db)
        for spec in ("(thread_id)", "(thread_id,ordinal DESC) WHERE status='running'",
                     "(thread_id COLLATE NOCASE,ordinal DESC)", "(ordinal,thread_id)",
                     "(thread_id,ordinal DESC,status)"):
            with self.subTest(index=spec):
                db.execute("CREATE INDEX latest ON orchestration_v2_projection_runs" + spec)
                self.assertEqual(dockside_t3._latest_runs(db), grouped)
                with patch.object(dockside_t3, "_latest_runs", return_value=grouped):
                    expected = dockside_t3.t3_threads()
                self.assertEqual(dockside_t3.t3_threads(), expected)
                db.execute("DROP INDEX latest")

    def test_without_rowid_keeps_the_grouped_scan(self):
        db = self.database("WITHOUT ROWID")
        expected = dockside_t3.t3_threads()
        self.assertEqual(len(expected), 3)
        db.execute("CREATE INDEX latest ON orchestration_v2_projection_runs(thread_id,ordinal DESC)")
        self.assertTrue(dockside_t3._latest_runs(db)[0])
        self.assertEqual(dockside_t3.t3_threads(), expected)


if __name__ == "__main__":
    unittest.main()
