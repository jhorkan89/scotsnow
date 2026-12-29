#!/usr/bin/env python3
"""Fail-safe lift, piste, ops-note & snow-gate scraper for the 5 main Scottish resorts.
Writes data/lift_status.json for consumption by ScotSnow.
"""

from __future__ import annotations

import json
import re
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

import requests
from bs4 import BeautifulSoup

HEADERS = {
    "User-Agent": (
        "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
        "(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36 "
        "ScotSnowLiftBot/1.6.4 (+https://github.com/jhorkan89/scotsnow)"
    ),
    "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
}
TIMEOUT = 18

SNOWGATES_URL = "https://www.traffic.gov.scot/traffic-information/snowgates"

WIND_HOLD_KEYWORDS = (
    "high winds",
    "wind hold",
    "too windy",
    "strong winds",
    "closed due to wind",
    "closed due to high winds",
    "gondola is closed due to",
    "chairlift closed today due to high winds",
    "on hold",
)

LIFT_ALIASES: dict[str, dict[str, str]] = {
    "cairngorm": {
        "funicular": "Cairngorm Mountain Railway",
        "cairngorm mountain railway": "Cairngorm Mountain Railway",
        "day lodge poma": "Daylodge Poma",
        "daylodge poma": "Daylodge Poma",
        "ptarmigan t-bar": "Ptarmigan Tow",
        "ptarmigan tow": "Ptarmigan Tow",
        "coire na ciste t-bar": "Ciste T-Bar",
        "ciste t-bar": "Ciste T-Bar",
        "coire cas t-bar": "Coire Cas T-Bar",
        "fiacaill ridge poma": "Fiacaill Ridge Poma",
        "m1 poma": "M1 Poma",
        "west wall poma": "West Wall Poma",
        "car park t-bar": "Car Park T-Bar",
        "polar express trainer lift": "Polar Express Trainer Lift",
        "sunkid tow": "Sunkid Tow",
        "snowbadger magic carpet 1": "Snowbadger Magic Carpet 1",
        "snowbadger magic carpet 2": "Snowbadger Magic Carpet 2",
    },
    "glenshee": {
        "cairnwell chairlift": "Cairnwell Chairlift",
        "sunnyside chairlift": "Sunnyside Chairlift",
        "baddoch chairlift": "Baddoch Chairlift",
        "cairnwell t-bar": "Cairnwell T-Bar",
        "bucharts t-bar": "Butchart’s T-Bar",
        "butcharts t-bar": "Butchart’s T-Bar",
        "carn aosda t-bar": "Carn Aosda T-Bar",
        "claybokie poma": "Claybokie Poma",
        "dink dink poma": "Dink Dink Poma",
        "plastic slope poma": "Plastic Slope Poma",
        "bucharts access poma": "Butchart’s Access Poma",
        "butcharts access poma": "Butchart’s Access Poma",
        "sunnyside poma 1": "Sunnyside Poma 1",
        "sunnyside poma 2": "Sunnyside Poma 2",
        "cluny poma 1": "Cluny Poma 1",
        "cluny poma 2": "Cluny Poma 2",
        "tom dearg poma": "Tom Dearg Poma",
        "beag poma": "Beag Poma",
        "caenlochan poma": "Caenlochan Poma",
        "meall o dhar poma": "Meall Odhar Poma",
        "meall odhar poma": "Meall Odhar Poma",
        "coire fionn poma 1": "Coire Fionn Poma 1",
        "coire fionn poma 2": "Coire Fionn Poma 2",
        "glas maol poma": "Glas Maol Poma",
        "rope tow": "Nursery Rope Tow",
        "nursery rope tow": "Nursery Rope Tow",
    },
    "glencoe": {
        "access chairlift": "Access Chairlift",
        "rannoch chairlift": "Rannoch Triple Chair",
        "rannoch triple chair": "Rannoch Triple Chair",
        "cliffhanger chairlift": "Cliffhanger Chairlift",
        "plateau poma": "Plateau Poma",
        "coire pollach tow": "Coire Pollach Tow",
        "the wall t-bar": "Wall T-Bar",
        "wall t-bar": "Wall T-Bar",
        "main basin t-bar tow": "Main Basin T-Bar",
        "main basin t-bar": "Main Basin T-Bar",
        "spring run tow": "Spring Run Tow",
        "rannoch button tow": "Rannoch Button Tow",
        "dry slope magic carpet": "Dry Slope Magic Carpet",
        "sledging magic carpet": "Sledging Magic Carpet",
    },
    "nevis_range": {
        "gondola": "Mountain Gondola",
        "mountain gondola": "Mountain Gondola",
        "quad chairlift": "Quad Chairlift",
        "great glen chairlift": "Great Glen Chairlift",
        "braveheart chairlift": "Braveheart Chairlift",
        "goose t-bar": "Goose T-Bar",
        "rob roy t-bar": "Rob Roy T-Bar",
        "warren's t-bar": "Warren’s T-Bar",
        "summit button tow": "Summit Button Tow",
        "alpha button tow": "Alpha Button Tow",
        "linnhe button tow": "Linnhe Button Tow",
        "lochy button tow": "Lochy Button Tow",
        "beginner magic carpet": "Beginner Magic Carpet",
    },
    "lecht": {
        "snowy owl chairlift": "Snowy Owl Triple Chairlift",
        "snowy owl triple chairlift": "Snowy Owl Triple Chairlift",
        "osprey": "Osprey Poma",
        "osprey poma": "Osprey Poma",
        "robin sunkid": "Robin Magic Carpet",
        "robin magic carpet": "Robin Magic Carpet",
        "wren sunkid": "Wren Magic Carpet",
        "wren magic carpet": "Wren Magic Carpet",
        "penguin sunkid": "Penguin Magic Carpet",
        "penguin magic carpet": "Penguin Magic Carpet",
        "eagle 1": "Eagle T-Bar",
        "eagle t-bar": "Eagle T-Bar",
        "eagle 2": "Eaglet / Eagle 2 Poma",
        "eaglet / eagle 2 poma": "Eaglet / Eagle 2 Poma",
        "falcon": "Falcon T-Bar",
        "falcon t-bar": "Falcon T-Bar",
        "harrier": "Harrier Poma",
        "harrier poma": "Harrier Poma",
        "buzzard": "Buzzard Poma",
        "buzzard poma": "Buzzard Poma",
        "grouse": "Grouse Poma",
        "grouse poma": "Grouse Poma",
        "kestrel": "Kestrel Poma",
        "kestrel poma": "Kestrel Poma",
        "ptarmigan": "Ptarmigan Poma",
        "ptarmigan poma": "Ptarmigan Poma",
    },
}

