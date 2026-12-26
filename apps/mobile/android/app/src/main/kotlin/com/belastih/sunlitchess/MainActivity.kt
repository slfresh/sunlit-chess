package com.belastih.sunlitchess

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private var engine: FlutterEngine? = null
        private var handlesBack = false
    }

    /**
     * One Flutter engine for as long as the process lives. Android may end this window and make a new one. The chess
     * engines and the 3D board would outlive their Flutter engine, and could then not start again.
     */
    override fun provideFlutterEngine(context: Context): FlutterEngine =
        engine ?: FlutterEngine(context.applicationContext, flutterEngineFlags.toTypedArray()).also { engine = it }

    override fun shouldDestroyEngineWithHost(): Boolean = false

    /** Back on the first page leaves the app open. Android 10 and 11 would end the window. */
    override fun popSystemNavigator(): Boolean = moveTaskToBack(true)

    /** Flutter says this only when a page opens or closes. A new window has to know it too, or Back leaves the app. */
    override fun setFrameworkHandlesBack(frameworkHandlesBack: Boolean) {
        super.setFrameworkHandlesBack(frameworkHandlesBack)
        handlesBack = frameworkHandlesBack
    }

    @Suppress("DEPRECATION")
    override fun onCreate(savedInstanceState: Bundle?) {
        val back = handlesBack // super may change it
        super.onCreate(savedInstanceState)
        setFrameworkHandlesBack(back)
        // The board draws 60 pictures a second. On a 90 Hz screen that looks uneven; 60 and 120 Hz are fine.
        val now = windowManager.defaultDisplay.mode
        if (Math.round(now.refreshRate) % 60 == 0) return
        windowManager.defaultDisplay.supportedModes
            .firstOrNull { it.physicalWidth == now.physicalWidth && Math.round(it.refreshRate) == 60 }
            ?.let { window.attributes = window.attributes.apply { preferredDisplayModeId = it.modeId } }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "chess/phone").setMethodCallHandler { call, result ->
            when (call.method) {
                "share" -> {
                    val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, call.arguments as String)
                    startActivity(Intent.createChooser(send, null))
                    result.success(null)
                }
                "open" -> result.success(
                    try {
                        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(call.arguments as String)))
                        true
                    } catch (_: ActivityNotFoundException) {
                        false
                    },
                )
                else -> result.notImplemented()
            }
        }
    }
}
