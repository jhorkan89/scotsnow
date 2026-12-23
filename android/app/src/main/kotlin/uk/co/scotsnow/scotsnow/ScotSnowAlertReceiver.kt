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

            val rules = try {
                JSONObject(rulesJson).optJSONArray("rules") ?: JSONArray()
            } catch (_: Exception) {
                JSONArray()
            }

            val workManager = WorkManager.getInstance(context)
            if (rules.length() == 0) {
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
            val quietHoursEnabled = rootObj.optBoolean("quietHoursEnabled", true)
            val hour = Calendar.getInstance().get(Calendar.HOUR_OF_DAY)
            if (quietHoursEnabled && (hour >= 22 || hour < 7)) return

            val rules = rootObj.optJSONArray("rules") ?: return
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
                    "&hourly=temperature_2m,snowfall,wind_gusts_10m,freezing_level_height" +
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

                if (watchWindow && gustNow < 35.0 && frzNow <= summitElev) {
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
