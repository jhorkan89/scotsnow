# ScotSnow (v0.3.3)

Flutter Android/iOS/Web companion for Scottish and Northern English snowsports.

## What's new in v0.3.3
- **Inline webcam loading & URL fixes:** Added a mobile Chrome `User-Agent` header on `Image.network` so `snowgatecameras.co.uk` still feeds don't return HTTP 425, added a 16:9 loading spinner placeholder while stills decode, and updated Cairngorm (`/live-webcams/`) and Lecht (`/webcams`) webcam page URLs.

## What's new in v0.3.2
- **Est. Snow/Rain Line:** Estimates snow line elevation (`freezingLevelM - 200 m`) per natural-snow hill (`Snow to base`, `Mixed lower / snow upper`, `Rain lower / snow top`, `Rain to summit`, or `Unknown`), shown on the `Forecast` tab, as compact daylight tags on each 7-day row, and as a `Rain to Summit` dashboard badge when precipitation is forecast.
- **Past 7d Model Trend (`past_days=7`):** Computes past-7-day snowfall, thaw hours (`> 1.0°C`), days since last snow (`>= 2.0 cm`), and an estimated surface hint (`Fresh Build`, `Freeze-Thaw Risk`, `Thaw Cycle`, `Cold / Dry`) while keeping all forward totals strictly anchored to now/future.
- **Cloud Android builds:** Added GitHub Actions (`.github/workflows/build-android.yml`) and Gradle release keystore wiring for automated signed APK builds on `main` and `v*` tags.

## What's new in v0.3.1
- **Fail-safe catalog & webcam cleanup:** Unverified natural-snow hills default to `Verify Gate` (`RoadGateStatus.unknown`), placeholder `.jpg` webcam URLs were removed, verified Snow Gate stills (Braemar & Strathdon) are retained, and `hasLiveLiftData` excludes `unknown`.
- **Detail tabs & snow agreement:** Real-snow hills use `Forecast` | `Lifts & Map` | `Cams & Roads` | `Socials & Alerts` (3 tabs for dry slopes), compact `Open Live Cam` cards replace broken 16:9 boxes, and `SnowTrackerScreen` + `Forecast` use 3-state `SnowModelAgreement` (`Light / Trace`, `Models Agree`, `Model Spread`) with window-scoped freeze/wind pills.
- **Radar & offline pack fixes:** RainViewer tiles use a non-persisted `NetworkTileProvider` with a 2-hour manifest cache limit and `1100ms` playback; offline pack taps no longer report false success when offline; resort logos show monogram fallbacks while loading.
- **Hidden QA Scenario Simulator:** 7-tap the disclaimer card in `Data Sources & Credits` to test `Big Snow Dump`, `Storm Lockout`, and `Broken Telemetry` in-memory with a pinned `SIMULATED DATA — NOT LIVE` banner.

## What's new in v0.3.0
- **Phase 2 Send-It matrix & fail-safe statuses:** Missing or unverified lift, road-gate, and freshness fields fail safe to `unknown` rather than open/closed; venue-aware `WindProfile` gust thresholds (gondola/chair, mixed, surface-only, dry slope); full verdict precedence and `verdictRank` sorting.
- **Best Day This Week (`Weather Outlook Only`):** Ranks the 7-day forecast over UK daylight riding hours (`09:00–16:00`), marks `Road & lifts TBC`, demotes Day 0 when confirmed closed, and shows a compact `Best: <Day>` inline caption on hill cards.
- **Est. Summit Visibility & honest model labels:** 3-tier (`Good` / `Patchy` / `Poor` / `Unknown`) summit visibility from batched Open-Meteo visibility & low-cloud cover (zero extra HTTP calls) with quick links to Webcams and MWIS; model snow depth and forecast wind disruption clearly labelled as estimates; missing telemetry kept nullable (`--`) instead of fabricated defaults.

## What's new in v0.2.0
- **No more placeholder lift counts.** The v0.1.0 lift numbers (e.g. Glenshee 14/22) were test data, not live. Natural-snow hills now show "Check Live Report" with a link to the resort's official report. Weather, gusts, freezing level, snow forecast and radar are all live.
- **Home screen widget (Android):** top 3 starred hills with base/summit temp, gusts, freezing level and 72h snow. Syncs from Open-Meteo, works from cache when offline. Add it with "Pin 6:30 AM Widget" in the app, or long-press home screen > Widgets > ScotSnow.
- **Offline pack:** "Save Offline Pack" caches 7-day forecasts and Scotland/Pennines map tiles. Forecasts and the radar manifest also load from cache instantly on start-up.
- **Background alerts (on-device):** per-hill toggles for Powder (72h snow of 10 cm or more) and Weather Window, checked hourly between 06:00 and 21:00. No Firebase needed yet. Snow-gate alerts still wait for Phase 2.
- **Verified Instagram + Facebook links** (Instagram only where the venue really has one) and **resort logos** from official sites, with monogram fallbacks.

## Locations
- Codebase: `C:\dev\scotsnow` (outside OneDrive so build caches don't sync)
- APK: `ScotSnow-v0.3.3.apk` (built via GitHub Actions on `main` / `v*` tags, or locally in `C:\dev\scotsnow`)
- Installs over v0.3.1 / v0.3.2 (when signed with the matching keystore) and keeps your starred hills and cached offline data.

## Run on PC
```powershell
cd C:\dev\scotsnow
flutter run -d edge
```

## Phase 2 (next)
Firebase Firestore + scheduled scrapers for real lift/run status, snow-gate feeds (DATEX II), and FCM push topics.
