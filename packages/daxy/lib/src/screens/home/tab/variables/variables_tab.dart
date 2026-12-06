import 'dart:async';

import 'package:daxy/src/core/navigation/routes.dart';
import 'package:daxy/src/core/repository/repository_locator.dart';
import 'package:daxy/src/core/repository/variable_repository.dart';
import 'package:daxy/src/core/service/daxy_service.dart';
import 'package:daxy/src/core/theme/daxy_theme.dart';
import 'package:daxy/src/widgets/animated_action_button.dart';
import 'package:daxy/src/widgets/daxy_error_widget.dart';
import 'package:daxy/src/widgets/daxy_tab_bar.dart';
import 'package:daxy_common/daxy_common.dart';
import 'package:flutter_monaco/flutter_monaco.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:yaml_writer/yaml_writer.dart';
import 'package:yaon/yaon.dart';

/// The variables tab: a Monaco YAML editor for the user-editable standard
/// variables and a read-only view of the transient variables created by
/// interceptors.
class const VariablesTab({super.key}) extends StatefulWidget {
  @override
  State createState() => _VariablesTabState();
}

class _VariablesTabState() extends State<VariablesTab> {
  late final VariableRepository _repository;

  var _index = 0;

  @override
  void initState() {
    super.initState();
    final locator = context.read<RepositoryLocator>();
    _repository = locator.variableRepository;
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        StreamBuilder(
          stream: _repository.toStream(),
          builder: (context, _) => DaxyTabBar(
            onChanged: (index) => setState(() => _index = index),
            // One tab per VariableType (standard, then transient).
            tabs: [for (final type in VariableType.values) type.display],
          ),
        ),
        // Show only the editor for the selected variable type.
        Expanded(
          child: [
            for (final type in VariableType.values)
              _VariableEditor(
                key: ValueKey('variable_${type.name}'),
                type: type,
              ),
          ][_index],
        ),
      ],
    );
  }
}

class const _VariableEditor({
  super.key,

  /// Which variable collection this editor shows (standard or transient).
  required final VariableType type,
}) extends StatefulWidget {
  @override
  State createState() => _VariableEditorState();
}

class _VariableEditorState() extends State<_VariableEditor> {
  final _logger = Logger('_VariableEditorState');
  late final VariableRepository _repository;
  late final DaxyService _service;
  late final StreamSubscription _subscription;

  MonacoController? _controller;
  var _error = '';
  var _ready = false;
  var _value = '';

  @override
  void initState() {
    super.initState();

    _service = context.read<DaxyService>();
    final locator = context.read<RepositoryLocator>();
    _repository = locator.variableRepository;

    _subscription = _repository
        .toStream()
        .where((type) => type == widget.type)
        .listen((_) {
          _updateContent();
        });
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }

  String get error => _error;

  set error(String error) {
    _error = error;
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _updateContent() async {
    final controller = _controller;
    if (controller != null) {
      final doc = controller.document;
      final writer = YamlWriter(allowUnquotedStrings: true);

      late final Map<String, dynamic> vars;

      switch (widget.type) {
        case VariableType.standard:
          vars = _repository.standard;
          break;

        case VariableType.transient:
          vars = _repository.transient;
          break;
      }

      if (vars.isEmpty) {
        await doc.setText(
          '# No ${widget.type.display} variables have been set yet',
        );
      } else {
        await doc.setText(writer.convert(vars));
      }
    }
  }

  Widget _buildMonaco(BuildContext context) => MonacoEditor(
    backgroundColor: const Color(0xff1e1e1e),
    loadingBuilder: (_) =>
        SizedBox.expand(child: ColoredBox(color: Color(0xff1e1e1e))),
    onContentChanged: (value) => setState(() {
      _value = value;
    }),
    onReady: (controller) async {
      _controller = controller;
      await _updateContent();
      Timer(const Duration(milliseconds: 250), () {
        if (mounted) {
          setState(() => _ready = true);
        }
      });
    },
    options: EditorOptions(
      language: MonacoLanguage.yaml,
      // Transient variables come from interceptors, so they are read-only.
      readOnly: widget.type == VariableType.transient,
      theme: MonacoTheme.vsDark,
    ),
  );

  Widget _buildSaveButton(BuildContext context) {
    return SizedBox(
      height: 80.0,
      child: AnimatedActionButton(
        errorBuilder: (context) => ColoredBox(
          color: DaxyTheme.danger,
          child: Center(child: const Icon(Icons.cancel)),
        ),
        onPressed: () async {
          error = '';
          try {
            final vars = yaon.parse(_value);
            await _service.updateVariables(vars);
            error = '';
            return true;
          } catch (e, stack) {
            error = 'Error updating variables.\n$e';
            _logger.severe('Error updating variables!', e, stack);
            return false;
          }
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
    final controller = _controller;
    return Column(
      children: [
        Expanded(
          child: Stack(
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
          ),
        ),
        DaxyErrorWidget(error: _error),
        if (widget.type == VariableType.standard) ...[
          Divider(height: 0.0),
          _buildSaveButton(context),
        ],
      ],
    );
  }
}
