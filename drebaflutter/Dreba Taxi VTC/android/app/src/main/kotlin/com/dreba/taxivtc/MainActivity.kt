package com.dreba.taxivtc

import android.os.Bundle
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Edge-to-edge rétrocompatible (Android 15+ et versions précédentes).
        WindowCompat.setDecorFitsSystemWindows(window, false)
    }
}
