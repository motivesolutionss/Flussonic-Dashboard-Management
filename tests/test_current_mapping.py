import json
import unittest
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parents[1]
MAPPING_FILE = BASE_DIR / "channel_categories.json"
STATS_FILE = BASE_DIR / "expected_dashboard_stats.json"


class CurrentMappingTests(unittest.TestCase):
    def test_exact_inventory_and_unique_assignments(self):
        mapping = json.loads(MAPPING_FILE.read_text(encoding="utf-8"))
        stats = json.loads(STATS_FILE.read_text(encoding="utf-8"))

        categories = mapping["categories"]
        assigned = {}
        counts = {}

        for category in categories:
            name = category["name"]
            channels = category.get("include", [])
            counts[name] = len(channels)
            self.assertFalse(category.get("auto_detect", True))
            for channel in channels:
                self.assertNotIn(channel, assigned, f"{channel} mapped twice")
                assigned[channel] = name

        self.assertEqual(len(assigned), stats["flussonic_total_channels"])
        self.assertEqual(counts, stats["category_counts"])
        self.assertNotIn("Pakistani_Bound", counts)
        self.assertIn("Pakistani", counts)
        self.assertEqual(stats["expected_allowed_channels_for_token"], 570)
        self.assertEqual(stats["expected_channel_categories_for_token"], 12)


if __name__ == "__main__":
    unittest.main()
