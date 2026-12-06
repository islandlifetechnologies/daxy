import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Helpers for copying text to the system clipboard with user feedback.
class const ClipboardUtil._() {
  /// Copies [contents] to the clipboard and shows a confirmation [SnackBar].
  static void copyToClipboard(BuildContext context, String contents) {
    Clipboard.setData(ClipboardData(text: contents));
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('COPIED TO CLIPBOARD')));
  }
}
