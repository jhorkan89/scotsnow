# ScotSnow (v2.0.0)

A fast, offline-first Flutter snowsports companion for Scottish ski resorts, volunteer club hills, and UK dry slopes.

Built around the **v2.0 "Alpine Utility"** design system and a **3-tab navigation bar** (**Resorts** | **Snow Forecast** | **Trip Planner**), ScotSnow combines batched multi-model mountain weather, an interactive 3D snow and terrain viewer, Scottish-specific snow and visibility intelligence, a postcode-driven trip planner, and zero-bloat live lift and ops feeds.

---

## Key Features

### Highland Strike Board & Alpine Utility UI
- **Highland Strike Brief:** Top-of-feed summary across the Big 5 highlighting the best upcoming snow window, dominant wind flow and freezing level, and combined live open-lift / wind-hold tallies.
- **3-Zone Elevation Thermometer:** Elevated resort cards preserve subtle piste-map watermarks while surfacing live `Top • Freeze • Base` temperatures, consensus snowfall, wind/light conditions, live status pills, and drive time/distance in crisp tabular figures.
- **Resorts, Club Hills & Dry Slopes:** Dedicated filters covering Scotland's Big 5 resorts, volunteer club hills, and UK dry slopes with favourites and custom ordering.

### Multi-Model Snow Forecasting
- **3-Model Race Bars & Consensus:** Batched Open-Meteo forecasts comparing **UK Met Office (`ukmo_seamless`)**, **ECMWF (`ecmwf_ifs025`)**, and **NOAA GFS (`gfs_seamless`)** across `Next 24h`, `Next 72h`, and `Next 7 Days` with horizontal race bars and a vertical consensus marker.
- **Wrapped Status & Risk Chips:** Full, un-truncated warning badges (`Models Split`, `Min Freeze`, `High Wind Risk`, `Wind-Scour Risk`) plus expandable 7-day daily breakdowns.
- **Mountain Elevation Profile & Trend Charts:** Base-to-summit elevation profile with freezing level and snow-line offsets, paired with interactive `24h` / `7 Days` charts (`Temp °C`, `Freeze m`, `Gusts mph`) and a **Recent Snowpack / Thaw Cycle** tracker.

### Interactive 3D Snow Map & Terrain Point Inspector
- **3D Mountain Terrain Viewer:** Built on MapLibre GL JS and AWS Terrarium DEM tiles with toggleable **OpenSnowMap Pistes**, available both inline inside `Lifts & Map` (alongside the offline-cached **2D Piste** map) and fullscreen from `Snow Forecast → Map`.
- **Windy-Style Modes & Rolling Scopes:** Switch between **`New Snow`** (rolling `24h | 72h | 7d` cumulative snowfall with elevation-graded orographic scaling), **`Depth`** (lying snowpack with honest low-depth `Grid Est.` filtering), and **`Precip`** (live hourly rain/snow split), layered with **Warm Amber lee-slope wind-loading** and a hairline snow-line contour.
- **Storm Playback & 8-Day Rollover:** Smooth Play/Pause timeline animation (3-hour stride) with dynamic day-jump pills spanning the full 168-hour window.
- **Tap-Anywhere Terrain Point Inspector:** Tap any slope, ridge, or glen on the 3D map to drop a crosshair beacon and inspect zero-extra-API local estimates sampled straight from cached DEM tiles — **Elevation**, **Slope & Aspect**, **Local Temp** (lapse-rate derived from the 0°C freezing level), **Est. Snow**, **Est. Wind**, and live condition badges (`Lee-Loading`, `Wind-Scoured Ridge`, `Dry Powder`, `Wet / Thaw Zone`, `Cold & Dry`).
- **2D Windy Integration:** Embedded Windy ECMWF contours and wind maps with an external-link guard so outbound attribution links open cleanly in the system browser.

### Scottish Mountain Intelligence & Safety
- **Surface Texture & Visibility Predictors:** Classifies snow surfaces (`Cold Pow`, `Wind-Packed Chalk`, `Wet Cement`, `Spring Corn`, `Bulletproof Ice`) and flags `Bluebird`, `Clag / Whiteout`, or `Inversion Likely` conditions directly under each resort header.
- **5-Step SAIS Avalanche Hazard Scale:** Live SAIS hazard levels (`Low` through `Very High`) mapped to Glencoe, Lochaber, Northern Cairngorms, and Southern Cairngorms alongside live Met Office warnings, MWIS, Met Office Mountain Forecast, and background Android **Mountain & Powder Push Alerts** (`06:00–21:00 UK`).

