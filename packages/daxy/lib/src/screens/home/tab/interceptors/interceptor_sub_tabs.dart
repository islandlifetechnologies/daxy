import 'dart:async';

import 'package:daxy/src/core/model/input_error.dart';
import 'package:daxy/src/core/repository/repository_locator.dart';
import 'package:daxy/src/core/repository/session_repository.dart';
import 'package:daxy/src/core/service/daxy_service.dart';
import 'package:daxy/src/core/theme/daxy_theme.dart';
import 'package:daxy/src/screens/home/tab/interceptors/sub_tab/interceptor_sub_tab.dart';
import 'package:daxy/src/widgets/animated_action_button.dart';
import 'package:daxy/src/widgets/context_widget.dart';
import 'package:daxy/src/widgets/daxy_error_widget.dart';
import 'package:daxy/src/widgets/daxy_tab_bar.dart';
import 'package:flutter_monaco/flutter_monaco.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:yaml_writer/yaml_writer.dart';
import 'package:yaon/yaon.dart';

/// The editor surface for a single [ProxyInterceptor] being worked on.
///
/// Presents a two-tab view over the current working interceptor: one tab
/// ([InterceptorSubTab]) edits the matching rule (URI, plugin, conditions,
/// responder, variables) and the other edits the responder's context map via a
/// Monaco editor.  A footer save button pushes the assembled interceptor to the
/// server through [DaxyService.updateInterceptor].
class const InterceptorSubTabs({super.key}) extends StatefulWidget {
  @override
  State createState() => _InterceptorSubTabsState();
}

class _InterceptorSubTabsState() extends State<InterceptorSubTabs> {
  final _inputError = InputError();
  final _logger = Logger('_InterceptorSubTabsState');
  late final DaxyService _service;
  late final SessionRepository _sessionRepository;

  // The Monaco controller backing the responder-context editor, created once the
  // editor is ready.  Null until then, so the reformat logic guards for it.
  MonacoController? _contextController;

  // Which of the two sub-tabs (Interceptor editor / Responder Context) is shown.
  var _index = 0;

  // Debounces the reformat so the editor is not re-parsed on every keystroke.
  Timer? _reformatTimer;

  @override
  void initState() {
    super.initState();
    final locator = context.read<RepositoryLocator>();
    _service = context.read<DaxyService>();

    _sessionRepository = locator.sessionRepository;
  }

  @override
  void dispose() {
    _reformatTimer?.cancel();
    super.dispose();
  }

  /// Parses the text currently in the responder-context editor, stores it as the
  /// interceptor's responder [InterceptorResponder.context], and writes the text
  /// back in normalized YAML.  Parsing errors are swallowed so a half-typed
  /// value does not disrupt editing.
  void _reformatCode() async {
    final controller = _contextController;

    if (controller == null) {
      return;
    }

    final context = (await controller.document.getText()).trim();
    try {
      final processed = yaon.parse(context);
      _sessionRepository.workingInterceptor = _sessionRepository
          .workingInterceptor
          .copyWith(
            responder: _sessionRepository.workingInterceptor.responder.copyWith(
              context: processed,
            ),
          );

      // Re-serialize to a canonical YAML form so the user sees a clean view.
      final formatted = YamlWriter(allowUnquotedStrings: true).write(processed);
      await controller.document.setText(formatted);
    } catch (_) {
      // no-op
    }

    _reformatTimer?.cancel();
    _reformatTimer = null;
  }

  /// Builds the footer save button.  On press it normalizes the interceptor's
  /// textual fields (an empty plugin defaults to the "match all" regexp `.*`),
  /// pushes the result to the server, and drives the [AnimatedActionButton]'s
  /// success/error animation from the outcome.
  Widget _buildSaveButton(BuildContext context) {
    return SizedBox(
      height: 80.0,
      child: AnimatedActionButton(
        errorBuilder: (context) => ColoredBox(
          color: DaxyTheme.danger,
          child: Center(child: const Icon(Icons.cancel)),
        ),
        onPressed: () async {
          // Bail out early if the condition editor surfaced a validation error.
          if (_inputError.error.isNotEmpty) {
            return false;
          }
          final interceptor = _sessionRepository.workingInterceptor;

          final description = interceptor.description?.trim();
          final interceptorName = interceptor.interceptorName?.trim();
          var plugin = interceptor.plugin.trim();
          // An empty plugin means "match every plugin", which the server
          // represents as the catch-all regexp.
          plugin = plugin.isEmpty ? '.*' : plugin;
          final uri = interceptor.uri.trim();

          final updated = interceptor.copyWith(
            description: description,
            interceptorName: interceptorName,
            plugin: plugin,
            uri: uri,
          );

          try {
            await _service.updateInterceptor(updated);
          } catch (e, stack) {
            _logger.severe('Error updating interceptor!', e, stack);
            return false;
          }
          return true;
        },
        successBuilder: (context) => ColoredBox(
          color: DaxyTheme.secondary,
          child: Center(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.check),
                SizedBox(width: DaxyPadding.md),
                const Text('Saved'),
              ],
            ),
          ),
        ),
        child: Container(
          alignment: Alignment.center,
          color: DaxyTheme.primary,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.save, color: DaxyTheme.background),
              SizedBox(width: DaxyPadding.md),
              const Text('Save', style: TextStyle(color: DaxyTheme.background)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Provider<InputError>.value(
      value: _inputError,
      child: StreamBuilder(
        stream: _sessionRepository.toStream(),
        builder: (context, asyncSnapshot) {
          return Column(
            children: [
              DaxyTabBar(
                initialIndex: _index,
                onChanged: (index) => setState(() => _index = index),
                tabs: ['Interceptor', 'Responder Context'],
              ),
              Expanded(
                child: [
                  InterceptorSubTab(),
                  ContextWidget(
                    onChanged: (value) {
                      _reformatTimer?.cancel();
                      _reformatTimer = Timer(const Duration(seconds: 1), () {
                        _reformatCode();
                      });
                      setState(() {});
                    },
                    onReady: (controller) {
                      _contextController = controller;
                      controller.document.setText(
                        YamlWriter(allowUnquotedStrings: true).convert(
                          _sessionRepository
                              .workingInterceptor
                              .responder
                              .context,
                        ),
                      );
                    },
                  ),
                ][_index],
              ),
              StreamBuilder(
                stream: _inputError.toStream(),
                builder: (_, _) => DaxyErrorWidget(error: _inputError.error),
              ),
              Divider(height: 0.0),
              _buildSaveButton(context),
            ],
          );
        },
      ),
    );
  }
}
