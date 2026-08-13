import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_monaco/flutter_monaco.dart';

class ContextWidget extends StatefulWidget {
  const ContextWidget({
    super.key,
    this.language = MonacoLanguage.yaml,
    this.onChanged,
    required this.onReady,
  });

  final MonacoLanguage language;
  final ValueChanged<String>? onChanged;
  final ValueChanged<MonacoController> onReady;

  @override
  State createState() => _ContextWidgetState();
}

class _ContextWidgetState extends State<ContextWidget> {
  var _ready = false;

  Widget _buildMonaco(BuildContext context) => MonacoEditor(
    loadingBuilder: (_) =>
        SizedBox.expand(child: ColoredBox(color: Color(0xff1e1e1e))),
    onReady: (controller) {
      widget.onReady(controller);
      Timer(const Duration(milliseconds: 250), () {
        if (mounted) {
          setState(() => _ready = true);
        }
      });
    },
    options: EditorOptions(
      language: widget.language,
      readOnly: widget.onChanged == null,
      theme: MonacoTheme.vsDark,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8.0),
          child: _buildMonaco(context),
        ),
        if (!_ready)
          Positioned.fill(
            child: ColoredBox(
              color: const Color(0xff1e1e1e),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
      ],
    );
  }
}
