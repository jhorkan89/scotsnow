# ScotSnow (v1.5.1)

A fast, offline-first Flutter snowsports companion for Scottish ski resorts, volunteer club hills, and UK dry slopes.

Built around a **3-tab floating frosted-glass dock** (**Resorts** | **Snow Forecast** | **Weather Radar**), ScotSnow combines batched multi-model mountain weather, Scottish-specific snow and visibility intelligence, a postcode-driven weekend planner, and zero-bloat live lift counts.

---

## Key Features

### Multi-Model Snow Forecasting
- **3-Model Consensus:** Batched Open-Meteo forecasts at both **base** and **summit** elevations comparing **UK Met Office (`ukmo_seamless`)**, **ECMWF (`ecmwf_ifs025`)**, and **NOAA GFS (`gfs_seamless`)** in two requests.
- **7-Day Stacked Micro-Bars:** Expand any resort on the **Snow Forecast** tab for a compact 7-day stacked UKMO / ECMWF / GFS horizontal bar breakdown with dry-day collapsing (`—`) and peak daylight gusts.
- **Mountain Elevation Profile & 24h Trend:** Visualizes base-to-summit elevation, freezing level, estimated snow/rain line, and an interactive 24-hour scrubbable chart (`Temp °C`, `Freeze m`, `Gusts mph`).

### Scottish Mountain Intelligence
- **Surface Texture Predictor:** Classifies conditions into `Cold Pow`, `Wind-Packed Chalk`, `Wet Cement`, `Spring Corn`, or `Bulletproof Ice` from past-48h thaw/precip history and current summit telemetry, with tap-to-explain gear callouts.
- **Flat-Light & Cloud-Inversion Detector:** Flags `Bluebird`, `Clear Below [X]m`, `Clagged In (Low-Light Lens)`, or `Inversion Likely` directly under the resort header.
- **Wind Direction, Leeward Loading & Lift-Hold Risk:** Renders directional wind flow arrows along the 24h **Gusts mph** curve with resort-specific leeward gully loading and exposure notes.
- **Live SAIS Avalanche Hazard Badges:** Fail-safe daily hazard pills (`Low` to `Very High`, or `Off-season` when inactive) mapped to Glencoe, Lochaber, Northern Cairngorms, and Southern Cairngorms.

### Weekend "Send It" Planner
- Accessible from **Snow Forecast → Weekend Planner ›** (ranks the 5 main Scottish resorts for the upcoming `Fri–Sun` or `Sat–Mon` window).
- Surfaces the **best 4-hour daylight riding window**, **Leave-By time** (computed from your saved UK postcode drive time), **overnight base car-park temperature**, consensus snowfall, and expected surface.

### Live Lift & Piste Status
- Powered by a zero-bloat GitHub Actions static JSON feed ([`data/lift_status.json`](data/lift_status.json)) generated every 30 minutes (`06:00–16:00` GMT, Nov–Apr) by [`scripts/scrape_lift_status.py`](scripts/scrape_lift_status.py).
- Displays a crisp `14/22 Lifts` or `Closed` pill next to the resort verdict on the main **Resorts** feed, and hides cleanly when off-season or `>24h` stale.

### Webcams & Road Gates
- **Natural-Aspect Pinch-Zoom Webcams:** Full-screen `InteractiveViewer` lightbox with manual reload and mobile browser `User-Agent` headers for Scottish snow gate cameras.
- **Yesterday vs. Today Slider:** Caches up to 2 rolling daily snapshots per resort's primary webcam and reveals an interactive horizontal before/after comparison slider when both snapshots are available.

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
