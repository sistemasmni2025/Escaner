import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A widget that listens globally to hardware keyboard events to capture
/// barcode scans from Zebra devices (configured as keystroke wedge output).
class ZebraScannerListener extends StatefulWidget {
  final Widget child;
  final Function(String) onScan;
  final bool isEnabled;

  const ZebraScannerListener({
    super.key,
    required this.child,
    required this.onScan,
    this.isEnabled = true,
  });

  @override
  State<ZebraScannerListener> createState() => _ZebraScannerListenerState();
}

class _ZebraScannerListenerState extends State<ZebraScannerListener> {
  String _buffer = '';
  Timer? _debounceTimer;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    _debounceTimer?.cancel();
    super.dispose();
  }

  void _submitScan() {
    _debounceTimer?.cancel();
    final scannedData = _buffer.trim();
    if (scannedData.isNotEmpty) {
      widget.onScan(scannedData);
    }
    _buffer = '';
  }

  String? _getCharacter(LogicalKeyboardKey key, String? defaultChar) {
    if (defaultChar != null && defaultChar.isNotEmpty) {
      return defaultChar;
    }
    // Explicit mapping for numerical keys (standard and numpad) to bypass empty character issues in readOnly/TextInputType.none modes
    if (key == LogicalKeyboardKey.digit0 || key == LogicalKeyboardKey.numpad0) return '0';
    if (key == LogicalKeyboardKey.digit1 || key == LogicalKeyboardKey.numpad1) return '1';
    if (key == LogicalKeyboardKey.digit2 || key == LogicalKeyboardKey.numpad2) return '2';
    if (key == LogicalKeyboardKey.digit3 || key == LogicalKeyboardKey.numpad3) return '3';
    if (key == LogicalKeyboardKey.digit4 || key == LogicalKeyboardKey.numpad4) return '4';
    if (key == LogicalKeyboardKey.digit5 || key == LogicalKeyboardKey.numpad5) return '5';
    if (key == LogicalKeyboardKey.digit6 || key == LogicalKeyboardKey.numpad6) return '6';
    if (key == LogicalKeyboardKey.digit7 || key == LogicalKeyboardKey.numpad7) return '7';
    if (key == LogicalKeyboardKey.digit8 || key == LogicalKeyboardKey.numpad8) return '8';
    if (key == LogicalKeyboardKey.digit9 || key == LogicalKeyboardKey.numpad9) return '9';
    
    final label = key.keyLabel;
    if (label.length == 1) {
      return label;
    }
    return null;
  }

  bool _handleKeyEvent(KeyEvent event) {
    if (!widget.isEnabled) return false;

    // Only process KeyDownEvent to avoid duplicate processing on KeyUp
    if (event is KeyDownEvent) {
      final key = event.logicalKey;

      if (key == LogicalKeyboardKey.enter ||
          key == LogicalKeyboardKey.numpadEnter) {
        // When Zebra scanner finishes scanning, it sends an Enter key by default.
        _submitScan();
        return true; // Consume event to prevent focus submission or newline additions
      } else {
        // Collect characters
        final character = _getCharacter(key, event.character);
        if (character != null && character.isNotEmpty) {
          _buffer += character;

          // Zebra scanners send data very quickly in a burst.
          // In case the device's DataWedge profile is not configured to append "Enter",
          // we use a 150ms inactivity timer to auto-submit the accumulated barcode.
          _debounceTimer?.cancel();
          _debounceTimer = Timer(const Duration(milliseconds: 150), () {
            if (_buffer.isNotEmpty) {
              _submitScan();
            }
          });
        }
      }
    }
    return false; // Propagate event so standard text fields can still receive it if needed
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}
