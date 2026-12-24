package `in`.fixkaro.worker

import android.app.ActivityManager
import android.app.NotificationManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// The Truecaller SDK needs a FragmentActivity, and shows its consent screen over a transparent background
class MainActivity : FlutterFragmentActivity() {
    override fun getBackgroundMode(): BackgroundMode = BackgroundMode.transparent

    // Job alert reliability (lib/features/worker/services/worker_reliability_service.dart)
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "in.fixkaro.worker/reliability")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getStatus" -> result.success(reliabilityStatus())
                    "openSettings" -> result.success(openSettings(call.argument<String>("page") ?: "app"))
                    else -> result.notImplemented()
                }
            }
    }

    // A value Android cannot report on this version counts as not restricted
    private fun reliabilityStatus(): Map<String, Any> {
        val power = getSystemService(Context.POWER_SERVICE) as PowerManager
        val notifications = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val activities = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        return mapOf(
            "manufacturer" to (Build.MANUFACTURER ?: ""),
            "brand" to (Build.BRAND ?: ""),
            "ignoringBatteryOptimizations" to
                (Build.VERSION.SDK_INT < Build.VERSION_CODES.M || power.isIgnoringBatteryOptimizations(packageName)),
            "notificationsEnabled" to
                (Build.VERSION.SDK_INT < Build.VERSION_CODES.N || notifications.areNotificationsEnabled()),
            "backgroundRestricted" to
                (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P && activities.isBackgroundRestricted)
        )
    }

    // "page" when the asked page opened, "app" when only the app's settings did, "failed" when neither
    private fun openSettings(page: String): String {
        val wanted: List<Intent> = when (page) {
            // The list of apps: needs no REQUEST_IGNORE_BATTERY_OPTIMIZATIONS permission (Play policy)
            "battery" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                listOf(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
            } else {
                emptyList()
            }
            "notifications" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                listOf(
                    Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                        .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                )
            } else {
                emptyList()
            }
            "autostart" -> autostartScreens().map { (pkg, cls) -> Intent().setComponent(ComponentName(pkg, cls)) }
            else -> emptyList()
        }
        if (wanted.any { tryStart(it) }) return "page"
        val app = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))
        return if (tryStart(app)) "app" else "failed"
    }

    // Undocumented maker screens: they differ between versions, so each is tried in turn
    private fun autostartScreens(): List<Pair<String, String>> {
        val phone = "${Build.MANUFACTURER} ${Build.BRAND}".lowercase()
        return when {
            listOf("xiaomi", "redmi", "poco").any { phone.contains(it) } -> listOf(
                "com.miui.securitycenter" to "com.miui.permcenter.autostart.AutoStartManagementActivity"
            )
            listOf("oppo", "realme").any { phone.contains(it) } -> listOf(
                "com.oplus.safecenter" to "com.oplus.safecenter.permission.startup.StartupAppListActivity",
                "com.coloros.safecenter" to "com.coloros.safecenter.permission.startup.StartupAppListActivity",
                "com.coloros.safecenter" to "com.coloros.safecenter.startupapp.StartupAppListActivity",
                "com.oppo.safe" to "com.oppo.safe.permission.startup.StartupAppListActivity"
            )
            listOf("vivo", "iqoo").any { phone.contains(it) } -> listOf(
                "com.vivo.permissionmanager" to "com.vivo.permissionmanager.activity.BgStartUpManagerActivity",
                "com.iqoo.secure" to "com.iqoo.secure.ui.phoneoptimize.BgStartUpManager",
                "com.iqoo.secure" to "com.iqoo.secure.ui.phoneoptimize.AddWhiteListActivity"
            )
            phone.contains("samsung") -> listOf(
                "com.samsung.android.lool" to "com.samsung.android.sm.battery.ui.BatteryActivity",
                "com.samsung.android.lool" to "com.samsung.android.sm.ui.battery.BatteryActivity"
            )
            else -> emptyList()
        }
    }

    // A missing or protected screen throws; that is expected and never crashes the app
    private fun tryStart(intent: Intent): Boolean = try {
        startActivity(intent)
        true
    } catch (e: Exception) {
        false
    }
}