RESORT_SNOW_GATES: dict[str, list[str]] = {
    "glencoe": ["A82 Glencoe", "A82 Tyndrum", "A82 Bridge of Orchy"],
    "nevis_range": ["A82 Glencoe", "A82 Tyndrum", "A82 Bridge of Orchy"],
    "glenshee": ["A93 Spittal of Glenshee", "A93 Braemar at caravan park"],
    "lecht": [
        "A939 Cock Bridge",
        "A939 Bridge of Leachd - miles South of Tomintoul",
    ],
    "cairngorm": ["A9 Dalwhinnie", "A9 Newtonmore", "A9 Blair Atholl"],
}


def canonical_lift_name(hill_id: str, raw_name: str) -> str:
    cleaned = re.sub(r"\s+", " ", raw_name).strip()
    key = cleaned.lower().replace("’", "'")
    return LIFT_ALIASES.get(hill_id, {}).get(key, cleaned)


def normalize_lift_status(raw_status: str) -> str:
    lower = raw_status.strip().lower()
    if any(k in lower for k in ("hold", "standby", "wind")):
        return "Wind Hold"
    if "open" in lower or "operating" in lower:
        return "Open"
    return "Closed"


def _has_wind_hold_signal(text: str) -> bool:
    lower = text.lower()
    return any(kw in lower for kw in WIND_HOLD_KEYWORDS)


