package uk.co.scotsnow.scotsnow

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/**
 * Periodic background worker triggered via Android AlarmManager (no external
 * Firebase setup required). Checks Open-Meteo for hills where the user has
 * enabled alerts and fires native notifications during daytime hours (06:00-21:00).
 */
class ScotSnowAlertReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        val pendingResult = goAsync()
        executor.execute {
            try {
                runAlertChecks(context.applicationContext)
            } finally {
                pendingResult.finish()
            }
        }
    }

    companion object {
        const val PREFS_ALERTS = "scotsnow_alerts"
        const val KEY_RULES = "alert_rules_json"
        const val CHANNEL_ID = "scotsnow_powder_alerts"

        private val executor = Executors.newSingleThreadExecutor()

        private const val WORK_NAME = "scotsnow_alert_checks"

        fun saveRulesAndSchedule(context: Context, rulesJson: String) {
            val prefs = context.getSharedPreferences(PREFS_ALERTS, Context.MODE_PRIVATE)
            prefs.edit().putString(KEY_RULES, rulesJson).apply()

            val alarmMgr = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val intent = Intent(context, ScotSnowAlertReceiver::class.java)
            val pending = PendingIntent.getBroadcast(
                context,
                7701,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )

            val rootObj = try {
                JSONObject(rulesJson)
            } catch (_: Exception) {
                JSONObject()
            }
            val globalEnabled = rootObj.optBoolean("globalAlertsEnabled", true)
            val rules = rootObj.optJSONArray("rules") ?: JSONArray()
            val watches = rootObj.optJSONArray("watchedWeekends") ?: JSONArray()

            val workManager = WorkManager.getInstance(context)
            if (!globalEnabled || (rules.length() == 0 && watches.length() == 0)) {
                alarmMgr.cancel(pending)
                workManager.cancelUniqueWork(WORK_NAME)
                return
            }

            val constraints = Constraints.Builder()
                .setRequiredNetworkType(NetworkType.CONNECTED)
                .setRequiresBatteryNotLow(true)
                .build()

            val workRequest = PeriodicWorkRequestBuilder<ScotSnowAlertWorker>(6, TimeUnit.HOURS)
                .setConstraints(constraints)
                .build()

            workManager.enqueueUniquePeriodicWork(
                WORK_NAME,
                ExistingPeriodicWorkPolicy.UPDATE,
                workRequest
            )

            val interval = AlarmManager.INTERVAL_HOUR
            alarmMgr.setInexactRepeating(
                AlarmManager.RTC_WAKEUP,
                System.currentTimeMillis() + interval,
                interval,
                pending
            )
        }

        fun showNotification(
            context: Context,
            hillId: String,
            title: String,
            body: String,
            notificationId: Int
        ) {
            val mgr =
                context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    "ScotSnow Powder & Mountain Alerts",
                    NotificationManager.IMPORTANCE_DEFAULT
                ).apply {
                    description = "Alerts for incoming snow dumps (>10cm) and weather windows"
                }
                mgr.createNotificationChannel(channel)
            }

            val tapIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                if (hillId.isNotBlank()) putExtra("hill_id", hillId)
            }
            val tapPending = PendingIntent.getActivity(
                context,
                notificationId,
                tapIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )

            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(context, CHANNEL_ID)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(context)
            }

            val notification = builder
                .setSmallIcon(R.drawable.ic_stat_scotsnow)
                .setColor(0xFF00D4FF.toInt())
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(Notification.BigTextStyle().bigText(body))
                .setContentIntent(tapPending)
                .setAutoCancel(true)
                .build()

            mgr.notify(notificationId, notification)
        }

        internal fun runAlertChecks(context: Context) {
            val prefs = context.getSharedPreferences(PREFS_ALERTS, Context.MODE_PRIVATE)
            val raw = prefs.getString(KEY_RULES, null) ?: return
            val rootObj = try {
                JSONObject(raw)
            } catch (_: Exception) {
                return
            }
            val globalEnabled = rootObj.optBoolean("globalAlertsEnabled", true)
            if (!globalEnabled) return
            val quietHoursEnabled = rootObj.optBoolean("quietHoursEnabled", true)
            val hour = Calendar.getInstance().get(Calendar.HOUR_OF_DAY)
            if (quietHoursEnabled && (hour >= 22 || hour < 7)) return

            val rules = rootObj.optJSONArray("rules") ?: JSONArray()
            val watches = rootObj.optJSONArray("watchedWeekends") ?: JSONArray()

            if (rules.length() > 0) {
                evaluatePerHillRules(context, prefs, rules)
            }
            if (watches.length() > 0) {
                evaluateWatchedWeekends(context, prefs, watches)
            }
        }

        private fun evaluatePerHillRules(
            context: Context,
            prefs: android.content.SharedPreferences,
            rules: JSONArray
        ) {
            if (rules.length() == 0) return

            val lats = mutableListOf<String>()
            val lons = mutableListOf<String>()
            val elevs = mutableListOf<String>()
            for (i in 0 until rules.length()) {
                val r = rules.getJSONObject(i)
                lats.add(r.optDouble("lat").toString())
                lons.add(r.optDouble("lon").toString())
                elevs.add(r.optInt("summitElev", 800).toString())
            }

            val urlStr =
                "https://api.open-meteo.com/v1/forecast" +
                    "?latitude=${lats.joinToString(",")}" +
                    "&longitude=${lons.joinToString(",")}" +
                    "&elevation=${elevs.joinToString(",")}" +
                    "&hourly=temperature_2m,snowfall,wind_gusts_10m,freezing_level_height,snow_depth" +
                    "&models=ukmo_seamless,gfs_seamless" +
                    "&forecast_days=3&wind_speed_unit=mph&timezone=Europe%2FLondon"

            val conn = try {
                (URL(urlStr).openConnection() as HttpURLConnection).apply {
                    connectTimeout = 8000
                    readTimeout = 8000
                }
            } catch (_: Exception) {
                return
            }

            if (conn.responseCode != 200) return
            val body = conn.inputStream.bufferedReader().use { it.readText() }.trim()
            val list = if (body.startsWith("[")) {
                JSONArray(body)
            } else {
                JSONArray().apply { put(JSONObject(body)) }
            }

            val todayKey = SimpleDateFormat("yyyy-MM-dd", Locale.UK).format(Date())
            val nowMs = System.currentTimeMillis()
            val cooldownMs = 24L * 60L * 60L * 1000L

            for (i in 0 until minOf(rules.length(), list.length())) {
                val r = rules.getJSONObject(i)
                val hillId = r.optString("id")
                val name = r.optString("name")
                val shortName = r.optString("shortName").ifBlank { shortResortName(name) }
                val summitElev = r.optInt("summitElev", 800)
                val watchPowder = r.optBoolean("powder10cm", false)
                val watchWindow = r.optBoolean("towOpen", false)
                val customEnabled = r.optBoolean("customEnabled", false)
                val minSnowCm = r.optInt("minSnow72hCm", 10)
                val maxGustMph = r.optInt("maxGustMph", 40)
                val onlyGoodSurface = r.optBoolean("onlyGoodSurface", true)

                val hourly = list.getJSONObject(i).optJSONObject("hourly") ?: continue
                val temps = hourly.optJSONArray("temperature_2m_ukmo_seamless")
                    ?: hourly.optJSONArray("temperature_2m_gfs_seamless")
                val snow = hourly.optJSONArray("snowfall_ukmo_seamless")
                    ?: hourly.optJSONArray("snowfall_gfs_seamless")
                val gusts = hourly.optJSONArray("wind_gusts_10m_ukmo_seamless")
                    ?: hourly.optJSONArray("wind_gusts_10m_gfs_seamless")
                val frz = hourly.optJSONArray("freezing_level_height_ukmo_seamless")
                    ?: hourly.optJSONArray("freezing_level_height_gfs_seamless")
                val depths = hourly.optJSONArray("snow_depth_ukmo_seamless")
                    ?: hourly.optJSONArray("snow_depth_gfs_seamless")
                val liftsOpen = r.optInt("liftsOpen", -1)
                val cachedDepthCm = r.optDouble("modelSnowDepthCm", -1.0)
                val liveDepthCm = if (depths != null && depths.length() > 0 && !depths.isNull(0)) {
                    depths.optDouble(0, -1.0) * 100.0
                } else {
                    cachedDepthCm
                }

                var snow72 = 0.0
                if (snow != null) {
                    for (idx in 0 until minOf(72, snow.length())) {
                        if (!snow.isNull(idx)) snow72 += snow.optDouble(idx, 0.0)
                    }
                }
                val tempNow = if (temps != null && temps.length() > 0 && !temps.isNull(0)) {
                    temps.optDouble(0, 0.0)
                } else {
                    0.0
                }
                val gustNow = if (gusts != null && gusts.length() > 0 && !gusts.isNull(0)) {
                    gusts.optDouble(0, 99.0)
                } else {
                    99.0
                }
                val frzNow = if (frz != null && frz.length() > 0 && !frz.isNull(0)) {
                    frz.optDouble(0, 2000.0)
                } else {
                    2000.0
                }

                if (customEnabled) {
                    val lastSentMs = prefs.getLong("last_sent_custom_$hillId", 0L)
                    val inCooldown = (nowMs - lastSentMs) < cooldownMs
                    val surfaceOk = !onlyGoodSurface || tempNow <= 0.5
                    if (!inCooldown && snow72 >= minSnowCm && gustNow <= maxGustMph && surfaceOk) {
                        showNotification(
                            context,
                            hillId,
                            "$shortName: Custom Snow Alert",
                            "${Math.round(snow72)} cm / 72h forecast with ${Math.round(gustNow)} mph gusts. Tap to view conditions.",
                            5000 + i
                        )
                        prefs.edit().putLong("last_sent_custom_$hillId", nowMs).apply()
                    }
                }

                if (watchPowder && snow72 >= 10.0) {
                    val sentKey = "sent_powder_${hillId}_$todayKey"
                    if (!prefs.getBoolean(sentKey, false)) {
                        showNotification(
                            context,
                            hillId,
                            "$shortName: Incoming Powder",
                            "${Math.round(snow72)} cm forecast over the next 72h. Tap to check models & radar.",
                            3000 + i
                        )
                        prefs.edit().putBoolean(sentKey, true).apply()
                    }
                }

                val hasViableSnowOrLifts =
                    liftsOpen > 0 || (liveDepthCm >= 3.0)
                if (watchWindow &&
                    gustNow < 35.0 &&
                    frzNow <= summitElev &&
                    hasViableSnowOrLifts) {
                    val sentKey = "sent_window_${hillId}_$todayKey"
                    if (!prefs.getBoolean(sentKey, false)) {
                        showNotification(
                            context,
                            hillId,
                            "$shortName: Good Weather Window",
                            "Summit gusts ${Math.round(gustNow)} mph & freeze line ${Math.round(frzNow)}m. Tap to check live lift report.",
                            4000 + i
                        )
                        prefs.edit().putBoolean(sentKey, true).apply()
                    }
                }
            }
        }

        private fun evaluateWatchedWeekends(
            context: Context,
            prefs: android.content.SharedPreferences,
            watches: JSONArray
        ) {
            val nowMs = System.currentTimeMillis()
            val isoFormat = SimpleDateFormat("yyyy-MM-dd", Locale.UK)
            val activeIndices = mutableListOf<Int>()
            val lats = mutableListOf<String>()
            val lons = mutableListOf<String>()
            val elevs = mutableListOf<String>()

            for (i in 0 until watches.length()) {
                val w = watches.getJSONObject(i)
                val endIso = w.optString("weekendEndIso")
                val sunDate = try {
                    isoFormat.parse(endIso)
                } catch (_: Exception) {
                    null
                }
                if (sunDate != null) {
                    val cal = Calendar.getInstance().apply {
                        time = sunDate
                        set(Calendar.HOUR_OF_DAY, 15)
                        set(Calendar.MINUTE, 0)
                        set(Calendar.SECOND, 0)
                    }
                    if (nowMs >= cal.timeInMillis) continue
                }
                activeIndices.add(i)
                lats.add(w.optDouble("lat", 56.8872).toString())
                lons.add(w.optDouble("lon", -3.4150).toString())
                elevs.add(w.optInt("summitElev", 1068).toString())
            }

            if (activeIndices.isEmpty()) return

            val urlStr =
                "https://api.open-meteo.com/v1/forecast" +
                    "?latitude=${lats.joinToString(",")}" +
                    "&longitude=${lons.joinToString(",")}" +
                    "&elevation=${elevs.joinToString(",")}" +
                    "&hourly=temperature_2m,snowfall,wind_gusts_10m,freezing_level_height,snow_depth" +
                    "&models=ukmo_seamless,ecmwf_ifs025,gfs_seamless" +
                    "&forecast_days=14&wind_speed_unit=mph&timezone=Europe%2FLondon"

            val conn = try {
                (URL(urlStr).openConnection() as HttpURLConnection).apply {
                    connectTimeout = 9000
                    readTimeout = 9000
                }
            } catch (_: Exception) {
                return
            }

            if (conn.responseCode != 200) return
            val body = conn.inputStream.bufferedReader().use { it.readText() }.trim()
            val list = if (body.startsWith("[")) {
                JSONArray(body)
            } else {
                JSONArray().apply { put(JSONObject(body)) }
            }

            val cooldownMs = 12L * 60L * 60L * 1000L

            for (idx in 0 until minOf(activeIndices.size, list.length())) {
                val w = watches.getJSONObject(activeIndices[idx])
                val hillId = w.optString("hillId")
                val hillName = w.optString("hillName")
                val shortName = shortResortName(hillName)
                val satIso = w.optString("weekendStartIso")
                val sunIso = w.optString("weekendEndIso")
                val oldVerdict = w.optString("snapshotVerdict", "marginal")
                val oldSnow = w.optDouble("snapshotTotalSnowCm", 0.0)
                val oldGust = if (w.isNull("snapshotPeakDaytimeGustMph")) {
                    null
                } else {
                    w.optDouble("snapshotPeakDaytimeGustMph")
                }
                val baseElev = w.optInt("baseElev", 650)
                val summitElev = w.optInt("summitElev", 1068)

                val satDate = try {
                    isoFormat.parse(satIso)
                } catch (_: Exception) {
                    null
                } ?: continue
                val thuCal = Calendar.getInstance().apply {
                    time = satDate
                    add(Calendar.DAY_OF_YEAR, -2)
                }
                val friCal = Calendar.getInstance().apply {
                    time = satDate
                    add(Calendar.DAY_OF_YEAR, -1)
                }
                val thuIso = isoFormat.format(thuCal.time)
                val friIso = isoFormat.format(friCal.time)

                val hourly = list.getJSONObject(idx).optJSONObject("hourly") ?: continue
                val times = hourly.optJSONArray("time") ?: continue
                val uSnow = hourly.optJSONArray("snowfall_ukmo_seamless")
                val eSnow = hourly.optJSONArray("snowfall_ecmwf_ifs025")
                val gSnow = hourly.optJSONArray("snowfall_gfs_seamless")
                val gusts = hourly.optJSONArray("wind_gusts_10m_ecmwf_ifs025")
                    ?: hourly.optJSONArray("wind_gusts_10m_gfs_seamless")
                val frz = hourly.optJSONArray("freezing_level_height_gfs_seamless")
                    ?: hourly.optJSONArray("freezing_level_height_ukmo_seamless")

                var totalSnow = 0.0
                var peakDayGust: Double? = null
                var frzSum = 0.0
                var frzCount = 0

                for (h in 0 until times.length()) {
                    val tStr = times.optString(h)
                    if (tStr.length < 13) continue
                    val datePart = tStr.substring(0, 10)
                    val hourPart = tStr.substring(11, 13).toIntOrNull() ?: continue

                    val isBuildUp = datePart == thuIso || datePart == friIso
                    val isWeekendDaytime =
                        (datePart == satIso || datePart == sunIso) &&
                            hourPart in 9..16

                    if (!isBuildUp && !isWeekendDaytime) continue

                    var snowSum = 0.0
                    var snowCnt = 0
                    for (arr in listOf(uSnow, eSnow, gSnow)) {
                        if (arr != null && h < arr.length() && !arr.isNull(h)) {
                            snowSum += arr.optDouble(h, 0.0)
                            snowCnt++
                        }
                    }
                    if (snowCnt > 0) totalSnow += snowSum / snowCnt

                    if (isWeekendDaytime) {
                        if (gusts != null && h < gusts.length() && !gusts.isNull(h)) {
                            val g = gusts.optDouble(h)
                            if (peakDayGust == null || g > peakDayGust) peakDayGust = g
                        }
                        if (frz != null && h < frz.length() && !frz.isNull(h)) {
                            frzSum += frz.optDouble(h)
                            frzCount++
                        }
                    }
                }

                val highMph = when (hillId) {
                    "glencoe", "nevis_range" -> 45.0
                    else -> 48.0
                }
                val modMph = when (hillId) {
                    "glencoe", "nevis_range" -> 32.0
                    else -> 35.0
                }
                val avgFrz = if (frzCount > 0) frzSum / frzCount else null
                val midElev = (baseElev + summitElev) / 2.0

                val newVerdict = when {
                    peakDayGust != null && peakDayGust >= highMph -> "windHold"
                    avgFrz != null && avgFrz > summitElev + 250 && totalSnow < 2.0 -> "thawRisk"
                    totalSnow >= 10.0 && (peakDayGust == null || peakDayGust < modMph) &&
                        (avgFrz == null || avgFrz <= midElev + 150) -> "prime"
                    totalSnow >= 4.0 -> "good"
                    else -> "marginal"
                }

                val verdictFlipped = newVerdict != oldVerdict
                val isWindHoldDowngrade = newVerdict == "windHold" && oldVerdict != "windHold"
                val snowSwung = kotlin.math.abs(totalSnow - oldSnow) >= 5.0
                val gustCrossed45 = oldGust != null && peakDayGust != null &&
                    ((oldGust < 45.0 && peakDayGust >= 45.0) ||
                        (oldGust >= 45.0 && peakDayGust < 45.0))

                if (!verdictFlipped && !snowSwung && !gustCrossed45) continue

                val watchCooldownKey = "last_notified_watch_${hillId}_$satIso"
                val lastSentMs = prefs.getLong(watchCooldownKey, 0L)
                if (!isWindHoldDowngrade && (nowMs - lastSentMs) < cooldownMs) continue

                val bodyText = when {
                    verdictFlipped -> "Weekend verdict shifted: $oldVerdict → $newVerdict (${Math.round(totalSnow)} cm total)."
                    gustCrossed45 -> "Daytime summit gusts shifted to ${peakDayGust?.toInt() ?: 0} mph."
                    else -> "Weekend snow forecast shifted to ${Math.round(totalSnow)} cm (was ${Math.round(oldSnow)} cm)."
                }

                showNotification(
                    context,
                    hillId,
                    "$shortName Weekend Shift",
                    bodyText,
                    6000 + idx
                )
                prefs.edit().putLong(watchCooldownKey, nowMs).apply()
            }
        }

        fun shortResortName(raw: String): String {
            val trimmed = raw.trim()
            val mapped = when (trimmed) {
                "Cairngorm Mountain" -> "Cairngorm"
                "Glenshee Ski Centre" -> "Glenshee"
                "Glencoe Mountain Resort" -> "Glencoe"
                "Nevis Range" -> "Nevis Range"
                "The Lecht 2090" -> "The Lecht"
                "Lowther Hills Ski Club" -> "Lowther Hills"
                "Weardale Ski Club" -> "Weardale"
                "Yad Moss" -> "Yad Moss"
                "Ski-Allenheads" -> "Allenheads"
                "Lake District Ski Club (Raise)" -> "Raise"
                "Midlothian (Hillend)", "Midlothian Snowsports Centre" -> "Hillend"
                "Aberdeen Snowsports" -> "Aberdeen"
                "Bearsden Ski Club" -> "Bearsden"
                "Silksworth Ski Slope" -> "Silksworth"
                else -> null
            }
            if (mapped != null) return mapped

            var out = trimmed
            for (suffix in listOf(
                " Mountain Resort",
                " Ski Centre",
                " Ski Club",
                " Snowsports Centre",
                " Snowsports",
                " Ski Slope",
                " Mountain",
                " 2090"
            )) {
                if (out.endsWith(suffix)) {
                    out = out.substring(0, out.length - suffix.length).trim()
                }
            }
            return out.ifEmpty { trimmed }
        }
    }
}
