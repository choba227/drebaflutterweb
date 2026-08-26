package com.dreba.taxivtc

import android.os.Bundle
import androidx.activity.enableEdgeToEdge
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // Avant super.onCreate : rétrocompatibilité Android < 15.
        // Android 15+ (targetSdk 35) active le bord à bord par défaut.
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
    }
}
