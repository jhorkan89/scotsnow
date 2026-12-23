#!/usr/bin/env python3
"""Fail-safe lift & piste status scraper for the 5 main Scottish resorts.
Writes data/lift_status.json for consumption by ScotSnow.
"""

from __future__ import annotations

import json
import re
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

import requests
from bs4 import BeautifulSoup

HEADERS = {
    "User-Agent": "ScotSnowLiftBot/1.5 (+https://github.com/jhorkan89/scotsnow)"
}
TIMEOUT = 15

RESORT_CONFIGS: dict[str, dict[str, Any]] = {
    "cairngorm": {
        "url": "https://www.cairngormmountain.co.uk/mountain-report/",
        "lifts_total": 11,
    },
    "glenshee": {
        "url": "https://www.ski-glenshee.co.uk/",
        "lifts_total": 22,
    },
    "glencoe": {
        "url": "https://www.glencoemountain.co.uk/snow-report/",
        "lifts_total": 8,
    },
    "nevis_range": {
        "url": "https://www.nevisrange.co.uk/mountain-report/",
        "lifts_total": 12,
    },
    "lecht": {
        "url": "https://www.lecht.co.uk/",
        "lifts_total": 14,
    },
}


def extract_counts(text: str, default_total: int) -> dict[str, Any]:
    lower = text.lower()
    lifts_open = 0
    lifts_total = default_total
    runs_open = 0

    m_lifts = re.search(r"(\d+)\s*(?:of|/)\s*(\d+)\s*lifts?\s*(?:open|operating)?", lower)
    if m_lifts:
        lifts_open = int(m_lifts.group(1))
        lifts_total = max(int(m_lifts.group(2)), lifts_open, 1)
    else:
        m_open = re.search(r"lifts?\s*open[:\s]*(\d+)", lower)
        if m_open:
            lifts_open = int(m_open.group(1))

    m_runs = re.search(r"(\d+)\s*(?:of|/)\s*(\d+)\s*runs?\s*(?:open)?", lower)
    if m_runs:
        runs_open = int(m_runs.group(1))
    else:
        m_r_open = re.search(r"runs?\s*open[:\s]*(\d+)", lower)
        if m_r_open:
            runs_open = int(m_r_open.group(1))

    if "closed for the season" in lower or "summer" in lower:
        status = "Closed"
        lifts_open = 0
    elif lifts_open == 0:
        status = "Closed"
    elif lifts_open < lifts_total:
        status = "Partial"
    else:
        status = "Open"

    return {
        "liftsOpen": lifts_open,
        "liftsTotal": lifts_total,
        "runsOpen": runs_open,
        "status": status,
        "note": "",
    }


def scrape_resort(hill_id: str, cfg: dict[str, Any]) -> dict[str, Any]:
    resp = requests.get(cfg["url"], headers=HEADERS, timeout=TIMEOUT)
    resp.raise_for_status()
    soup = BeautifulSoup(resp.text, "html.parser")
    text = soup.get_text(" ", strip=True)
    return extract_counts(text, cfg["lifts_total"])


def main() -> None:
    out_path = Path(__file__).resolve().parent.parent / "data" / "lift_status.json"
    out_path.parent.mkdir(parents=True, exist_ok=True)

    previous: dict[str, Any] = {}
    if out_path.exists():
        try:
            previous = json.loads(out_path.read_text(encoding="utf-8")).get("resorts", {})
        except Exception:
            previous = {}

    resorts: dict[str, Any] = {}
    for hill_id, cfg in RESORT_CONFIGS.items():
        try:
            resorts[hill_id] = scrape_resort(hill_id, cfg)
        except Exception as exc:
            # Fail-safe per resort: preserve prior entry or emit clean Closed fallback.
            fallback = previous.get(hill_id)
            if isinstance(fallback, dict):
                resorts[hill_id] = fallback
            else:
                resorts[hill_id] = {
                    "liftsOpen": 0,
                    "liftsTotal": cfg["lifts_total"],
                    "runsOpen": 0,
                    "status": "Closed",
                    "note": f"Parser fallback: {type(exc).__name__}",
                }

    payload = {
        "updatedAt": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "resorts": resorts,
    }
    out_path.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
