package uk.co.scotsnow.scotsnow

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationManager
import android.os.Build
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "uk.co.scotsnow/home_widget"
    private val trailsChannelName = "uk.co.scotsnow/trails"
    private var pendingInitialHillId: String? = null
    private var pendingGpxResult: MethodChannel.Result? = null
    private var pendingLocationResult: MethodChannel.Result? = null

    companion object {
        private const val REQUEST_CODE_PICK_GPX = 4201
        private const val REQUEST_CODE_TRAILS_LOCATION = 4202
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val hillId = intent.getStringExtra("hill_id")
        if (!hillId.isNullOrBlank()) {
            pendingInitialHillId = hillId
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        pendingInitialHillId = intent?.getStringExtra("hill_id")

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            channelName
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "updateWidget" -> {
                    val payload = call.argument<String>("payload")
                    if (!payload.isNullOrBlank()) {
                        ScotSnowWidgetProvider.savePayload(this, payload)
                        ScotSnowWidgetProvider.updateAllWidgets(this)
                    }
                    result.success(true)
                }
                "pinWidget" -> {
                    val ok = ScotSnowWidgetProvider.requestPinWidget(this)
                    result.success(ok)
                }
                "syncAlertRules" -> {
                    val payload = call.argument<String>("payload") ?: "{\"rules\":[]}"
                    val askPerm = call.argument<Boolean>("requestPermission") ?: false
                    if (askPerm && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                            PackageManager.PERMISSION_GRANTED
                        ) {
                            requestPermissions(
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                4101
                            )
                        }
                    }
                    ScotSnowAlertReceiver.saveRulesAndSchedule(this, payload)
                    result.success(true)
                }
                "sendTestNotification" -> {
                    val hillName = call.argument<String>("hillName") ?: "Glenshee"
                    val shortName = call.argument<String>("shortName")
                        ?.takeIf { it.isNotBlank() }
                        ?: ScotSnowAlertReceiver.shortResortName(hillName)
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                        checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                        PackageManager.PERMISSION_GRANTED
                    ) {
                        requestPermissions(
                            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                            4102
                        )
                        result.success(false)
                    } else {
                        ScotSnowAlertReceiver.showNotification(
                            this,
                            "",
                            "$shortName: Alerts Active",
                            "Background weather & powder alerts are armed for $hillName.",
                            9901
                        )
                        result.success(true)
                    }
                }
                "getInitialHillId" -> {
                    val out = pendingInitialHillId
                    pendingInitialHillId = null
                    result.success(out)
                }
                "getAppFilesDir" -> {
                    result.success(filesDir.absolutePath)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            trailsChannelName
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "pickGpxFile" -> {
                    if (pendingGpxResult != null) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    pendingGpxResult = result
                    try {
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                        }
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQUEST_CODE_PICK_GPX)
                    } catch (_: Exception) {
                        pendingGpxResult = null
                        result.success(null)
                    }
                }
                "getCurrentLocation" -> {
                    val hasFine = checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) ==
                        PackageManager.PERMISSION_GRANTED
                    val hasCoarse = checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) ==
                        PackageManager.PERMISSION_GRANTED
                    if (hasFine || hasCoarse) {
                        result.success(readBestLastKnownLocation())
                    } else {
                        if (pendingLocationResult != null) {
                            result.success(null)
                            return@setMethodCallHandler
                        }
                        pendingLocationResult = result
                        requestPermissions(
                            arrayOf(
                                Manifest.permission.ACCESS_FINE_LOCATION,
                                Manifest.permission.ACCESS_COARSE_LOCATION
                            ),
                            REQUEST_CODE_TRAILS_LOCATION
                        )
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST_CODE_PICK_GPX) {
            val pending = pendingGpxResult
            pendingGpxResult = null
            if (pending == null) return
            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                pending.success(null)
                return
            }
            val uri = data.data!!
            try {
                var displayName = "route.gpx"
                contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                    ?.use { cursor ->
                        if (cursor.moveToFirst()) {
                            val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                            if (idx >= 0) {
                                displayName = cursor.getString(idx) ?: displayName
                            }
                        }
                    }
                val content = contentResolver.openInputStream(uri)?.bufferedReader(Charsets.UTF_8)
                    ?.use { it.readText() }
                if (content.isNullOrBlank()) {
                    pending.success(null)
                } else {
                    pending.success(mapOf("name" to displayName, "content" to content))
                }
            } catch (_: Exception) {
                pending.success(null)
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQUEST_CODE_TRAILS_LOCATION) {
            val pending = pendingLocationResult
            pendingLocationResult = null
            if (pending == null) return
            val granted = grantResults.any { it == PackageManager.PERMISSION_GRANTED }
            if (granted) {
                pending.success(readBestLastKnownLocation())
            } else {
                pending.success(null)
            }
        }
    }

    private fun readBestLastKnownLocation(): Map<String, Any?>? {
        return try {
            val lm = getSystemService(Context.LOCATION_SERVICE) as? LocationManager ?: return null
            val providers = listOf(
                LocationManager.GPS_PROVIDER,
                LocationManager.NETWORK_PROVIDER,
                LocationManager.PASSIVE_PROVIDER
            )
            var best: Location? = null
            for (provider in providers) {
                val loc = try {
                    lm.getLastKnownLocation(provider)
                } catch (_: SecurityException) {
                    null
                } catch (_: Exception) {
                    null
                }
                if (loc != null) {
                    if (best == null || loc.time > best.time) {
                        best = loc
                    }
                }
            }
            best?.let { loc ->
                mapOf(
                    "lat" to loc.latitude,
                    "lon" to loc.longitude,
                    "altM" to if (loc.hasAltitude()) loc.altitude else null,
                    "accuracyM" to if (loc.hasAccuracy()) loc.accuracy.toDouble() else null
                )
            }
        } catch (_: SecurityException) {
            null
        } catch (_: Exception) {
            null
        }
    }
}
