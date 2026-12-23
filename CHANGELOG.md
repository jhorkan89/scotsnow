# Changelog

All notable changes to **ScotSnow** are documented in this file.

## [1.5.1] - 2026-12-23 (`1.5.1+12`)

### Part 1 — Monochrome Overhaul, Widget Fix & Scottish Intelligence
- **Monochrome Brand, Adaptive Icons & Splash:**
  - Replaced legacy dual-tone icon assets with crisp Light (`#000000` bg, white 3-peak) and Dark (`#FFFFFF` bg, black 3-peak) PNGs, tight `15%` adaptive icon inset, Android 13+ monochrome layer, notification silhouette (`ic_stat_scotsnow`), and Light/Dark native splash screens.
  - Updated `ScotSnowBrandLogo` and `AboutScreen` to `v1.5.1`.
- **Android Home Widget Discovery (ColorOS 15):**
  - Updated `AndroidManifest.xml` receiver registration, added `previewLayout`, `previewImage`, `description`, and resize bounds in `scotsnow_widget_info.xml`, refreshed widget drawables to monochrome styling, and added an in-app **Add Home Screen Widget** button in `AboutScreen`.
- **Snow Forecast Polish:**
  - Shortened Glencoe's region label to `Rannoch Moor` to prevent subtitle clipping on narrow screens.
  - Replaced dense `0.0 / 0.2 / 0.7 cm` rows in the expanded 7-day breakdown with stacked UKMO / ECMWF / GFS horizontal micro-bars scaled to the weekly peak.
- **Scottish Mountain Intelligence:**
  - Added `wind_direction_10m`, `past48h`, and `next7dHourly` parsing in `OpenMeteoService` with zero extra HTTP calls.
  - Rendered directional wind flow arrows and leeward loading / lift-hold callouts on the **Gusts mph** 24h trend chart.
  - Added `ScottishIntelligence` (`ScottishSurfaceType`, `ScottishVisibilityState`, `WindLoadingAssessment`) and `SaisService` (fail-safe daily SAIS avalanche hazard fetcher) as compact interactive pills under the Resort Detail header with explanation bottom sheets.
  - Added `WeekendPlanner` and `WeekendPlannerSheet` (Fri–Sun / Sat–Mon ranking, best 4h riding window, postcode Leave-By time, overnight car-park temp) launched from **Snow Forecast → Weekend Planner ›**.

### Part 2 — Offline Mode, Yesterday/Today Webcams, Custom Alerts & Live Lift Status
- **Offline "No-Signal" Car-Park Mode & Rolling Webcam Slider:**
  - Added `LocalCacheService` backed by Android's `filesDir/scotsnow_cache/` for `forecast_cache.json`, `sais_cache.json`, `lift_status_cache.json`, and rolling `today.jpg` / `yesterday.jpg` primary webcam snapshots.
  - Wired `Offline • Updated Xh ago` status pill on `HillsScreen` and graceful `Requires signal` states on `RadarScreen` and `HillDetailScreen`.
  - Added the **Yesterday vs. Today** interactive horizontal comparison slider (`_WebcamCompareSlider`) in **Cams & Roads** when both daily snapshots exist.
- **Custom On-Device Snow Alerts & Android `WorkManager`:**
  - Added `CustomHillAlertRule` (`minSnow72hCm`, `maxGustMph`, `onlyGoodSurface`), `CustomAlertEvaluator`, global **Quiet Hours (`22:00–07:00`)** toggle in `AboutScreen`, and **Custom Snow Alert** controls in **Socials & Alerts**.
  - Added `ScotSnowAlertWorker` (`androidx.work:work-runtime-ktx:2.9.1`) and updated `ScotSnowAlertReceiver` for 6-hour periodic background checks with Quiet Hours and 24-hour per-resort cooldown enforcement.
- **Live Lift & Piste Count Static Feed:**
  - Added `scripts/scrape_lift_status.py`, `data/lift_status.json`, and `.github/workflows/update_lift_status.yml` (30-min winter cron `06:00–16:00` GMT).
  - Added `LiftStatusService` (`https://raw.githubusercontent.com/jhorkan89/scotsnow/main/data/lift_status.json`) with local offline fallback, `>24h` staleness hiding, and compact `X/Y Lifts` / `Closed` pills on `HillsScreen`.

### Verification
- `dart analyze lib test`: 0 issues.
- `flutter test --no-pub --timeout 60s`: **87/87** tests passing offline.

---

## [1.5.0]
- Consolidated bottom navigation into a 3-tab floating frosted-glass dock (**Resorts**, **Snow Forecast**, **Weather Radar**) and unified category filter chips.
- Added `MountainElevationProfile` painter, scrubbable `HourlyTrendChartCard`, 2x2 **Socials & Alerts** grid, full-screen pinch-zoom webcam lightbox, and smoother RainViewer radar frame transitions.

## [1.4.0]
- Introduced the **Atmospheric Glass** design system, `Space Grotesk` + `Plus Jakarta Sans` typography with `tabularFigures()`, `StaggeredEntrance` / `TactilePressScale` motion, and `AlpineCardBackdrop` topographic contours.

## [1.3.0]
- Replaced hardcoded city origins with UK postcode geocoding (`postcodes.io`), single-request `OSRM Table API` drive times, `StartupGate` first-launch onboarding, Google Maps / Waze navigation handover, and main feed resort logos + elevation ranges.

## [0.3.3]
- Added mobile browser `User-Agent` headers for `snowgatecameras.co.uk` still feeds, `Est. Snow/Rain Line`, `Past 7d Model Trend`, `QA Scenario Simulator`, and GitHub Actions signed Android APK builds.
