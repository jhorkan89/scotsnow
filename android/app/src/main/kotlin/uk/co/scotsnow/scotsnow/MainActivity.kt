package uk.co.scotsnow.scotsnow

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "uk.co.scotsnow/home_widget"
    private var pendingInitialHillId: String? = null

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
    }
}
