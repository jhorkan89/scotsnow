#!/usr/bin/env python3
"""
ScotSnow 48-Hour Daylight Webcam Archiver.

Mirrors the Big 5 still webcam URLs from lib/data/catalog/hills_catalog.dart,
verifies Highland daylight hours (Aviemore 57.19, -3.83 with +/-20m twilight margin),
rejects invalid or pitch-black nighttime frames (<4 KB or mean luminance < 18/255),
resizes frames to max width 720px (JPEG q=75), prunes frames older than 72 hours,
and writes manifest.json at the archive root.
"""

from __future__ import annotations

import argparse
from datetime import datetime, timedelta, timezone
import io
import json
import math
import os
from pathlib import Path
import re
import sys
import urllib.error
import urllib.request

from PIL import Image, ImageStat

HIGHLAND_LAT = 57.19
HIGHLAND_LON = -3.83
DEFAULT_MARGIN_MINUTES = 20
RETENTION_HOURS = 72
MAX_WIDTH = 720
JPEG_QUALITY = 75
MIN_BYTES = 4096
MIN_DIMENSION = 64
MIN_MEAN_LUMINANCE = 18.0
USER_AGENT = (
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
)


def slugify_cam_title(title: str) -> str:
    """Canonical camId slug matching Dart WebcamArchiveService.camIdFor."""
    return re.sub(r"[^a-z0-9]+", "_", title.lower()).strip("_")


# Exact mirror of still WebcamFeed entries in lib/data/catalog/hills_catalog.dart
WEBCAM_FEEDS: list[tuple[str, str, str]] = [
    # Cairngorm Mountain (10)
    ("cairngorm", "Base Station", "https://www.cairngormmountain.co.uk/wp-content/uploads/webcams/BaseStation-full.jpg"),
    ("cairngorm", "Lower Slopes", "https://www.cairngormmountain.co.uk/wp-content/uploads/webcams/cottamsway-full.jpg"),
    ("cairngorm", "Fiacaill Ridge", "https://www.cairngormmountain.co.uk/wp-content/uploads/webcams/fiacaillridge-full.jpg"),
    ("cairngorm", "Gunbarrel", "https://www.cairngormmountain.co.uk/wp-content/uploads/webcams/gunbarrel-full.jpg"),
    ("cairngorm", "Loch Morlich", "https://www.cairngormmountain.co.uk/wp-content/uploads/webcams/morlich-full.jpg"),
    ("cairngorm", "Lower Carpark", "https://www.cairngormmountain.co.uk/wp-content/uploads/webcams/lowercarpark-full.jpg"),
    ("cairngorm", "Main Carpark", "https://www.cairngormmountain.co.uk/wp-content/uploads/webcams/maincarpark-full.jpg"),
    ("cairngorm", "Zigzags", "https://www.cairngormmountain.co.uk/wp-content/uploads/webcams/zigzags-full.jpg"),
    ("cairngorm", "White Lady", "https://www.cairngormmountain.co.uk/wp-content/uploads/webcams/whitelady-full.jpg"),
    ("cairngorm", "Sunkid", "https://www.cairngormmountain.co.uk/wp-content/uploads/webcams/sunkid-full.jpg"),
    # Glenshee Ski Centre (1)
    ("glenshee", "A93 Braemar Snow Gate", "https://www.snowgatecameras.co.uk/braemar/image.jpg"),
    # Glencoe Mountain Resort (12)
    ("glencoe", "Flypaper & East Ridge", "https://www.winterhighland.info/cams/glencoe/flypaper.jpeg"),
    ("glencoe", "Base of Access Chair & Downhill Bike Tracks", "https://www.winterhighland.info/cams/glencoe/base.jpeg"),
    ("glencoe", "Base of Access Chair (366m)", "https://www.winterhighland.info/cams/glencoe/base1200.jpeg"),
    ("glencoe", "Plateau Cafe Sledge Park (717m)", "https://www.winterhighland.info/cams/glencoe/sledge.jpeg"),
    ("glencoe", "Dryslope & Creag Dhubh", "https://www.winterhighland.info/cams/glencoe/dryslope.jpeg"),
    ("glencoe", "Cliffhanger Chair & Canyon", "https://www.winterhighland.info/cams/glencoe/cliffy.jpeg"),
    ("glencoe", "Rannoch Chairlift & East Ridge", "https://www.winterhighland.info/cams/glencoe/newchair.jpeg"),
    ("glencoe", "Top of the Access (671m)", "https://www.winterhighland.info/cams/glencoe/access2200.jpeg"),
    ("glencoe", "The Wall & Wall T-bar", "https://www.winterhighland.info/cams/glencoe/wall.jpeg"),
    ("glencoe", "The Spring Run", "https://www.winterhighland.info/cams/glencoe/spring.jpeg"),
    ("glencoe", "The Main Basin", "https://www.winterhighland.info/cams/glencoe/mainbasin.jpeg"),
    ("glencoe", "Top of the Rannoch Triple (792m)", "https://www.winterhighland.info/cams/glencoe/rannoch.jpeg"),
    # The Lecht 2090 (4)
    ("lecht", "Upper Chairlift", "https://www.lecht.co.uk/feeds/webcams/ski-lifts"),
    ("lecht", "Lower Chairlift", "https://www.lecht.co.uk/feeds/webcams/car-park"),
    ("lecht", "Magic Carpets", "https://www.lecht.co.uk/feeds/webcams/webcam-3"),
    ("lecht", "A939 Cock Bridge / Strathdon Snow Gate", "https://www.snowgatecameras.co.uk/strathdon/image.jpg"),
]


