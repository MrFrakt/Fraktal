package org.fraktal.fraktal_hmi

import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    // An operator panel stays on while the HMI is in front: the screen never
    // dims or locks under it. Android drops the flag by itself whenever the
    // app leaves the foreground, so nothing else is held awake.
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        SecureStore.register(flutterEngine.dartExecutor.binaryMessenger, applicationContext)
    }
}
