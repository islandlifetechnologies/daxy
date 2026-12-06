import 'package:daxy/src/core/model/input_error.dart';
import 'package:daxy/src/core/repository/repository_locator.dart';
import 'package:daxy/src/core/repository/session_repository.dart';
import 'package:daxy/src/core/theme/daxy_theme.dart';
import 'package:daxy/src/screens/home/tab/interceptors/widget/interceptor_condition_widget.dart';
import 'package:daxy/src/screens/home/tab/interceptors/widget/interceptor_section.dart';
import 'package:daxy/src/screens/home/tab/interceptors/widget/interceptor_variables_widget.dart';
import 'package:daxy_common/daxy_common.dart';
import 'package:flutter_typeahead/flutter_typeahead.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// The editor for the interceptor that is currently being worked on.
///
/// Renders the "Core" (URI, plugin, when-to-intercept, override, delay),
/// "Conditions", and "Variables" sections, mutating
/// `SessionRepository.workingInterceptor` as the fields change.
class const InterceptorSubTab({super.key}) extends StatefulWidget {
  @override
  State createState() => _InterceptorSubTabState();
}

class _InterceptorSubTabState() extends State<InterceptorSubTab> {
  late final InputError _inputError;
  final _interceptOnController = TextEditingController();
  final _overrideController = TextEditingController();
  late final SessionRepository _sessionRepository;

  var _delay = Duration.zero;
  var _on = ProxyOnType.request;

  @override
  void initState() {
    super.initState();

    _inputError = context.read<InputError>();

    final locator = context.read<RepositoryLocator>();
    _sessionRepository = locator.sessionRepository;

    // Seed the local editor state from the working interceptor so the fields
    // reflect what is currently being edited.
    _delay = _sessionRepository.workingInterceptor.responder.delay;
    _interceptOnController.text =
        _sessionRepository.workingInterceptor.on.display;
    _overrideController.text = _on.display;
  }

  @override
  void dispose() {
    _interceptOnController.dispose();
    _overrideController.dispose();
    super.dispose();
  }

  /// Builds the "Conditions" section.  A trailing blank condition is appended so
  /// the user can add a new one; editing/deleting a condition rewrites the
  /// working interceptor's condition list.
  Widget _buildConditionsSection(BuildContext context) {
    final emptyCondition = InterceptorCondition.empty();
    final conditions = [
      ..._sessionRepository.workingInterceptor.conditions,
      emptyCondition,
    ];
    return InterceptorSection(
      title: 'Conditions',
      children: [
        for (final (index, condition) in conditions.indexed) ...[
          InterceptorConditionWidget(
            condition: condition,
            onChanged: (value) {
              final conditions =
                  _sessionRepository.workingInterceptor.conditions;
              if (index < conditions.length) {
                conditions.removeAt(index);
              }
              conditions.insert(index, value);

              _sessionRepository.workingInterceptor = _sessionRepository
                  .workingInterceptor
                  .copyWith(conditions: conditions);
            },
            onDelete: index == conditions.length - 1
                ? null
                : () {
                    final conditions =
                        _sessionRepository.workingInterceptor.conditions;
                    conditions.removeAt(index);

                    _sessionRepository.workingInterceptor = _sessionRepository
                        .workingInterceptor
                        .copyWith(
                          conditions: conditions.where((c) => c.valid).toList(),
                        );
                  },
          ),
          const SizedBox(height: DaxyPadding.lg),
        ],
      ],
    );
  }

