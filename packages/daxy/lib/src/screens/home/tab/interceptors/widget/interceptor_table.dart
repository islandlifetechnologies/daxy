import 'dart:async';

import 'package:daxy/src/core/repository/interceptor_repository.dart';
import 'package:daxy/src/core/repository/repository_locator.dart';
import 'package:daxy/src/core/repository/session_repository.dart';
import 'package:daxy/src/core/service/daxy_service.dart';
import 'package:daxy/src/core/theme/daxy_theme.dart';
import 'package:daxy_common/daxy_common.dart';
import 'package:flexible_table/flexible_table.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// A table listing every interceptor with an enabled toggle, filter, and delete.
///
/// Selecting a row makes it the working interceptor shown in the editor, and the
/// "Enabled" header checkbox toggles all interceptors at once.
class const InterceptorTable({super.key}) extends StatefulWidget {
  @override
  State createState() => _InterceptorTableState();
}

class _InterceptorTableState() extends State<InterceptorTable> {
  final _controller = FlexTableController();
  late final FlexFilterController _filterController = FlexFilterController(
    controller: _controller,
  );
  late final InterceptorRepository _interceptorRepository;
  late final DaxyService _service;
  late final SessionRepository _sessionRepository;
  final List<StreamSubscription> _subscriptions = [];

  var _allChecked = true;

  @override
  void initState() {
    super.initState();

    final locator = context.read<RepositoryLocator>();
    _service = context.read<DaxyService>();

    _interceptorRepository = locator.interceptorRepository;
    _sessionRepository = locator.sessionRepository;

    _subscriptions.add(
      _interceptorRepository.toStream().listen((interceptor) {
        _rebuildRows();
        if (mounted) {
          setState(() {});
        }
      }),
    );

    _rebuildRows();
  }

  @override
  void dispose() {
    _controller.dispose();
    for (final s in _subscriptions) {
      s.cancel();
    }

    super.dispose();
  }

  void _rebuildRows() {
    // Rebuild the table rows from the current interceptors so toggles, inserts,
    // and deletes reflect the repository state.
    final rows = <FlexTableRow>[];

    for (final interceptor in _interceptorRepository.sortedInterceptors) {
      rows.add(
        FlexTableRow(
          columns: <FlexTableCell>[
            FlexTableCell(
              value: interceptor.enabled.toString(),
              child: Center(
                child: Checkbox(
                  onChanged: (value) {
                    final i = interceptor.copyWith(enabled: value);

                    _service.updateInterceptor(i);
                  },
                  value: interceptor.enabled,
                ),
              ),
            ),
            FlexTableCell(value: interceptor.plugin),
            FlexTableCell(value: interceptor.interceptorName ?? ''),
            FlexTableCell(value: interceptor.uri.toString()),
            FlexTableCell(value: interceptor.on.name),
            FlexTableCell(
              value: 'actions',
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    icon: const Icon(
                      Icons.delete,
                      color: DaxyTheme.dangerLight,
                    ),
                    onPressed: () {
                      _service.deleteInterceptor(interceptor.id);
                      _interceptorRepository.remove(interceptor.id);
                    },
                    tooltip: 'Delete interceptor',
                  ),
                ],
              ),
            ),
          ],
          key: ValueKey(interceptor.id),
        ),
      );
    }
    _controller.setRows(rows);
  }

  @override
  Widget build(BuildContext context) {
    // Highlight the row for the interceptor currently being edited.
    final selectedId = _sessionRepository.workingInterceptor.id;
    final selectedRows = <int>[];
    selectedRows.add(
      _controller.rows.indexWhere(
        (r) => (r.key as ValueKey).value == selectedId,
      ),
    );

    return FlexTable(
      controller: _controller,
      dataBuilder: FlexStripeCellBuilder(
        selectedColor: DaxyTheme.accent.withValues(alpha: 0.3),
      ),
      dataStyle: DaxyTheme.monospace,
      headerBuilder: FlexFilterHeaderCellBuilder(
        controller: _filterController,
        icon: const Icon(Icons.filter_alt, color: Colors.white, size: 16.0),
      ),
      headerDividerBuilder: FlexDefaultHeaderDividerBuilder(),
      headerStyle: const TextStyle(
        color: DaxyTheme.textPrimary,
        fontWeight: FontWeight.bold,
      ),
      headers: <FlexTableCell>[
        FlexTableCell(
          value: 'Enabled',
          child: Row(
            children: [
              Checkbox(
                onChanged: (value) {
                  // The header checkbox toggles every interceptor's enabled state
                  // in a single pass.
                  _allChecked = !_allChecked;
                  setState(() {});

                  final interceptors = <String, ProxyInterceptor>{};
                  for (final interceptor
                      in _interceptorRepository.sortedInterceptors) {
                    interceptors[interceptor.id] = interceptor.copyWith(
                      enabled: _allChecked,
                    );
                  }
                },
                value: _allChecked,
              ),
              const Flexible(
                child: Text('Enabled', overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
        ),
        const FlexTableCell(value: 'Plugin'),
        const FlexTableCell(value: 'Name'),
        const FlexTableCell(value: 'URI'),
        const FlexTableCell(value: 'On'),
        const FlexTableCell(
          value: 'Actions',
          child: Center(child: Text('Actions')),
        ),
      ],
      initialColumnSizes: [
        0.075, // Enabled
        0.075, // Plugin
        0.15, // Name
        0.525, // URI
        0.075, // On
        0.1, // Actions
      ].map((f) => FlexTableColumnSize(flex: f)).toList(),
      onRowSelected: (index) {
        final key = _controller.rows[index].key;
        if (key is ValueKey) {
          final interceptor = _interceptorRepository.interceptors[key.value]!;
          _sessionRepository.workingInterceptor = interceptor;
          setState(() {});
        }
      },
      selectedRows: selectedRows,
    );
  }
}
