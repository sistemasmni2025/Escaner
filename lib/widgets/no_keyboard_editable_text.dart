import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A custom EditableText that suppresses the software keyboard request on focus.
/// This allows hardware barcode scanners (running in Keystroke Wedge mode)
/// to type directly into the focused field without triggering the on-screen keyboard.
class NoKeyboardEditableText extends EditableText {
  NoKeyboardEditableText({
    super.key,
    required super.controller,
    required super.focusNode,
    required super.style,
    required super.cursorColor,
    required super.backgroundCursorColor,
    super.keyboardType = TextInputType.text,
    super.autofocus = true,
    super.showCursor = false,
    super.onChanged,
    super.onSubmitted,
  });

  @override
  EditableTextState createState() => _NoKeyboardEditableTextState();
}

class _NoKeyboardEditableTextState extends EditableTextState {
  @override
  void requestKeyboard() {
    // Overriding this method to do nothing completely prevents
    // the system from triggering the soft keyboard display request.
    // Also explicitly call TextInput.hide to ensure native state is hidden.
    SystemChannels.textInput.invokeMethod('TextInput.hide');
  }
}
