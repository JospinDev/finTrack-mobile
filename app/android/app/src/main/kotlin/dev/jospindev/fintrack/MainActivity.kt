package dev.jospindev.fintrack

import android.content.ActivityNotFoundException
import android.content.Intent
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * local_auth needs a FragmentActivity to host the system biometric prompt.
 * With a plain FlutterActivity the prompt can never be shown, which is why
 * enabling the fingerprint option previously did nothing.
 */
class MainActivity : FlutterFragmentActivity() {

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "fintrack/system")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // Android never lets an app enrol a fingerprint itself; the
                    // most it can do is open the system enrolment screen.
                    "openBiometricEnrollment" -> result.success(openBiometricEnrollment())
                    else -> result.notImplemented()
                }
            }
    }

    private fun openBiometricEnrollment(): Boolean {
        val candidates = buildList {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                add(Intent(Settings.ACTION_BIOMETRIC_ENROLL).putExtra(
                    Settings.EXTRA_BIOMETRIC_AUTHENTICATORS_ALLOWED,
                    android.hardware.biometrics.BiometricManager.Authenticators.BIOMETRIC_STRONG,
                ))
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                @Suppress("DEPRECATION")
                add(Intent(Settings.ACTION_FINGERPRINT_ENROLL))
            }
            add(Intent(Settings.ACTION_SECURITY_SETTINGS))
        }
        for (intent in candidates) {
            try {
                startActivity(intent)
                return true
            } catch (_: ActivityNotFoundException) {
                // Some OEM builds strip the newer screens; try the next one.
            }
        }
        return false
    }
}