def _trim_note(text: str, limit: int = 200) -> str:
    clean = re.sub(r"\s+", " ", text).strip()
    if len(clean) <= limit:
        return clean
    return clean[: limit - 1].rstrip() + "…"


def _derive_overall_status(
    lifts_open: int,
    lifts_total: int,
    ops_note: str,
    lift_statuses: dict[str, str],
) -> str:
    if any(v == "Wind Hold" for v in lift_statuses.values()) and lifts_open == 0:
        return "Wind Hold"
    if lifts_open == 0:
        if _has_wind_hold_signal(ops_note):
            return "Wind Hold"
        return "Closed"
    if lifts_open < lifts_total:
        return "Partial"
    return "Open"


def parse_cairngorm(html: str) -> dict[str, Any]:
    soup = BeautifulSoup(html, "html.parser")
    lift_statuses: dict[str, str] = {}
    lifts_open = 0
    runs_open = 0

    lift_heading = soup.find(id="lift-status")
    lift_table = lift_heading.find_next("table") if lift_heading else None
    if lift_table:
        for tr in lift_table.find_all("tr"):
            cells = tr.find_all("td")
            if len(cells) < 2:
                continue
            raw_name = cells[0].get_text(" ", strip=True)
            raw_stat = cells[1].get_text(" ", strip=True)
            if not raw_name:
                continue
            cname = canonical_lift_name("cairngorm", raw_name)
            st = normalize_lift_status(raw_stat)
            lift_statuses[cname] = st
            if st == "Open":
                lifts_open += 1

    run_heading = soup.find(id="run-status")
    run_table = run_heading.find_next("table") if run_heading else None
    if run_table:
        for tr in run_table.find_all("tr"):
            cells = tr.find_all("td")
            if len(cells) >= 2 and "open" in cells[1].get_text(" ", strip=True).lower():
                runs_open += 1

    ops_note = ""
    red_span = soup.find("span", class_="red")
    if red_span:
        h4 = red_span.find_parent(["h4", "h3"])
        if h4:
            p = h4.find_next_sibling("p")
            if p:
                ops_note = _trim_note(p.get_text(" ", strip=True))

    lifts_total = max(len(lift_statuses), 13) if lift_statuses else 13
    status = _derive_overall_status(lifts_open, lifts_total, ops_note, lift_statuses)
    return {
        "parsedRowCount": len(lift_statuses),
        "liftsOpen": lifts_open,
        "liftsTotal": lifts_total,
        "runsOpen": runs_open,
        "status": status,
        "opsNote": ops_note,
        "baseFacilityOpen": False,
        "baseFacilityNote": "",
        "liftStatuses": lift_statuses,
    }


def parse_glenshee(html: str) -> dict[str, Any]:
    soup = BeautifulSoup(html, "html.parser")
    lift_statuses: dict[str, str] = {}
    lifts_open = 0

    for h4 in soup.find_all("h4"):
        if h4.get_text(strip=True).lower() == "lifts":
            container = h4.parent
            if not container:
                continue
            for row in container.find_all("div", class_="runtable"):
                lbl = row.find("label")
                tag = row.find("span", class_="tag")
                if not lbl or not tag:
                    continue
                cname = canonical_lift_name("glenshee", lbl.get_text(" ", strip=True))
                st = normalize_lift_status(tag.get_text(" ", strip=True))
                lift_statuses[cname] = st
                if st == "Open":
                    lifts_open += 1
            if lift_statuses:
                break

    runs_open = 0
    for h4 in soup.find_all("h4"):
        if "runs" in h4.get_text(strip=True).lower():
            container = h4.parent
            if container:
                runs_open += len(container.find_all("span", class_=re.compile(r"\bopen\b")))

    ops_note = ""
    for h4 in soup.find_all("h4"):
        if "condition of runs" in h4.get_text(strip=True).lower():
            p = h4.find_next("p")
            if p:
                ops_note = _trim_note(p.get_text(" ", strip=True))
                break
    if not ops_note:
        p_alert = soup.find("p", string=re.compile(r"wind|sledging|snow|open", re.I))
        if p_alert:
            ops_note = _trim_note(p_alert.get_text(" ", strip=True))

    lifts_total = max(len(lift_statuses), 22) if lift_statuses else 22
    status = _derive_overall_status(lifts_open, lifts_total, ops_note, lift_statuses)
    return {
        "parsedRowCount": len(lift_statuses),
        "liftsOpen": lifts_open,
        "liftsTotal": lifts_total,
        "runsOpen": runs_open,
        "status": status,
        "opsNote": ops_note,
        "baseFacilityOpen": False,
        "baseFacilityNote": "",
        "liftStatuses": lift_statuses,
    }


