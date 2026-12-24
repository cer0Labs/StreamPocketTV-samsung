package com.lab0126.streampockettv.samsung

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/** Lo que Dart no puede pedirle al móvil por su cuenta: la wifi, la pantalla, los ajustes y la voz. */
class MainActivity : FlutterActivity() {
    private lateinit var network: PhoneNetwork
    private lateinit var voice: PhoneVoice
    private val worker = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        network = PhoneNetwork(applicationContext)
        voice = PhoneVoice(applicationContext)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "streampockettv/phone").setMethodCallHandler(::answer)
    }

    override fun onStart() {
        super.onStart()
        network.start()
    }

    override fun onStop() {
        voice.stop()
        network.stop()
        super.onStop()
    }

    override fun onDestroy() {
        voice.shutdown()
        worker.shutdown()
        super.onDestroy()
    }

    private fun answer(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "network" -> inBackground(result) { network.snapshot() }
            "addressFor" -> inBackground(result) { network.addressFor(call.arguments as String) }
            "useWifi" -> inBackground(result) { network.useWifi(call.arguments == true) }
            "openWifi" -> result.success(openWifi())
            "openSettings" -> result.success(
                open(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))),
            )
            "openPage" -> result.success(open(Intent(Intent.ACTION_VIEW, Uri.parse(call.arguments as String))))
            "share" -> result.success(share(call.arguments as String))
            "folder" -> result.success(filesDir.path)
            "keepAwake" -> {
                val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                if (call.arguments == true) window.addFlags(flag) else window.clearFlags(flag)
                result.success(null)
            }
            "canSpeak" -> voice.canSpeak(call.arguments as String) { result.success(it) }
            "speak" -> voice.speak(
                call.argument<String>("text").orEmpty(),
                call.argument<String>("language").orEmpty(),
            ) { result.success(it) }
            "hush" -> {
                voice.stop()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    /** Preguntar por la red puede tardar, y no se puede hacer esperar a la pantalla. */
    private fun inBackground(result: MethodChannel.Result, work: () -> Any?) {
        worker.execute {
            val answer = runCatching(work)
            runOnUiThread {
                answer.fold({ result.success(it) }, { result.error("phone", it.javaClass.simpleName, null) })
            }
        }
    }

    /** Desde Android 10 sale un panel encima de la app, sin salir de ella. */
    private fun openWifi(): Boolean =
        (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && open(Intent(Settings.Panel.ACTION_WIFI))) ||
            open(Intent(Settings.ACTION_WIFI_SETTINGS))

    private fun share(text: String): Boolean =
        open(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text), null))

    private fun open(intent: Intent): Boolean = try {
        startActivity(intent)
        true
    } catch (_: ActivityNotFoundException) {
        false
    }
}
