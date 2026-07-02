import 'package:flutter/services.dart';

/// Manages communication with native Android Zebra DataWedge Broadcast Intents.
class ZebraChannelManager {
  static const _channel = MethodChannel('com.example.escaner/scan');
  static final List<Function(String)> _listeners = [];
  static bool _initialized = false;

  /// Initializes the MethodChannel handler to receive barcode scans from MainActivity.
  static void initialize() {
    if (_initialized) return;
    _initialized = true;

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onScan') {
        final String? barcode = call.arguments as String?;
        if (barcode != null && barcode.isNotEmpty) {
          broadcastScan(barcode);
        }
      }
    });
  }

  /// Manually broadcasts a scan event to all registered listeners.
  /// Can optionally exclude a specific listener (e.g., the dashboard itself) to prevent loops.
  static void broadcastScan(String barcode, {Function(String)? exclude}) {
    for (var listener in List.from(_listeners)) {
      if (listener == exclude) continue;
      try {
        listener(barcode.trim());
      } catch (_) {
        // Ignore errors in listeners
      }
    }
  }

  /// Adds a callback listener to receive scans.
  static void addListener(Function(String) listener) {
    if (!_listeners.contains(listener)) {
      _listeners.add(listener);
    }
  }

  /// Removes a registered listener.
  static void removeListener(Function(String) listener) {
    _listeners.remove(listener);
  }
}