def parse_glencoe(html: str) -> dict[str, Any]:
    soup = BeautifulSoup(html, "html.parser")
    lift_statuses: dict[str, str] = {}
    lifts_open = 0
    base_facility_open = False
    base_facility_note = ""

    for row in soup.select(".glencoe-lifts-list .glencoe-lift-row"):
        name_el = row.select_one(".glencoe-lift-name")
        stat_el = row.select_one(".glencoe-lift-status")
        if not name_el or not stat_el:
            continue
        raw_name = name_el.get_text(" ", strip=True)
        st = normalize_lift_status(stat_el.get_text(" ", strip=True))
        lower_name = raw_name.lower()
        if "dry slope" in lower_name or "sledging" in lower_name:
            if st == "Open":
                base_facility_open = True
                base_facility_note = f"{raw_name} operating"
            continue
        cname = canonical_lift_name("glencoe", raw_name)
        lift_statuses[cname] = st
        if st == "Open":
            lifts_open += 1

    runs_open = 0
    for row in soup.select(".glencoe-runs-grid .glencoe-run-row"):
        stat_el = row.select_one(".glencoe-run-status")
        if stat_el and "open" in stat_el.get_text(" ", strip=True).lower():
            runs_open += 1

    ops_note = ""
    news_h = soup.find(["h2", "h3", "h4"], string=re.compile(r"^\s*News\s*$", re.I))
    if news_h:
        parent_block = news_h.find_parent("div")
        if parent_block:
            nxt = parent_block.find_next_sibling("div")
            if nxt:
                ops_note = _trim_note(nxt.get_text(" ", strip=True))
    if not ops_note:
        m_news = re.search(
            r"News\s+([^<]{15,220}?(?:winds|open|closed|sledging|lifts?)[^<]{0,120})",
            soup.get_text(" ", strip=True),
            re.I,
        )
        if m_news:
            ops_note = _trim_note(m_news.group(1))

    lifts_total = max(len(lift_statuses), 8) if lift_statuses else 8
    status = _derive_overall_status(lifts_open, lifts_total, ops_note, lift_statuses)
    return {
        "parsedRowCount": len(lift_statuses),
        "liftsOpen": lifts_open,
        "liftsTotal": lifts_total,
        "runsOpen": runs_open,
        "status": status,
        "opsNote": ops_note,
        "baseFacilityOpen": base_facility_open,
        "baseFacilityNote": base_facility_note,
        "liftStatuses": lift_statuses,
    }


def parse_nevis_range(html: str) -> dict[str, Any]:
    soup = BeautifulSoup(html, "html.parser")
    lift_statuses: dict[str, str] = {}
    lifts_open = 0

    lift_box = soup.find(id="lift-status")
    if lift_box:
        for dl in lift_box.find_all("dl"):
            dts = dl.find_all("dt")
            dds = dl.find_all("dd")
            for dt, dd in zip(dts, dds):
                classes = dt.get("class") or []
                if "bike" in classes:
                    continue
                raw_name = dt.get_text(" ", strip=True)
                raw_stat = dd.get_text(" ", strip=True)
                cname = canonical_lift_name("nevis_range", raw_name)
                st = normalize_lift_status(raw_stat)
                lift_statuses[cname] = st
                if st == "Open":
                    lifts_open += 1

    ops_note = ""
    text_all = soup.get_text(" ", strip=True)
    m_gondola = re.search(
        r"NEVIS RANGE GONDOLA STATUS\s+(.*?)(?:\*\*\*|Bike Uplift|NEVIS RANGE OPENING)",
        text_all,
        re.I,
    )
    if m_gondola:
        ops_note = _trim_note(m_gondola.group(1))

    lifts_total = 12
    status = _derive_overall_status(lifts_open, lifts_total, ops_note, lift_statuses)
    return {
        "parsedRowCount": len(lift_statuses),
        "liftsOpen": lifts_open,
        "liftsTotal": lifts_total,
        "runsOpen": 0,
        "status": status,
        "opsNote": ops_note,
        "baseFacilityOpen": False,
        "baseFacilityNote": "",
        "liftStatuses": lift_statuses,
    }