  /// Builds the "Core" section: URI, plugin, when-to-intercept, override, and
  /// delay fields.
  Widget _buildCoreSection(BuildContext context) {
    return InterceptorSection(
      title: 'Core',
      children: [
        TextFormField(
          autovalidateMode: AutovalidateMode.always,
          decoration: const InputDecoration(label: Text('URI')),
          initialValue: _sessionRepository.workingInterceptor.uri,
          onChanged: (value) {
            _sessionRepository.workingInterceptor = _sessionRepository
                .workingInterceptor
                .copyWith(uri: value);
          },
          validator: (value) =>
              value == null || value.isEmpty ? 'URI is required' : null,
        ),
        const SizedBox(height: DaxyPadding.lg),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisAlignment: MainAxisAlignment.start,
          mainAxisSize: MainAxisSize.max,
          children: [
            SizedBox(
              width: 200.0,
              child: TypeAheadField<String>(
                controller: _interceptOnController,
                onSelected: (value) {
                  _sessionRepository.workingInterceptor = _sessionRepository
                      .workingInterceptor
                      .copyWith(on: ProxyOnType.lookup(value));
                  _interceptOnController.text = value;
                },
                suggestionsCallback: (search) =>
                    Future.value(['Request', 'Response']),
                builder: (context, controller, focusNode) {
                  return TextField(
                    controller: controller,
                    decoration: InputDecoration(labelText: 'Intercept on'),
                    focusNode: focusNode,
                  );
                },
                itemBuilder: (context, value) {
                  return ListTile(title: Text(value));
                },
              ),
            ),
            const SizedBox(width: DaxyPadding.lg),
            SizedBox(
              width: 200.0,
              child: TextFormField(
                decoration: InputDecoration(
                  hintText: 'Plugin RegExp / exp',
                  label: Text('Plugin'),
                ),
                initialValue: _sessionRepository.workingInterceptor.plugin,
                onChanged: (value) {
                  if (value.isNotEmpty) {
                    _sessionRepository.workingInterceptor = _sessionRepository
                        .workingInterceptor
                        .copyWith(plugin: value);
                  }
                },
                validator: (value) =>
                    value?.isNotEmpty == true ? null : 'Plugin is required',
              ),
            ),
            const SizedBox(width: DaxyPadding.lg),
            Expanded(
              child: TextFormField(
                decoration: const InputDecoration(
                  label: Text('Interceptor Name'),
                ),
                initialValue:
                    _sessionRepository.workingInterceptor.interceptorName,
                onChanged: (value) =>
                    _sessionRepository.workingInterceptor = _sessionRepository
                        .workingInterceptor
                        .copyWith(interceptorName: value),
              ),
            ),
          ],
        ),
        const SizedBox(height: DaxyPadding.lg),
        TextFormField(
          decoration: const InputDecoration(label: Text('Description')),
          initialValue: _sessionRepository.workingInterceptor.description,
          maxLines: 2,
          onChanged: (value) {
            _sessionRepository.workingInterceptor = _sessionRepository
                .workingInterceptor
                .copyWith(description: value);
          },
          validator: (value) =>
              value == null || value.isEmpty ? 'URI is required' : null,
        ),
      ],
    );
  }

  /// Builds the "Responder" section: which phase the responder applies to
  /// (override) and any artificial delay to inject before responding.
  Widget _buildResponderSection(BuildContext context) {
    return InterceptorSection(
      title: 'Responder',
      children: [
        SizedBox(
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.max,
                children: [
                  Expanded(
                    child: TypeAheadField<String>(
                      controller: _overrideController,
                      onSelected: (value) {
                        _on = ProxyOnType.lookup(value);
                        _overrideController.text = value;
                        _sessionRepository.workingInterceptor =
                            _sessionRepository.workingInterceptor.copyWith(
                              responder: _sessionRepository
                                  .workingInterceptor
                                  .responder
                                  .copyWith(respondTo: _on),
                            );
                      },
                      suggestionsCallback: (search) => Future.value([
                        ProxyOnType.request.display,
                        ProxyOnType.response.display,
                      ]),
                      builder: (context, controller, focusNode) {
                        return TextField(
                          controller: controller,
                          decoration: InputDecoration(labelText: 'Override'),
                          focusNode: focusNode,
                        );
                      },
                      itemBuilder: (context, value) {
                        return ListTile(title: Text(value));
                      },
                    ),
                  ),
                  const SizedBox(width: DaxyPadding.lg),
                  Expanded(
                    child: TextFormField(
                      decoration: const InputDecoration(
                        label: Text('Delay (ms)'),
                      ),
                      initialValue: _delay.inMilliseconds.toString(),
                      onChanged: (value) {
                        value = value.trim();
                        try {
                          _delay = Duration(
                            milliseconds: int.parse(
                              value.isEmpty ? '0' : value,
                            ),
                          );

                          if (_delay.inMilliseconds < 0) {
                            _inputError.error = 'Delay cannot be negative';
                          } else {
                            _inputError.error = '';
                            _sessionRepository.workingInterceptor =
                                _sessionRepository.workingInterceptor.copyWith(
                                  responder: _sessionRepository
                                      .workingInterceptor
                                      .responder
                                      .copyWith(delay: _delay),
                                );
                          }
                        } catch (_) {
                          _inputError.error = 'Delay must be an integer';
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: DaxyPadding.lg),
              const Text(
                'Context',
                style: TextStyle(
                  fontSize: DaxyPadding.lg,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // Stack the Core, Conditions, Responder, and Variables sections vertically.
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: DaxyPadding.lg),
        child: Column(
          children: [
            SizedBox(height: DaxyPadding.lg),
            _buildCoreSection(context),
            const SizedBox(height: DaxyPadding.xl),
            _buildConditionsSection(context),
            const SizedBox(height: DaxyPadding.xl),
            _buildResponderSection(context),
            const SizedBox(height: DaxyPadding.xl),
            InterceptorVariablesWidget(),
            const SizedBox(height: 40.0),
          ],
        ),
      ),
    );
  }
}
