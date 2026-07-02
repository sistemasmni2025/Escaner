package com.example.escaner

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.example.escaner/scan"
    private var methodChannel: MethodChannel? = null

    private val scanReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent != null) {
                // Zebra DataWedge standard extras:
                // "com.symbol.datawedge.data_string" contains the barcode character data
                val barcode = intent.getStringExtra("com.symbol.datawedge.data_string")
                if (barcode != null) {
                    methodChannel?.invokeMethod("onScan", barcode)
                }
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val filter = IntentFilter().apply {
            addAction("com.example.escaner.SCAN")
            addAction("com.symbol.datawedge.api.ACTION")
            addAction("com.symbol.datawedge.ACTION")
        }

        // Context.RECEIVER_EXPORTED is represented by flag 2 (for compatibility on compilation)
        if (Build.VERSION.SDK_INT >= 33) {
            registerReceiver(scanReceiver, filter, 2)
        } else {
            registerReceiver(scanReceiver, filter)
        }
    }

    override fun onDestroy() {
        try {
            unregisterReceiver(scanReceiver)
        } catch (e: Exception) {
            // Ignore if not registered
        }
        super.onDestroy()
    }
}
