package com.payssho.home_device_manager

import android.content.Context
import android.net.wifi.WifiManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private var verrou: WifiManager.MulticastLock? = null

    /**
     * Android jette les paquets multicast sans « verrou multicast » : on le
     * prend le temps de chercher les écrans Veilleuse en mDNS
     * (lib/telecommande/decouverte.dart).
     */
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "maison/multicast")
            .setMethodCallHandler { appel, reponse ->
                when (appel.method) {
                    "prendre" -> {
                        if (verrou == null) {
                            val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                            verrou = wifi.createMulticastLock("veilleuse").apply {
                                setReferenceCounted(false)
                                acquire()
                            }
                        }
                        reponse.success(null)
                    }
                    "rendre" -> {
                        verrou?.release()
                        verrou = null
                        reponse.success(null)
                    }
                    else -> reponse.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        verrou?.release()
        verrou = null
        super.onDestroy()
    }
}
