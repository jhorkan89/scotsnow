package uk.co.scotsnow.scotsnow

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.Executors

class ScotSnowWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (widgetId in appWidgetIds) {
            renderWidget(context, appWidgetManager, widgetId)
        }
        refreshInBackground(context)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == ACTION_REFRESH) {
            updateAllWidgets(context)
            refreshInBackground(context)
        }
    }

    companion object {
        const val PREFS_NAME = "scotsnow_home_widget"
        const val KEY_PAYLOAD = "widget_payload"
        const val ACTION_REFRESH = "uk.co.scotsnow.scotsnow.ACTION_WIDGET_REFRESH"

        private val executor = Executors.newSingleThreadExecutor()

        fun savePayload(context: Context, payloadJson: String) {
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit()
                .putString(KEY_PAYLOAD, payloadJson)
                .apply()
        }

        fun updateAllWidgets(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, ScotSnowWidgetProvider::class.java)
            )
            for (id in ids) {
                renderWidget(context, manager, id)
            }
        }

        fun requestPinWidget(context: Context): Boolean {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
            val manager = AppWidgetManager.getInstance(context)
            if (!manager.isRequestPinAppWidgetSupported) return false
            val provider = ComponentName(context, ScotSnowWidgetProvider::class.java)
            return manager.requestPinAppWidget(provider, null, null)
        }

        private fun renderWidget(
            context: Context,
            manager: AppWidgetManager,
            widgetId: Int
        ) {
            val views = RemoteViews(context.packageName, R.layout.scotsnow_widget)
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val raw = prefs.getString(KEY_PAYLOAD, null)

            // Header refresh broadcast
            val refreshIntent = Intent(context, ScotSnowWidgetProvider::class.java).apply {
                action = ACTION_REFRESH
            }
            val refreshPending = PendingIntent.getBroadcast(
                context,
                9001,
                refreshIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_refresh_btn, refreshPending)

            // Root click opens app
            views.setOnClickPendingIntent(
                R.id.widget_root,
                launchAppIntent(context, null, 9000)
            )

            val rowIds = intArrayOf(R.id.widget_row_1, R.id.widget_row_2, R.id.widget_row_3)
            val nameIds = intArrayOf(R.id.widget_name_1, R.id.widget_name_2, R.id.widget_name_3)
            val metaIds = intArrayOf(R.id.widget_meta_1, R.id.widget_meta_2, R.id.widget_meta_3)
            val tempIds = intArrayOf(R.id.widget_temp_1, R.id.widget_temp_2, R.id.widget_temp_3)
            val snowIds = intArrayOf(R.id.widget_snow_1, R.id.widget_snow_2, R.id.widget_snow_3)

            if (raw.isNullOrBlank()) {
                views.setViewVisibility(R.id.widget_empty, View.VISIBLE)
                views.setTextViewText(R.id.widget_updated_at, "Not synced")
                for (rId in rowIds) {
                    views.setViewVisibility(rId, View.GONE)
                }
                manager.updateAppWidget(widgetId, views)
                return
            }

            try {
                val root = JSONObject(raw)
                val hills = root.optJSONArray("hills") ?: JSONArray()
                val updatedIso = root.optString("updatedAt", "")
                views.setTextViewText(R.id.widget_updated_at, formatTimeLabel(updatedIso))

                if (hills.length() == 0) {
                    views.setViewVisibility(R.id.widget_empty, View.VISIBLE)
                    for (rId in rowIds) views.setViewVisibility(rId, View.GONE)
                } else {
                    views.setViewVisibility(R.id.widget_empty, View.GONE)
                    for (i in 0 until 3) {
                        if (i >= hills.length()) {
                            views.setViewVisibility(rowIds[i], View.GONE)
                            continue
                        }
                        val item = hills.getJSONObject(i)
                        val hillId = item.optString("id", "")
                        val name = item.optString("name", "Hill")
                        val verdict = item.optString("verdict", "")
                        val hasSummitTemp = !item.isNull("summitTempC")
                        val hasBaseTemp = !item.isNull("baseTempC")
                        val baseTemp = if (hasBaseTemp) "${item.optInt("baseTempC")}°" else "--"
                        val sumTemp = if (hasSummitTemp) "${item.optInt("summitTempC")}°C" else "--°C"
                        val gust = if (!item.isNull("summitGustMph")) "${item.optInt("summitGustMph")}mph" else "--"
                        val freeze = if (!item.isNull("freezeM")) "${item.optInt("freezeM")}m" else "--"
                        val snow = if (!item.isNull("snow72hCm")) "${item.optDouble("snow72hCm", 0.0)}cm" else "--cm"

                        views.setViewVisibility(rowIds[i], View.VISIBLE)
                        views.setTextViewText(nameIds[i], name)
                        views.setTextViewText(metaIds[i], "$verdict • Gust $gust • Frz $freeze")
                        views.setTextViewText(tempIds[i], "$baseTemp / $sumTemp")
                        views.setTextViewText(snowIds[i], snow)
                        views.setOnClickPendingIntent(
                            rowIds[i],
                            launchAppIntent(context, hillId, 9100 + i)
                        )
                    }
                }
            } catch (_: Exception) {
                views.setViewVisibility(R.id.widget_empty, View.VISIBLE)
            }

            manager.updateAppWidget(widgetId, views)
        }

        private fun launchAppIntent(
            context: Context,
            hillId: String?,
            requestCode: Int
        ): PendingIntent {
            val intent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                if (!hillId.isNullOrBlank()) {
                    putExtra("hill_id", hillId)
                }
            }
            return PendingIntent.getActivity(
                context,
                requestCode,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        }

        private fun formatTimeLabel(iso: String): String {
            return try {
                if (iso.length >= 16) "Sync ${iso.substring(11, 16)}" else "Cached"
            } catch (_: Exception) {
                "Cached"
            }
        }

        private fun refreshInBackground(context: Context) {
            val appCtx = context.applicationContext
            executor.execute {
                val prefs = appCtx.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                val raw = prefs.getString(KEY_PAYLOAD, null) ?: return@execute
                try {
                    val root = JSONObject(raw)
                    val hills = root.optJSONArray("hills") ?: return@execute
                    if (hills.length() == 0) return@execute

                    val lats = mutableListOf<String>()
                    val lons = mutableListOf<String>()
                    val elevs = mutableListOf<String>()
                    for (i in 0 until hills.length()) {
                        val h = hills.getJSONObject(i)
                        lats.add(h.optDouble("lat").toString())
                        lons.add(h.optDouble("lon").toString())
                        elevs.add(h.optInt("summitElev", 800).toString())
                    }

                    val urlStr =
                        "https://api.open-meteo.com/v1/forecast" +
                            "?latitude=${lats.joinToString(",")}" +
                            "&longitude=${lons.joinToString(",")}" +
                            "&elevation=${elevs.joinToString(",")}" +
                            "&hourly=temperature_2m,snowfall,wind_gusts_10m,freezing_level_height" +
                            "&models=ukmo_seamless,gfs_seamless" +
                            "&forecast_days=3&wind_speed_unit=mph&timezone=Europe%2FLondon"

                    val conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
                        connectTimeout = 8000
                        readTimeout = 8000
                    }
                    if (conn.responseCode != 200) return@execute
                    val body = conn.inputStream.bufferedReader().use { it.readText() }
                    val trimmed = body.trim()
                    val list = if (trimmed.startsWith("[")) {
                        JSONArray(trimmed)
                    } else {
                        JSONArray().apply { put(JSONObject(trimmed)) }
                    }

                    for (i in 0 until minOf(hills.length(), list.length())) {
                        val h = hills.getJSONObject(i)
                        val hourly = list.getJSONObject(i).optJSONObject("hourly") ?: continue
                        val temps = hourly.optJSONArray("temperature_2m_ukmo_seamless")
                            ?: hourly.optJSONArray("temperature_2m_gfs_seamless")
                        val gusts = hourly.optJSONArray("wind_gusts_10m_ukmo_seamless")
                            ?: hourly.optJSONArray("wind_gusts_10m_gfs_seamless")
                        val frzUk = hourly.optJSONArray("freezing_level_height_ukmo_seamless")
                        val frzGfs = hourly.optJSONArray("freezing_level_height_gfs_seamless")
                        val snow = hourly.optJSONArray("snowfall_ukmo_seamless")
                            ?: hourly.optJSONArray("snowfall_gfs_seamless")

                        if (temps != null && temps.length() > 0 && !temps.isNull(0)) {
                            h.put("summitTempC", Math.round(temps.optDouble(0)))
                        }
                        if (gusts != null && gusts.length() > 0 && !gusts.isNull(0)) {
                            h.put("summitGustMph", Math.round(gusts.optDouble(0)))
                        }
                        val fVal = when {
                            frzUk != null && frzUk.length() > 0 && !frzUk.isNull(0) -> frzUk.optDouble(0)
                            frzGfs != null && frzGfs.length() > 0 && !frzGfs.isNull(0) -> frzGfs.optDouble(0)
                            else -> Double.NaN
                        }
                        if (!fVal.isNaN()) {
                            h.put("freezeM", Math.round(fVal))
                        }
                        if (snow != null) {
                            var sum72 = 0.0
                            for (idx in 0 until minOf(72, snow.length())) {
                                if (!snow.isNull(idx)) sum72 += snow.optDouble(idx, 0.0)
                            }
                            h.put("snow72hCm", Math.round(sum72 * 10.0) / 10.0)
                        }
                    }

                    val nowIso = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss", Locale.UK).format(Date())
                    root.put("updatedAt", nowIso)
                    savePayload(appCtx, root.toString())
                    updateAllWidgets(appCtx)
                } catch (_: Exception) {
                    // Offline-safe: retain last cached values silently.
                }
            }
        }
    }
}