### Trip Planner
- **7-Day Strike Scoring:** Dedicated **Trip Planner** tab ranking Scotland's Big 5 across the week with `Prime`, `Good`, `Marginal`, `Thaw Risk`, and `Wind Hold` verdicts.
- **Postcode-Driven Logistics:** Calculates the best riding window, leave-by time from your saved UK postcode, overnight base temperature, and consensus snowfall — also linked straight from each resort's **Best Day** shortcut.

### Live Lift, Piste & Resort Ops Feeds
- **Zero-Bloat Live Scraper:** Powered by a scheduled GitHub Actions static JSON feed ([`data/lift_status.json`](data/lift_status.json)) updated via [`scripts/scrape_lift_status.py`](scripts/scrape_lift_status.py).
- **Per-Lift Status & Tap-to-Expand Ops Notes:** Displays live lift/piste counts (`2/13 Lifts`, `Partial`, `Wind Hold`), an `All | Open` lift filter pill, and expandable live **Resort Ops Notes** with freshness timestamps.

### Webcams & Road Gates
- **Live Road & Snow-Gate Telemetry:** Surfaces access road status (`B970`, `A93`, etc.), live snow-gate badges, Traffic Scotland camera links, resort live video feeds, and a pinch-zoom `InteractiveViewer` lightbox.
- **Yesterday vs. Today Comparison:** Caches rolling daily webcam snapshots and presents them in a clean **`Side-by-Side | Yesterday | Today`** comparison view with corner capture timestamps.

### Offline "No-Signal" Car-Park Mode
- Persists the latest `HillForecast` JSON, SAIS hazard summaries, lift status feed, and primary webcam snapshots to local files in the app's files directory (`scotsnow_cache/`).
- Automatically loads cached data on startup or network timeout with a single muted `Offline • Updated Xh ago` header pill and clean `Requires signal` states on live-only radar/web controls.

### Custom On-Device Snow Alerts
- Expandable **Custom Snow Alert** per resort in **Socials & Alerts**: configure `minSnow72hCm` (`5`, `10`, `15`, `20` cm), `maxGustMph` (`30`, `40`, `50` mph), and `Good surface only` filtering.
- **Quiet Hours (`22:00–07:00`)** toggle in **Data Sources & Credits**, **24-hour per-resort cooldown**, and periodic **Android `WorkManager`** background checks (6h interval, network + battery-not-low constraints) dispatching via `ScotSnowAlertReceiver`.

### Live Radar, Android Home Widget & Monochrome Brand
- **Weather Radar:** RainViewer past-2-hour radar animation + OpenStreetMap base tiles + OpenSnowMap piste overlay (`Offline Map Pack` pre-warming for Scotland & Northern England).
- **Android Home Widget:** Monochrome 6:30 AM widget for your top 3 starred hills with ColorOS 15–compatible `previewLayout` metadata and an in-app **Add Home Screen Widget** pinning button.
- **Monochrome Brand Identity:** Full-frame Light (`#000000` background / white 3-peak emblem) and Dark (`#FFFFFF` background / black 3-peak emblem) adaptive launcher icons and native splash screens.

---

## Architecture & Tech Stack
- **Framework:** Flutter (Material 3, Atmospheric Glass UI, `Space Grotesk` + `Plus Jakarta Sans` with `tabularFigures()`).
- **Routing & State:** `go_router` + `ChangeNotifier` (`AppStateViewModel`) with strictly in-memory **QA Scenario Simulator** (7-tap the disclaimer card in **Data Sources & Credits**).
- **Data & Services:**
  - `OpenMeteoService` (batched base/summit NWP forecasts in background isolate)
  - `SaisService` (fail-safe SAIS RSS parser)
  - `LiftStatusService` (GitHub raw static JSON feed + local cache)
  - `PostcodeTravelService` (`postcodes.io` + single-request `OSRM Table API` with Haversine fallback)
  - `LocalCacheService` (documents-directory JSON & rolling webcam storage)
  - `OfflineMapPackService` (`flutter_map` 7-day disk tile cache)
- **Native Android:** Kotlin `MainActivity`, `ScotSnowWidgetProvider`, `ScotSnowAlertReceiver`, and `ScotSnowAlertWorker` (`androidx.work:work-runtime-ktx`).

---

## Local Development & Verification
```powershell
cd C:\dev\scotsnow
flutter pub get
dart analyze lib test
flutter test --no-pub --timeout 60s
```

### CI / Cloud Workflows
- [`.github/workflows/build-android.yml`](.github/workflows/build-android.yml): Runs `dart analyze`, `flutter test`, and builds signed release APKs on `main`, `v*` tags, and manual dispatch.
- [`.github/workflows/update_lift_status.yml`](.github/workflows/update_lift_status.yml): Runs `scripts/scrape_lift_status.py` every 30 min (`06:00–16:00` GMT, Nov–Apr) and commits updated `data/lift_status.json` when changed.