_JS_ESCAPE_RE = re.compile(r"\\u([0-9a-fA-F]{4})|\\(.)")


def _decode_js_single_quoted(raw_js: str) -> str:
    """Safely decode a single-quoted JS string literal without corrupting UTF-8."""
    def _repl(match: re.Match[str]) -> str:
        hex_code = match.group(1)
        if hex_code is not None:
            return chr(int(hex_code, 16))
        esc = match.group(2)
        return {
            "n": "\n",
            "r": "\r",
            "t": "\t",
            "b": "\b",
            "f": "\f",
            "\\": "\\",
            "'": "'",
            '"': '"',
            "/": "/",
        }.get(esc, esc)

    return _JS_ESCAPE_RE.sub(_repl, raw_js)


def _combine_lecht_ops_note(
    notice: str,
    today_note: str,
    road_note: str = "",
    snow: str = "",
) -> str:
    parts: list[str] = []
    seen: set[str] = set()
    for raw in (notice, today_note, road_note):
        clean = re.sub(r"\s+", " ", raw or "").strip()
        if not clean:
            continue
        key = clean.lower()
        if key not in seen:
            seen.add(key)
            parts.append(clean)
    if not parts and snow:
        clean_snow = re.sub(r"\s+", " ", snow).strip()
        if clean_snow:
            parts.append(clean_snow)
    return _trim_note(" — ".join(parts), limit=240) if parts else ""


def _classify_road_status_list(items: list[tuple[str, str]]) -> tuple[str, list[str]]:
    formatted: list[str] = []
    saw_closed = False
    saw_caution = False
    saw_open = False
    for name, status in items:
        clean_name = re.sub(r"\s+", " ", name).strip()
        clean_stat = re.sub(r"\s+", " ", status).strip()
        if not clean_name or not clean_stat:
            continue
        formatted.append(f"{clean_name}: {clean_stat}")
        st_l = clean_stat.lower()
        if "closed" in st_l:
            saw_closed = True
        elif any(k in st_l for k in ("caution", "restrict", "care", "hold", "snow")):
            saw_caution = True
        elif "open" in st_l:
            saw_open = True
    if saw_closed:
        return "closed", formatted
    if saw_caution:
        return "caution", formatted
    if saw_open:
        return "open", formatted
    return "unknown", formatted


def _parse_lecht_roads(roads: Any) -> tuple[str, list[str]]:
    if not isinstance(roads, list):
        return "unknown", []
    pairs: list[tuple[str, str]] = []
    for r in roads:
        if not isinstance(r, dict):
            continue
        pairs.append((str(r.get("name", "")), str(r.get("status", ""))))
    return _classify_road_status_list(pairs)


