import 'package:collection/collection.dart';
import 'package:daxy/src/core/model/daxy_proxy_entry_container.dart';
import 'package:daxy/src/core/model/input_error.dart';
import 'package:daxy/src/core/repository/container_repository.dart';
import 'package:daxy/src/core/repository/repository_locator.dart';
import 'package:daxy/src/core/repository/session_repository.dart';
import 'package:daxy/src/core/service/daxy_service.dart';
import 'package:daxy/src/core/theme/daxy_theme.dart';
import 'package:daxy/src/screens/home/tab/interceptors/widget/interceptor_section.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yaml_writer/yaml_writer.dart';
import 'package:yaon/yaon.dart';

class InterceptorVariablesWidget extends StatefulWidget {
  const InterceptorVariablesWidget({super.key});

  @override
  State createState() => _InterceptorVariablesWidgetState();
}

class _InterceptorVariablesWidgetState extends State<InterceptorVariablesWidget>
    with SingleTickerProviderStateMixin {
  late final _animationController = AnimationController(
    duration: DaxyAnimation.standardDuration,
    vsync: this,
  );
  late final ContainerRepository _containerRepository;
  final _controller = TextEditingController();
  final _expressionController = TextEditingController();
  final _expressionFocusNode = FocusNode();
  final _focusNode = FocusNode();
  late final InputError _inputError;
  late final DaxyService _service;
  late final SessionRepository _sessionRepository;

  var _expression = '';

  DaxyProxyEntryContainer? get container {
    DaxyProxyEntryContainer? result;
    final id = _sessionRepository.selectedRequestId;

    if (id != null) {
      result = _containerRepository.containers.firstWhereOrNull(
        (c) => c.id == id,
      );
    }

    return result;
  }

  @override
  void initState() {
    super.initState();

    _inputError = context.read<InputError>();
    _service = context.read<DaxyService>();

    final locator = context.read<RepositoryLocator>();
    _containerRepository = locator.containerRepository;
    _sessionRepository = locator.sessionRepository;

    _controller.text = _sessionRepository.workingInterceptor.variables.isEmpty
        ? ''
        : YamlWriter(
            allowUnquotedStrings: true,
          ).write(_sessionRepository.workingInterceptor.variables);
    _controller.addListener(_textListener);

    void focusListener() {
      if (_focusNode.hasFocus || _expressionFocusNode.hasFocus) {
        _animationController.forward();
      } else {
        _animationController.reverse();
      }
    }

    _expressionFocusNode.addListener(focusListener);
    _focusNode.addListener(focusListener);
  }

  @override
  void dispose() {
    _controller.dispose();
    _expressionController.dispose();
    _expressionFocusNode.dispose();
    _focusNode.dispose();

    super.dispose();
  }

  void _textListener() async {
    final container = this.container;
    if (container != null) {
      final text = _controller.text;
      final cursor = _controller.selection.start;

      var expStart = -1;
      for (var i = cursor - 2; i > 0; i--) {
        final ch = text.substring(i, i + 2);
        if (text.substring(i, i + 1) == '\n') {
          break;
        }
        if (ch == r'${') {
          expStart = i;
          break;
        }
      }

      var expEnd = -1;
      if (expStart >= 0) {
        for (var i = cursor; i < text.length; i++) {
          final ch = text.substring(i, i + 1);
          if (ch == '\n') {
            expEnd = i;
            break;
          }
        }

        if (expEnd > expStart) {
          final expression = text.substring(expStart, expEnd).trim();
          _expression = expression;

          if (mounted) {
            setState(() {});
          }

          final result = await _service.evaluateExpression(
            container: container,
            expression: expression,
          );

          _expressionController.text = result?.toString() ?? '<null>';

          return;
        }
      }
      _expression = '<no expression>';
      _expressionController.text = '<no expression>';
      if (mounted) {
        setState(() {});
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final container = _sessionRepository.selectedRequestId;
    return InterceptorSection(
      title: 'Variables',
      children: [
        TextFormField(
          controller: _controller,
          decoration: const InputDecoration(
            hintText:
                'Variables to set by the interceptor.  Enter as YAML with one '
                'variable per line.  Example:'
                '\n\n'
                'firstName: \${responseBody.user.firstName}'
                '\n'
                'lastName: \${responseBody.user.lastName}'
                '\n'
                'email: \${responseBody.user.email}',
          ),
          focusNode: _focusNode,
          maxLines: 5,
          onChanged: (value) {
            try {
              final variables = <String, dynamic>{};
              variables.addAll(yaon.parse(value.trim().isEmpty ? '{}' : value));
              _inputError.error = '';
              _sessionRepository.workingInterceptor = _sessionRepository
                  .workingInterceptor
                  .copyWith(variables: variables);
            } catch (e) {
              _inputError.error = 'Error parsing variables: $e';
            }
          },
        ),
        StreamBuilder(
          stream: _sessionRepository.toStream(),
          builder: (_, _) => container == null
              ? SizedBox.shrink()
              : SizeTransition(
                  sizeFactor: _animationController,
                  child: Padding(
                    padding: const EdgeInsets.only(top: DaxyPadding.md),
                    child: TextFormField(
                      controller: _expressionController,
                      decoration: InputDecoration(label: Text(_expression)),
                      focusNode: _expressionFocusNode,
                      maxLines: 3,
                      readOnly: true,
                      style: DaxyTheme.monospace.copyWith(
                        color: DaxyTheme.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}
