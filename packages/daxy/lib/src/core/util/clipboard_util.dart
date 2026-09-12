import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class ClipboardUtil {
  const ClipboardUtil._();

  static void copyToClipboard(BuildContext context, String contents) {
    Clipboard.setData(ClipboardData(text: contents));
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('COPIED TO CLIPBOARD')));
  }
}