def parse_lecht(html: str) -> dict[str, Any]:
    m = re.search(r"window\.LECHT_CMS\s*=\s*JSON\.parse\('(.*?)'\);", html, re.S)
    lift_statuses: dict[str, str] = {}
    lifts_open = 0
    runs_open = 0
    lift_count = 0
    ops_note = ""
    resort_road_status = "unknown"
    resort_road_gates: list[str] = []

    if m:
        json_str = _decode_js_single_quoted(m.group(1))
        data = json.loads(json_str)
        mountain = data.get("mountain", {}) if isinstance(data, dict) else {}
        assets = mountain.get("assets", []) if isinstance(mountain, dict) else []

        for asset in assets:
            if not isinstance(asset, dict):
                continue
            atype = asset.get("type")
            raw_name = str(asset.get("name", "")).strip()
            raw_stat = str(asset.get("status", "")).strip()
            if atype == "lift" and raw_name:
                lift_count += 1
                cname = canonical_lift_name("lecht", raw_name)
                st = normalize_lift_status(raw_stat)
                lift_statuses[cname] = st
                if st == "Open":
                    lifts_open += 1
            elif atype == "run" and raw_stat.lower() == "open":
                runs_open += 1

        today_obj = mountain.get("today")
        today_note = (
            str(today_obj.get("note", "")).strip()
            if isinstance(today_obj, dict)
            else ""
        )
        ops_note = _combine_lecht_ops_note(
            notice=str(mountain.get("notice") or ""),
            today_note=today_note,
            road_note=str(mountain.get("roadNote") or ""),
            snow=str(mountain.get("snow") or ""),
        )
        resort_road_status, resort_road_gates = _parse_lecht_roads(
            mountain.get("roads")
        )
    else:
        # HTML fallback for /mountain-report when window.LECHT_CMS is absent
        soup = BeautifulSoup(html, "html.parser")
        for li in soup.select(".lift-status-list .lift-guide-item"):
            name_el = li.find("span")
            stat_el = li.find("strong")
            if not name_el or not stat_el:
                continue
            raw_name = name_el.get_text(" ", strip=True)
            raw_stat = stat_el.get_text(" ", strip=True)
            if not raw_name:
                continue
            lift_count += 1
            cname = canonical_lift_name("lecht", raw_name)
            st = normalize_lift_status(raw_stat)
            lift_statuses[cname] = st
            if st == "Open":
                lifts_open += 1

        notice_el = soup.select_one("aside.lecht-module-notice strong")
        notice_txt = notice_el.get_text(" ", strip=True) if notice_el else ""
        daily_el = soup.select_one("section.daily-copy p")
        daily_txt = daily_el.get_text(" ", strip=True) if daily_el else ""
        ops_note = _combine_lecht_ops_note(notice=notice_txt, today_note=daily_txt)

        road_pairs: list[tuple[str, str]] = []
        for row in soup.select(".road-status .road-row"):
            r_name = row.find("span")
            r_stat = row.find("strong")
            if r_name and r_stat:
                road_pairs.append(
                    (r_name.get_text(" ", strip=True), r_stat.get_text(" ", strip=True))
                )
        resort_road_status, resort_road_gates = _classify_road_status_list(road_pairs)

    if lift_count == 0:
        return {
            "parsedRowCount": 0,
            "liftsOpen": 0,
            "liftsTotal": 12,
            "runsOpen": 0,
            "status": "Closed",
            "opsNote": ops_note,
            "baseFacilityOpen": False,
            "baseFacilityNote": "",
            "liftStatuses": {},
            "resortRoadGateStatus": resort_road_status,
            "resortRoadGates": resort_road_gates,
        }

    base_facility_open = (
        lifts_open > 0
        and any(
            k in ops_note.lower()
            for k in ("snow", "factory", "beginner", "wren", "sledging")
        )
        and lifts_open <= 2
    )
    base_facility_note = (
        "Snow-factory beginner slope operating" if base_facility_open else ""
    )

    lifts_total = lift_count if lift_count >= 8 else 12
    status = _derive_overall_status(lifts_open, lifts_total, ops_note, lift_statuses)
    return {
        "parsedRowCount": lift_count,
        "liftsOpen": lifts_open,
        "liftsTotal": lifts_total,
        "runsOpen": runs_open,
        "status": status,
        "opsNote": ops_note,
        "baseFacilityOpen": base_facility_open,
        "baseFacilityNote": base_facility_note,
        "liftStatuses": lift_statuses,
        "resortRoadGateStatus": resort_road_status,
        "resortRoadGates": resort_road_gates,
    }