def highland_daylight_window_utc(dt_utc: datetime) -> tuple[datetime, datetime]:
    """NOAA solar sunrise/sunset in UTC for Aviemore (57.19, -3.83)."""
    utc_date = dt_utc.astimezone(timezone.utc).date()
    day_of_year = utc_date.timetuple().tm_yday
    gamma = 2.0 * math.pi / 365.0 * (day_of_year - 1)

    eq_time = 229.18 * (
        0.000075
        + 0.001868 * math.cos(gamma)
        - 0.032077 * math.sin(gamma)
        - 0.014615 * math.cos(2 * gamma)
        - 0.040849 * math.sin(2 * gamma)
    )
    decl = (
        0.006918
        - 0.399912 * math.cos(gamma)
        + 0.070257 * math.sin(gamma)
        - 0.006758 * math.cos(2 * gamma)
        + 0.000907 * math.sin(2 * gamma)
        - 0.002697 * math.cos(3 * gamma)
        + 0.001480 * math.sin(3 * gamma)
    )

    lat_rad = math.radians(HIGHLAND_LAT)
    zenith_rad = math.radians(90.833)
    cos_ha = (
        math.cos(zenith_rad) / (math.cos(lat_rad) * math.cos(decl))
        - math.tan(lat_rad) * math.tan(decl)
    )
    cos_ha = max(-1.0, min(1.0, cos_ha))
    ha_deg = math.degrees(math.acos(cos_ha))

    sunrise_minutes = 720.0 - 4.0 * (HIGHLAND_LON + ha_deg) - eq_time
    sunset_minutes = 720.0 - 4.0 * (HIGHLAND_LON - ha_deg) - eq_time

    day_start = datetime(utc_date.year, utc_date.month, utc_date.day, tzinfo=timezone.utc)
    return (
        day_start + timedelta(minutes=sunrise_minutes),
        day_start + timedelta(minutes=sunset_minutes),
    )


def is_highland_daylight(
    dt_utc: datetime,
    margin_minutes: int = DEFAULT_MARGIN_MINUTES,
) -> bool:
    """Return True if dt_utc falls within Highland sunrise/sunset +/- margin."""
    dt = dt_utc.astimezone(timezone.utc)
    sunrise, sunset = highland_daylight_window_utc(dt)
    margin = timedelta(minutes=margin_minutes)
    return (sunrise - margin) <= dt <= (sunset + margin)


def validate_and_process_image(
    raw_bytes: bytes,
    min_bytes: int = MIN_BYTES,
    min_luminance: float = MIN_MEAN_LUMINANCE,
    max_width: int = MAX_WIDTH,
    quality: int = JPEG_QUALITY,
) -> tuple[bytes | None, str]:
    """
    Validate raw image bytes, reject dark/nighttime frames, and resize to max_width.
    Returns (processed_jpeg_bytes, reason).
    """
    if len(raw_bytes) < min_bytes:
        return None, f"too_small ({len(raw_bytes)}B < {min_bytes}B)"

    try:
        with Image.open(io.BytesIO(raw_bytes)) as im:
            im.load()
            if im.width < MIN_DIMENSION or im.height < MIN_DIMENSION:
                return None, f"bad_dimensions ({im.width}x{im.height})"

            rgb = im.convert("RGB")
            mean_luma = ImageStat.Stat(rgb.convert("L")).mean[0]
            if mean_luma < min_luminance:
                return None, f"too_dark (luma={mean_luma:.1f} < {min_luminance:.1f})"

            if rgb.width > max_width:
                new_h = max(1, round(rgb.height * (max_width / rgb.width)))
                rgb = rgb.resize((max_width, new_h), Image.Resampling.LANCZOS)

            buf = io.BytesIO()
            rgb.save(buf, format="JPEG", quality=quality, optimize=True)
            return buf.getvalue(), f"ok (luma={mean_luma:.1f}, {rgb.width}x{rgb.height})"
    except Exception as exc:
        return None, f"invalid_image ({exc})"


