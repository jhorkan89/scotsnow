# ScotSnow (v0.2.0)

Flutter Android/iOS/Web companion for Scottish and Northern English snowsports.

## What's new in v0.2.0
- **No more placeholder lift counts.** The v0.1.0 lift numbers (e.g. Glenshee 14/22) were test data, not live. Natural-snow hills now show "Check Live Report" with a link to the resort's official report. Weather, gusts, freezing level, snow forecast and radar are all live.
- **Home screen widget (Android):** top 3 starred hills with base/summit temp, gusts, freezing level and 72h snow. Syncs from Open-Meteo, works from cache when offline. Add it with "Pin 6:30 AM Widget" in the app, or long-press home screen > Widgets > ScotSnow.
- **Offline pack:** "Save Offline Pack" caches 7-day forecasts and Scotland/Pennines map tiles. Forecasts and the radar manifest also load from cache instantly on start-up.
- **Background alerts (on-device):** per-hill toggles for Powder (72h snow of 10 cm or more) and Weather Window, checked hourly between 06:00 and 21:00. No Firebase needed yet. Snow-gate alerts still wait for Phase 2.
- **Verified Instagram + Facebook links** (Instagram only where the venue really has one) and **resort logos** from official sites, with monogram fallbacks.

## Locations
- Codebase: `C:\dev\scotsnow` (outside OneDrive so build caches don't sync)
- APK: `ScotSnow-v0.2.0.apk` (here in OneDrive and in `C:\dev\scotsnow`)
- Installs over v0.1.0 and keeps your starred hills.

## Run on PC
```powershell
cd C:\dev\scotsnow
flutter run -d edge
```

## Phase 2 (next)
Firebase Firestore + scheduled scrapers for real lift/run status, snow-gate feeds (DATEX II), and FCM push topics.
