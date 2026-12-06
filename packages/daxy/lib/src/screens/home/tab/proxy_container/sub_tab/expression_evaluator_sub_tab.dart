import 'dart:convert';

import 'package:async/async.dart';
import 'package:daxy/src/core/model/daxy_proxy_entry_container.dart';
import 'package:daxy/src/core/repository/repository_locator.dart';
import 'package:daxy/src/core/repository/variable_repository.dart';
import 'package:daxy/src/core/service/daxy_service.dart';
import 'package:daxy/src/core/theme/daxy_theme.dart';
import 'package:daxy/src/widgets/context_widget.dart';
import 'package:flutter_monaco/flutter_monaco.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// An interactive `${...}` expression tester for a selected proxied entry.
///
/// As the user types an expression it is evaluated against the container's
/// request/response context via [DaxyService.evaluateExpression], and the result
/// is shown in a read-only JSON view.
class const ProxiedExpressionEvaluator({
  /// The proxied request/response the expression is evaluated against.
  required final DaxyProxyEntryContainer container,
  super.key,
}) extends StatefulWidget {
  @override
  State createState() => _ProxiedExpressionEvaluatorState();
}

class _ProxiedExpressionEvaluatorState()
    extends State<ProxiedExpressionEvaluator> {
  final _controller = TextEditingController();
  late final DaxyService _service;
  late final VariableRepository _variableRepository;

  MonacoController? _contextController;

  @override
  void initState() {
    super.initState();

    _service = context.read<DaxyService>();
    final locator = context.read<RepositoryLocator>();

    _variableRepository = locator.variableRepository;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _evaluateExpression(String expression) async {
    var evaluated = '<no expression>';
    try {
      final result = await _service.evaluateExpression(
        container: widget.container,
        expression: expression,
      );

      // Render the result for display: bytes as base64, structured values as
      // pretty JSON, everything else as its string form.
      if (result is List<int>) {
        evaluated = base64Encode(result);
      } else {
        try {
          evaluated = const JsonEncoder.withIndent('  ').convert(result);
        } catch (_) {
          evaluated = result?.toString() ?? 'null';
        }
      }
    } catch (e) {
      evaluated = '<Error: $e>';
    }

    final controller = _contextController;
    if (controller != null) {
      await controller.document.setText(evaluated);
    }
  }

  // List<String> _generateSuggestions(String value) {
  //   value = value.trim();
  //   const baseResults = [
  //     'method',
  //     'request',
  //     'request.headers',
  //     'requestBody',
  //     'response',
  //     'response.headers',
  //     'response.status',
  //     'responseBody',
  //     'uri',
  //     'vars',
  //   ];
  //   final result = <String>[];

  //   if (value.isEmpty) {
  //     result.addAll(baseResults);
  //   } else {
  //     final context = widget.container.getContext(
  //       _variableRepository.variables,
  //     );
  //     final evaluated = Template(
  //       value: '\${$value}',
  //     ).evaluate(context: context);

  //     if (evaluated is Map) {
  //       result.add(value);
  //       final keys = evaluated.keys;
  //       for (final key in keys) {
  //         result.add('$value.$key');
  //       }
  //     } else if (evaluated is List && evaluated.isNotEmpty) {
  //       result.add(value);
  //       final limit = min(evaluated.length, 5);
  //       for (var i = 0; i < limit; i++) {
  //         result.add('$value[$i]');
  //       }
  //     } else {
  //       result.addAll(
  //         baseResults.where(
  //           (r) => r.toLowerCase().contains(value.toLowerCase()),
  //         ),
  //       );
  //     }
  //   }

  //   return result;
  // }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: StreamGroup.merge([
        widget.container.toStream(),
        _variableRepository.toStream(),
      ]),
      builder: (context, _) {
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(DaxyPadding.lg),
              child: Row(
                children: [
                  Text(
                    r'${',
                    style: DaxyTheme.monospace.copyWith(fontSize: 20),
                  ),
                  Expanded(
                    child: Stack(
                      children: [
                        TextFormField(
                          controller: _controller,
                          decoration: const InputDecoration(
                            label: Text('Expression Tester'),
                          ),
                          onChanged: (value) =>
                              _evaluateExpression('\${$value}'),
                        ),
                        Positioned(
                          bottom: 0,
                          right: DaxyPadding.sm,
                          top: 0,
                          child: Center(
                            child: IconButton(
                              icon: Icon(
                                Icons.clear,
                                color: DaxyTheme.dangerLight,
                              ),
                              onPressed: () {
                                _controller.text = '';
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(r'}', style: DaxyTheme.monospace.copyWith(fontSize: 20)),
                ],
              ),
            ),
            Expanded(
              child: ContextWidget(
                language: MonacoLanguage.json,
                onReady: (controller) {
                  _contextController = controller;
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