def fetch_url_bytes(url: str, timeout: int = 15) -> bytes:
    req = urllib.request.Request(
        url,
        headers={
            "User-Agent": USER_AGENT,
            "Accept": "image/jpeg,image/webp,image/*,*/*;q=0.8",
        },
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.read()


def prune_old_frames(
    output_dir: Path,
    now_utc: datetime,
    retention_hours: int = RETENTION_HOURS,
) -> int:
    """Delete frames older than retention_hours and prune empty directories."""
    frames_root = output_dir / "frames"
    if not frames_root.exists():
        return 0

    cutoff = now_utc.astimezone(timezone.utc) - timedelta(hours=retention_hours)
    removed = 0
    for jpg in list(frames_root.rglob("*.jpg")):
        try:
            frame_dt = datetime.strptime(jpg.stem, "%Y-%m-%dT%H").replace(
                tzinfo=timezone.utc
            )
        except ValueError:
            continue
        if frame_dt < cutoff:
            jpg.unlink(missing_ok=True)
            removed += 1

    # Remove empty cam/hill directories
    for d in sorted(frames_root.rglob("*"), reverse=True):
        if d.is_dir():
            try:
                d.rmdir()
            except OSError:
                pass
    return removed


def build_manifest(
    output_dir: Path,
    now_utc: datetime,
    retention_hours: int = RETENTION_HOURS,
) -> dict:
    """Scan frames/{hillId}/{camId}/{YYYY-MM-DDTHH}.jpg and build manifest.json."""
    frames_root = output_dir / "frames"
    cams: dict[str, list[dict[str, str]]] = {}

    if frames_root.exists():
        for hill_dir in sorted(p for p in frames_root.iterdir() if p.is_dir()):
            for cam_dir in sorted(p for p in hill_dir.iterdir() if p.is_dir()):
                entries: list[dict[str, str]] = []
                for jpg in sorted(cam_dir.glob("*.jpg")):
                    try:
                        frame_dt = datetime.strptime(jpg.stem, "%Y-%m-%dT%H").replace(
                            tzinfo=timezone.utc
                        )
                    except ValueError:
                        continue
                    rel_path = jpg.relative_to(output_dir).as_posix()
                    entries.append(
                        {
                            "ts": frame_dt.strftime("%Y-%m-%dT%H:00:00Z"),
                            "path": rel_path,
                        }
                    )
                if entries:
                    entries.sort(key=lambda e: e["ts"])
                    cams[f"{hill_dir.name}/{cam_dir.name}"] = entries

    manifest = {
        "generated_at": now_utc.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "retention_hours": retention_hours,
        "cams": cams,
    }
    manifest_path = output_dir / "manifest.json"
    manifest_path.write_text(
        json.dumps(manifest, indent=2, sort_keys=True) + "\n",
        encoding="utf-8",
    )
    return manifest


def run_archive(
    output_dir: Path,
    now_utc: datetime | None = None,
    force_capture: bool = False,
    fetcher=fetch_url_bytes,
) -> dict:
    now = (now_utc or datetime.now(timezone.utc)).astimezone(timezone.utc)
    output_dir.mkdir(parents=True, exist_ok=True)
    hour_stamp = now.strftime("%Y-%m-%dT%H")

    daylight = is_highland_daylight(now)
    captured = 0
    rejected = 0
    errors = 0
    skipped_dark = not daylight and not force_capture

    if skipped_dark:
        sunrise, sunset = highland_daylight_window_utc(now)
        print(
            f"Outside Highland daylight ({sunrise.strftime('%H:%M')}–"
            f"{sunset.strftime('%H:%M')} UTC +/-{DEFAULT_MARGIN_MINUTES}m); "
            "skipping capture."
        )
    else:
        for hill_id, title, url in WEBCAM_FEEDS:
            cam_id = slugify_cam_title(title)
            try:
                raw = fetcher(url)
            except (urllib.error.URLError, TimeoutError, OSError) as exc:
                errors += 1
                print(f"[ERR] {hill_id}/{cam_id}: {exc}")
                continue

            processed, reason = validate_and_process_image(raw)
            if processed is None:
                rejected += 1
                print(f"[SKIP] {hill_id}/{cam_id}: {reason}")
                continue

            dest = output_dir / "frames" / hill_id / cam_id / f"{hour_stamp}.jpg"
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(processed)
            captured += 1
            print(f"[OK] {hill_id}/{cam_id}: {reason} -> {dest.relative_to(output_dir).as_posix()}")

    pruned = prune_old_frames(output_dir, now)
    manifest = build_manifest(output_dir, now)
    return {
        "captured": captured,
        "rejected": rejected,
        "errors": errors,
        "pruned": pruned,
        "skipped_dark": skipped_dark,
        "cam_count": len(manifest["cams"]),
    }


def _env_truthy(name: str) -> bool:
    return os.environ.get(name, "").strip().lower() in {"1", "true", "yes", "on"}


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Archive ScotSnow Highland webcams")
    parser.add_argument(
        "--output-dir",
        type=Path,
        default=Path("webcam_archive_out"),
        help="Archive root directory containing manifest.json and frames/",
    )
    parser.add_argument(
        "--force",
        action="store_true",
        help="Capture even outside Highland daylight hours (or set FORCE_CAPTURE=true)",
    )
    parser.add_argument(
        "--summary-json",
        type=Path,
        default=None,
        help="Optional path to write JSON execution summary",
    )
    args = parser.parse_args(argv)

    force = args.force or _env_truthy("FORCE_CAPTURE")
    summary = run_archive(args.output_dir, force_capture=force)
    if args.summary_json is not None:
        args.summary_json.write_text(json.dumps(summary, indent=2), encoding="utf-8")
    print("Summary:", json.dumps(summary))
    return 0


if __name__ == "__main__":
    sys.exit(main())
