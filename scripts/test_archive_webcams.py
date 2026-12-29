import io
import json
import tempfile
import unittest
from datetime import datetime, timezone
from pathlib import Path

from PIL import Image

import scripts.archive_webcams as aw
import scripts.scrape_lift_status as sls


def _make_jpeg_bytes(width: int, height: int, rgb: tuple[int, int, int]) -> bytes:
    img = Image.new("RGB", (width, height), rgb)
    # Add mild texture/gradient so JPEG exceeds 4KB when bright
    px = img.load()
    for y in range(height):
        for x in range(width):
            px[x, y] = (
                (rgb[0] + (x * 7 + y * 3) % 25) % 256,
                (rgb[1] + (x * 5 + y * 11) % 25) % 256,
                (rgb[2] + (x * 13 + y * 2) % 25) % 256,
            )
    buf = io.BytesIO()
    img.save(buf, format="JPEG", quality=92)
    return buf.getvalue()


class ArchiveWebcamsTests(unittest.TestCase):
    def test_daylight_gating_and_margin(self):
        # Winter solstice midday in Aviemore is daylight; 22:00 UTC is night.
        midday_winter = datetime(2026, 12, 21, 12, 0, tzinfo=timezone.utc)
        night_winter = datetime(2026, 12, 21, 22, 0, tzinfo=timezone.utc)
        self.assertTrue(aw.is_highland_daylight(midday_winter))
        self.assertFalse(aw.is_highland_daylight(night_winter))

        # Check 20-min margin around sunrise
        sunrise, _sunset = aw.highland_daylight_window_utc(midday_winter)
        self.assertTrue(aw.is_highland_daylight(sunrise))
        self.assertFalse(
            aw.is_highland_daylight(
                datetime.fromtimestamp(sunrise.timestamp() - 25 * 60, tz=timezone.utc)
            )
        )

    def test_force_capture_bypasses_night_gate(self):
        night = datetime(2026, 12, 21, 23, 0, tzinfo=timezone.utc)
        bright_bytes = _make_jpeg_bytes(960, 540, (180, 200, 220))
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp)
            skipped = aw.run_archive(
                out,
                now_utc=night,
                force_capture=False,
                fetcher=lambda _url: bright_bytes,
            )
            self.assertTrue(skipped["skipped_dark"])
            self.assertEqual(skipped["captured"], 0)

            forced = aw.run_archive(
                out,
                now_utc=night,
                force_capture=True,
                fetcher=lambda _url: bright_bytes,
            )
            self.assertFalse(forced["skipped_dark"])
            self.assertEqual(forced["captured"], len(aw.WEBCAM_FEEDS))

    def test_rejects_small_or_dark_images_and_resizes_bright_images(self):
        small_bytes = b"tiny"
        res_small, reason_small = aw.validate_and_process_image(small_bytes)
        self.assertIsNone(res_small)
        self.assertIn("too_small", reason_small)

        # Pitch black 960x540 image -> must be >= 4KB or force high quality, test pure black
        dark_img = Image.new("RGB", (960, 540), (4, 5, 6))
        dark_buf = io.BytesIO()
        dark_img.save(dark_buf, format="JPEG", quality=100)
        # Ensure it's >= 4KB by passing min_bytes=100 so we specifically exercise luminance gate
        res_dark, reason_dark = aw.validate_and_process_image(
            dark_buf.getvalue(),
            min_bytes=100,
        )
        self.assertIsNone(res_dark)
        self.assertIn("too_dark", reason_dark)

        bright_bytes = _make_jpeg_bytes(1280, 720, (175, 195, 210))
        res_ok, _ = aw.validate_and_process_image(bright_bytes, min_bytes=1000)
        self.assertIsNotNone(res_ok)
        with Image.open(io.BytesIO(res_ok)) as out_im:
            self.assertLessEqual(out_im.width, 720)

    def test_pruning_and_manifest_generation(self):
        now = datetime(2026, 12, 28, 12, 0, tzinfo=timezone.utc)
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp)
            cam_dir = out / "frames" / "cairngorm" / "base_station"
            cam_dir.mkdir(parents=True, exist_ok=True)
            stale = cam_dir / "2026-12-25T10.jpg"  # 74h old -> pruned
            fresh_1 = cam_dir / "2026-12-27T11.jpg"
            fresh_2 = cam_dir / "2026-12-28T11.jpg"
            for f in (stale, fresh_1, fresh_2):
                f.write_bytes(b"jpgdata")

            removed = aw.prune_old_frames(out, now, retention_hours=72)
            self.assertEqual(removed, 1)
            self.assertFalse(stale.exists())
            self.assertTrue(fresh_1.exists())
            self.assertTrue(fresh_2.exists())

            manifest = aw.build_manifest(out, now)
            entries = manifest["cams"]["cairngorm/base_station"]
            self.assertEqual(
                [e["ts"] for e in entries],
                ["2026-12-27T11:00:00Z", "2026-12-28T11:00:00Z"],
            )
            self.assertTrue((out / "manifest.json").exists())

    def test_lecht_webcams_and_slugs_match_new_site(self):
        lecht_cams = [
            (aw.slugify_cam_title(title), url)
            for hill_id, title, url in aw.WEBCAM_FEEDS
            if hill_id == "lecht"
        ]
        self.assertEqual(
            lecht_cams,
            [
                ("upper_chairlift", "https://www.lecht.co.uk/feeds/webcams/ski-lifts"),
                ("lower_chairlift", "https://www.lecht.co.uk/feeds/webcams/car-park"),
                ("magic_carpets", "https://www.lecht.co.uk/feeds/webcams/webcam-3"),
                (
                    "a939_cock_bridge_strathdon_snow_gate",
                    "https://www.snowgatecameras.co.uk/strathdon/image.jpg",
                ),
            ],
        )

    def test_parse_lecht_cms_json_and_utf8_decoding(self):
        cms_payload = {
            "mountain": {
                "notice": "Factory is continuing to produce snow onto the Wren beginners slope",
                "today": {
                    "label": "Open today",
                    "note": "Today on the hill: little wind at Caf\u00e9 & Wren’s slope.",
                },
                "roadNote": "",
                "roads": [
                    {"name": "A939 Strathdon", "status": "Open"},
                    {"name": "A939 Tomintoul", "status": "Closed"},
                ],
                "assets": [
                    {"name": "Eagle 1", "type": "lift", "status": "closed"},
                    {"name": "Wren Sunkid", "type": "lift", "status": "open"},
                    {"name": "Wren", "type": "run", "status": "open"},
                    {"name": "Café", "type": "facility", "status": "open"},
                ],
            }
        }
        escaped = json.dumps(cms_payload, ensure_ascii=False).replace("'", "\\'")
        html = f"<html><script>window.LECHT_CMS=JSON.parse('{escaped}');</script></html>"

        parsed = sls.parse_lecht(html)
        self.assertEqual(parsed["parsedRowCount"], 2)
        self.assertEqual(parsed["liftsOpen"], 1)
        self.assertEqual(parsed["runsOpen"], 1)
        self.assertEqual(parsed["liftStatuses"]["Wren Magic Carpet"], "Open")
        self.assertEqual(parsed["liftStatuses"]["Eagle T-Bar"], "Closed")
        self.assertIn("Factory is continuing to produce snow", parsed["opsNote"])
        self.assertIn("Café", parsed["opsNote"])
        self.assertEqual(parsed["resortRoadGateStatus"], "closed")
        self.assertEqual(
            parsed["resortRoadGates"],
            ["A939 Strathdon: Open", "A939 Tomintoul: Closed"],
        )

    def test_parse_lecht_html_fallback_and_road_merge(self):
        html = """
        <section class="mountain-report-page lecht-module-report">
          <aside class="lecht-module-notice"><strong>Snow making on Wren</strong></aside>
          <div class="road-status">
            <div class="road-row"><span>A939 Strathdon</span><strong>Open</strong></div>
            <div class="road-row"><span>A939 Tomintoul</span><strong>Caution</strong></div>
          </div>
          <ul class="lift-status-list">
            <li class="lift-guide-item"><span>Wren Sunkid</span><strong>Open</strong></li>
            <li class="lift-guide-item"><span>Eagle 1</span><strong>Closed</strong></li>
          </ul>
          <section class="daily-copy"><p>Cold crisp morning.</p></section>
        </section>
        """
        parsed = sls.parse_lecht(html)
        self.assertEqual(parsed["parsedRowCount"], 2)
        self.assertEqual(parsed["liftsOpen"], 1)
        self.assertEqual(parsed["liftStatuses"]["Wren Magic Carpet"], "Open")
        self.assertEqual(parsed["resortRoadGateStatus"], "caution")
        self.assertIn("Snow making on Wren", parsed["opsNote"])
        self.assertIn("Cold crisp morning.", parsed["opsNote"])

        merged_status, merged_gates = sls.merge_road_gate_status(
            "open",
            ["A939 Cock Bridge: Open"],
            parsed["resortRoadGateStatus"],
            parsed["resortRoadGates"],
        )
        self.assertEqual(merged_status, "caution")
        self.assertIn("A939 Tomintoul: Caution", merged_gates)

        fb_status, fb_gates = sls.merge_road_gate_status(
            "unknown", [], "closed", ["A939 Tomintoul: Closed"]
        )
        self.assertEqual(fb_status, "closed")
        self.assertEqual(fb_gates, ["A939 Tomintoul: Closed"])


if __name__ == "__main__":
    unittest.main()
