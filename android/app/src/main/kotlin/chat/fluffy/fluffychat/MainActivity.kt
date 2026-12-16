package chat.fluffy.fluffychat

import io.flutter.embedding.android.FlutterFragment
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor.DartEntrypoint

import android.content.Context
import android.os.Build
import android.view.WindowManager
import androidx.activity.result.contract.ActivityResultContracts
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {

    // Upstream-PR #3063: App-Umschalter-Schutz (lib/utils/app_switcher_privacy.dart).
    private var appSwitcherPrivacyEnabled = false
    private var appSwitcherPrivacyForeground = true

    // Adressbuch (ContactsChannel): die Systemabfrage braucht die Activity.
    private var contacts: ContactsChannel? = null
    private var contactsAnswer: ((Boolean) -> Unit)? = null
    private val contactsPermission = registerForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions()
    ) { granted ->
        contactsAnswer?.invoke(granted.isNotEmpty() && granted.values.all { it })
        contactsAnswer = null
    }

    override fun attachBaseContext(base: Context) {
        super.attachBaseContext(base)
    }


    override fun provideFlutterEngine(context: Context): FlutterEngine? {
        return provideEngine(getApplicationContext())
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        // The engine was configured in provideEngine; only the
        // activity-bound channel is registered here.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            APP_SWITCHER_PRIVACY_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "setState" -> {
                    appSwitcherPrivacyEnabled = call.argument<Boolean>("enabled") ?: false
                    appSwitcherPrivacyForeground = call.argument<Boolean>("foreground") ?: true
                    applyAppSwitcherPrivacy()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        WebCookiesChannel.register(messenger, applicationContext)
        contacts?.dispose()
        contacts = ContactsChannel(messenger, applicationContext) { answer ->
            contactsAnswer?.invoke(false)
            contactsAnswer = answer
            contactsPermission.launch(ContactsChannel.PERMISSIONS)
        }
    }

    override fun onDestroy() {
        contacts?.dispose()
        contacts = null
        super.onDestroy()
    }

    private fun applyAppSwitcherPrivacy() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            setRecentsScreenshotEnabled(!appSwitcherPrivacyEnabled)
            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
            return
        }

        if (appSwitcherPrivacyEnabled && !appSwitcherPrivacyForeground) {
            window.setFlags(
                WindowManager.LayoutParams.FLAG_SECURE,
                WindowManager.LayoutParams.FLAG_SECURE
            )
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
    }

    // Prevent Flutter engine gets destroyed on back button close.
    override fun createFlutterFragment(): FlutterFragment =
        super.createFlutterFragment().apply {
            arguments?.putBoolean("destroy_engine_with_fragment", false)
        }

    companion object {
        private const val APP_SWITCHER_PRIVACY_CHANNEL =
            "chat.fluffy/app_switcher_privacy"

        var engine: FlutterEngine? = null
        fun provideEngine(context: Context): FlutterEngine {
            val eng = engine ?: FlutterEngine(context, emptyArray(), true, false)
            engine = eng
            return eng
        }

        // Make push services run in the same engine.
        // https://codeberg.org/UnifiedPush/flutter-connector/src/branch/main/unifiedpush_android/android/src/main/kotlin/org/unifiedpush/flutter/connector/UnifiedPushService.kt#L17-L32
        fun provideRunningEngine(context: Context): FlutterEngine {
            var eng = engine
            if (eng == null) {
                eng = provideEngine(context)
                eng.getLocalizationPlugin().sendLocalesToFlutter(
                    context.getResources().getConfiguration())
                eng.getDartExecutor().executeDartEntrypoint(
                    DartEntrypoint.createDefault())
            }
            return eng
        }
    }
}