PARSERS = {
    "cairngorm": ("https://www.cairngormmountain.co.uk/weather-webcams/mountain-report/", parse_cairngorm),
    "glenshee": ("https://www.ski-glenshee.co.uk/Glenshee-Lift-Status", parse_glenshee),
    "glencoe": ("https://www.glencoemountain.co.uk/snow-report/", parse_glencoe),
    "nevis_range": ("https://www.nevisrange.co.uk/mountain-report/", parse_nevis_range),
    "lecht": ("https://www.lecht.co.uk/mountain-report", parse_lecht),
}


def scrape_snow_gates() -> dict[str, str]:
    resp = requests.get(SNOWGATES_URL, headers=HEADERS, timeout=TIMEOUT)
    print(f"[snowgates] HTTP {resp.status_code} | url={SNOWGATES_URL}")
    resp.raise_for_status()
    soup = BeautifulSoup(resp.text, "html.parser")
    gates: dict[str, str] = {}
    for h2 in soup.select(".snowgates h2.qsf, h2.qsf"):
        gate_name = re.sub(r"\s+", " ", h2.get_text(" ", strip=True)).strip()
        card = h2.parent
        status_text = ""
        if card:
            for p in card.find_all("p"):
                txt = re.sub(r"\s+", " ", p.get_text(" ", strip=True)).strip()
                if txt.lower().startswith("status:"):
                    status_text = txt.split(":", 1)[1].strip()
                    break
        if gate_name and status_text:
            gates[gate_name] = status_text
    print(f"[snowgates] parsed_gates={len(gates)}")
    return gates


def resolve_hill_road_gate_status(
    hill_id: str, gates: dict[str, str]
) -> tuple[str, list[str]]:
    targets = RESORT_SNOW_GATES.get(hill_id, [])
    matched: list[str] = []
    saw_closed = False
    saw_caution = False
    saw_open = False

    for target in targets:
        for gate_name, status_raw in gates.items():
            if gate_name.lower() == target.lower() or target.lower() in gate_name.lower():
                matched.append(f"{gate_name}: {status_raw}")
                st_l = status_raw.lower()
                if "closed" in st_l:
                    saw_closed = True
                elif "caution" in st_l or "restrict" in st_l or "care" in st_l:
                    saw_caution = True
                elif "open" in st_l:
                    saw_open = True
                break

    if saw_closed:
        return "closed", matched
    if saw_caution:
        return "caution", matched
    if saw_open:
        return "open", matched
    return "unknown", matched


_ROAD_SEVERITY = {"unknown": 0, "open": 1, "caution": 2, "closed": 3}


def merge_road_gate_status(
    traffic_status: str,
    traffic_gates: list[str],
    resort_status: str = "unknown",
    resort_gates: list[str] | None = None,
) -> tuple[str, list[str]]:
    """Escalate road gate severity if the resort reports a stricter restriction."""
    r_gates = list(resort_gates or [])
    t_sev = _ROAD_SEVERITY.get(traffic_status, 0)
    r_sev = _ROAD_SEVERITY.get(resort_status, 0)
    merged_status = resort_status if r_sev > t_sev else traffic_status

    if not traffic_gates:
        return merged_status, r_gates

    merged_gates = list(traffic_gates)
    existing_lower = {g.lower() for g in merged_gates}
    for rg in r_gates:
        if not rg.lower().endswith(": open") and rg.lower() not in existing_lower:
            merged_gates.append(rg)
    return merged_status, merged_gates


