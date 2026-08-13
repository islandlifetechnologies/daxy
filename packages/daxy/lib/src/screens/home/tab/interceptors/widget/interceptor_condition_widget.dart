import 'package:collection/collection.dart';
import 'package:daxy/src/core/model/daxy_proxy_entry_container.dart';
import 'package:daxy/src/core/repository/container_repository.dart';
import 'package:daxy/src/core/repository/repository_locator.dart';
import 'package:daxy/src/core/repository/session_repository.dart';
import 'package:daxy/src/core/service/daxy_service.dart';
import 'package:daxy/src/core/theme/daxy_theme.dart';
import 'package:daxy_common/daxy_common.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class InterceptorConditionWidget extends StatefulWidget {
  InterceptorConditionWidget({
    required this.condition,
    required this.onChanged,
    required this.onDelete,
  }) : super(key: ValueKey(condition.id));

  final InterceptorCondition condition;

  final ValueChanged<InterceptorCondition> onChanged;
  final VoidCallback? onDelete;

  @override
  State createState() => _InterceptorConditionState();
}

class _InterceptorConditionState extends State<InterceptorConditionWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animationController;
  late final ContainerRepository _containerRepository;
  final _contextPathController = TextEditingController();
  final _expressionController = TextEditingController();
  late final DaxyService _service;
  late final SessionRepository _sessionRepository;
  final _expressionFocusNode = FocusNode();
  final _focusNode = FocusNode();
  String? _contextPath;
  String? _criteria;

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

    _animationController = AnimationController(
      duration: DaxyAnimation.standardDuration,
      vsync: this,
    );
    _service = context.read<DaxyService>();
    final locator = context.read<RepositoryLocator>();
    _containerRepository = locator.containerRepository;
    _sessionRepository = locator.sessionRepository;

    _contextPath = widget.condition.contextPath;
    _contextPathController.text = _contextPath ?? '';
    _contextPathController.text = _contextPath ?? '';
    _criteria = widget.condition.criteria;

    void focusListener() {
      if (_focusNode.hasFocus || _expressionFocusNode.hasFocus) {
        _animationController.forward();
        _update();
      } else {
        _animationController.reverse();
      }
    }

    _expressionFocusNode.addListener(focusListener);
    _focusNode.addListener(focusListener);
  }

  @override
  void dispose() {
    _animationController.dispose();
    _contextPathController.dispose();
    _expressionController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _update() async {
    final contextPath = _contextPath?.trim();
    final criteria = _criteria?.trim();
    if (contextPath != null &&
        contextPath.isNotEmpty &&
        criteria != null &&
        criteria.isNotEmpty) {
      widget.onChanged(
        InterceptorCondition(
          contextPath: contextPath,
          criteria: criteria,
          id: widget.condition.id,
        ),
      );
    }

    final c = container;
    if (c != null) {
      if (contextPath == null || contextPath.isEmpty) {
        _expressionController.text = '<no context path>';
      } else {
        final result = await _service.evaluateExpression(
          container: c,
          expression: '\${$contextPath}',
        );

        _expressionController.text = result?.toString() ?? '<null>';
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: TextField(
                controller: _contextPathController,
                decoration: InputDecoration(labelText: 'Context path'),
                focusNode: _focusNode,
                onChanged: (value) {
                  _contextPath = value;
                  _update();
                },
              ),
            ),
            const SizedBox(width: DaxyPadding.lg),
            Expanded(
              child: TextFormField(
                autovalidateMode: AutovalidateMode.always,
                decoration: const InputDecoration(
                  hintText: 'RegExp or Expression to match against',
                  label: Text('Value'),
                ),
                initialValue: widget.condition.criteria,
                maxLines: 1,
                onChanged: (value) {
                  _criteria = value;
                  _update();
                },
              ),
            ),
            const SizedBox(width: DaxyPadding.lg),
            if (widget.onDelete != null)
              IconButton(
                icon: const Icon(Icons.delete, color: DaxyTheme.dangerLight),
                onPressed: widget.onDelete,
                tooltip: 'Delete criteria',
              )
            else
              SizedBox(width: 40.0),
          ],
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
                      decoration: InputDecoration(
                        label: Text('Context Path Value'),
                      ),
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
