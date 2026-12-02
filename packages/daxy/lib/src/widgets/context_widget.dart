import 'dart:async';

import 'package:daxy/src/core/navigation/routes.dart';
import 'package:flutter_monaco/flutter_monaco.dart';
import 'package:material_ui/material_ui.dart';

/// A Monaco editor view used to display or edit a JSON/YAML context.
///
/// The editor is read-only unless an [onChanged] is supplied, and shows a
/// loading spinner until the Monaco controller reports it is ready.
class const ContextWidget({
  super.key,

  /// The language the editor should use for syntax highlighting.
  final MonacoLanguage language = MonacoLanguage.yaml,

  /// Invoked when the user edits the content; when `null` the editor is
  /// read-only.
  final ValueChanged<String>? onChanged,

  /// Invoked once the Monaco controller is available so a parent can bind to it.
  required final ValueChanged<MonacoController> onReady,
}) extends StatefulWidget {
  @override
  State createState() => _ContextWidgetState();
}

class _ContextWidgetState() extends State<ContextWidget> {
  MonacoController? _controller;
  var _ready = false;

  Widget _buildMonaco(BuildContext context) => MonacoEditor(
    loadingBuilder: (_) =>
        SizedBox.expand(child: ColoredBox(color: Color(0xff1e1e1e))),
    onReady: (controller) {
      _controller = controller;
      widget.onReady(controller);
      // Defer the ready flag a beat so the editor has time to render.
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
    final controller = _controller;
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8.0),
          child: _buildMonaco(context),
        ),
        if (controller != null)
          MonacoFocusGuard(
            controller: controller,
            modalRouteObserver: Routes.routeObserver,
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