def main() -> int:
    out_path = Path(__file__).resolve().parent.parent / "data" / "lift_status.json"
    out_path.parent.mkdir(parents=True, exist_ok=True)

    previous_root: dict[str, Any] = {}
    previous_resorts: dict[str, Any] = {}
    previous_gates: dict[str, str] = {}
    if out_path.exists():
        try:
            previous_root = json.loads(out_path.read_text(encoding="utf-8"))
            previous_resorts = previous_root.get("resorts", {}) or {}
            previous_gates = previous_root.get("snowGates", {}) or {}
        except Exception:
            previous_resorts = {}
            previous_gates = {}

    now_iso = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

    snow_gates = dict(previous_gates)
    try:
        scraped_gates = scrape_snow_gates()
        if scraped_gates:
            snow_gates = scraped_gates
        else:
            print("::warning::[snowgates] 0 gates parsed; preserving previous snowGates")
    except Exception as exc:
        print(f"::warning::[snowgates] Fetch/parse failed ({type(exc).__name__}); preserving previous snowGates")

    resorts: dict[str, Any] = {}
    failed_count = 0

    for hill_id, (url, parser) in PARSERS.items():
        road_gate_status, road_gates = resolve_hill_road_gate_status(hill_id, snow_gates)
        try:
            resp = requests.get(url, headers=HEADERS, timeout=TIMEOUT)
            http_code = resp.status_code
            resp.raise_for_status()
            parsed = parser(resp.text)
            road_gate_status, road_gates = merge_road_gate_status(
                road_gate_status,
                road_gates,
                str(parsed.get("resortRoadGateStatus", "unknown")),
                parsed.get("resortRoadGates") or [],
            )
            row_count = int(parsed.get("parsedRowCount", 0))
            print(
                f"[{hill_id}] HTTP {http_code} | parsed_rows={row_count} | "
                f"lifts={parsed['liftsOpen']}/{parsed['liftsTotal']} | "
                f"runs={parsed['runsOpen']} | status={parsed['status']} | "
                f"roadGate={road_gate_status}"
            )
            if row_count <= 0:
                failed_count += 1
                print(
                    f"::warning::[{hill_id}] Selector miss (0 rows parsed); "
                    "preserving last-known-good entry instead of overwriting with 0 open"
                )
                prev = previous_resorts.get(hill_id)
                if isinstance(prev, dict):
                    preserved = dict(prev)
                    preserved["staleWarning"] = True
                    preserved["roadGateStatus"] = road_gate_status
                    preserved["roadGates"] = road_gates
                    resorts[hill_id] = preserved
                    continue
            resorts[hill_id] = {
                "liftsOpen": parsed["liftsOpen"],
                "liftsTotal": parsed["liftsTotal"],
                "runsOpen": parsed["runsOpen"],
                "status": parsed["status"],
                "opsNote": parsed["opsNote"],
                "note": parsed["opsNote"],
                "fetchedAt": now_iso,
                "baseFacilityOpen": parsed["baseFacilityOpen"],
                "baseFacilityNote": parsed["baseFacilityNote"],
                "liftStatuses": parsed["liftStatuses"],
                "parsedRowCount": row_count,
                "staleWarning": False,
                "roadGateStatus": road_gate_status,
                "roadGates": road_gates,
            }
        except Exception as exc:
            failed_count += 1
            print(
                f"::warning::[{hill_id}] Scrape error ({type(exc).__name__}: {exc}); "
                "preserving last-known-good entry"
            )
            prev = previous_resorts.get(hill_id)
            if isinstance(prev, dict):
                preserved = dict(prev)
                preserved["staleWarning"] = True
                preserved["roadGateStatus"] = road_gate_status
                preserved["roadGates"] = road_gates
                resorts[hill_id] = preserved
            else:
                resorts[hill_id] = {
                    "liftsOpen": 0,
                    "liftsTotal": 13 if hill_id == "cairngorm" else 12,
                    "runsOpen": 0,
                    "status": "Closed",
                    "opsNote": "",
                    "note": f"Parser fallback: {type(exc).__name__}",
                    "fetchedAt": now_iso,
                    "baseFacilityOpen": False,
                    "baseFacilityNote": "",
                    "liftStatuses": {},
                    "parsedRowCount": 0,
                    "staleWarning": True,
                    "roadGateStatus": road_gate_status,
                    "roadGates": road_gates,
                }

    payload = {
        "updatedAt": now_iso,
        "snowGates": snow_gates,
        "resorts": resorts,
    }
    out_path.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")

    if failed_count == len(PARSERS):
        print("::error::All 5 resort scrapers failed; exiting non-zero.")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
