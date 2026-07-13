#!/usr/bin/env python3
from __future__ import annotations

import importlib.util
import os
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def load_app():
    temp_dir = tempfile.TemporaryDirectory()
    os.environ["DATA_DIR"] = temp_dir.name
    os.environ["CUSTOMERS_FILE"] = str(ROOT / "customers.json")
    os.environ["FLUSSONIC_CONFIG_FILE"] = str(ROOT / "missing-test.conf")
    spec = importlib.util.spec_from_file_location("app_category_test", ROOT / "app.py")
    module = importlib.util.module_from_spec(spec)
    assert spec.loader is not None
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    module._test_temp_dir = temp_dir
    return module


APP = load_app()


def channel(name: str, category: str) -> dict:
    return {
        "name": name,
        "title": name,
        "categories": [category],
        "exists_on_flussonic": True,
        "links": {
            "hls": f"http://example/{name}/index.m3u8?token=t",
            "mpegts": f"http://example/{name}/mpegts?token=t",
            "dash": f"http://example/{name}/manifest.mpd?token=t",
        },
    }


class CategoryDownloadTests(unittest.TestCase):
    def setUp(self) -> None:
        self.dashboard = {
            "channel_categories": [
                {"name": "Bangla", "channels": ["Bangla_A", "Bangla_B"]},
                {"name": "Pakistan", "channels": ["Pk_A"]},
            ],
            "allowed_channels": [
                channel("Bangla_A", "Bangla"),
                channel("Pk_A", "Pakistan"),
                channel("Bangla_B", "Bangla"),
            ],
            "active_channels": [],
            "unused_channels": [],
            "new_channels": [],
        }

    def test_only_requested_category_is_returned(self) -> None:
        selected = APP.category_channels_for_download(self.dashboard, "Bangla")
        self.assertEqual([item["name"] for item in selected], ["Bangla_A", "Bangla_B"])
        playlist = APP.m3u_content(selected, "hls")
        self.assertIn("Bangla_A", playlist)
        self.assertIn("Bangla_B", playlist)
        self.assertNotIn("Pk_A", playlist)

    def test_unavailable_category_is_rejected(self) -> None:
        with self.assertRaisesRegex(ValueError, "not available"):
            APP.category_channels_for_download(self.dashboard, "Indian_HD")

    def test_unicode_category_name_is_supported(self) -> None:
        dashboard = {
            "channel_categories": [{"name": "پاکستانی", "channels": ["Pk_A"]}],
            "allowed_channels": [channel("Pk_A", "پاکستانی")],
        }
        selected = APP.category_channels_for_download(dashboard, "پاکستانی")
        self.assertEqual([item["name"] for item in selected], ["Pk_A"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
