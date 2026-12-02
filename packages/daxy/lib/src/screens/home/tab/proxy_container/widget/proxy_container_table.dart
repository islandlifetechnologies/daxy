import 'dart:async';

import 'package:daxy/src/core/model/tabs.dart';
import 'package:daxy/src/core/repository/container_repository.dart';
import 'package:daxy/src/core/repository/ignore_repository.dart';
import 'package:daxy/src/core/repository/repository_locator.dart';
import 'package:daxy/src/core/repository/session_repository.dart';
import 'package:daxy/src/core/service/daxy_service.dart';
import 'package:daxy/src/core/theme/daxy_theme.dart';
import 'package:daxy_common/daxy_common.dart';
import 'package:flexible_table/flexible_table.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// A table of the live proxied request/response sessions.
///
/// Rows are rebuilt whenever the container repository changes, auto-scroll to the
/// newest entry, and highlight anything that was intercepted.  Selecting a row
/// makes it the session shown in the sub-tabs.
class const ProxyContainerTable({super.key}) extends StatefulWidget {
  @override
  State createState() => _ProxyContainerTableState();
}

class _ProxyContainerTableState() extends State<ProxyContainerTable> {
  late final ContainerRepository _containerRepository;
  final _controller = FlexTableController();
  late final IgnoreRepository _ignoreRepository;
  final _scrollController = ScrollController();
  late final DaxyService _service;
  late final SessionRepository _sessionRepository;
  late final _sortController = FlexSortController(controller: _controller);
  final List<StreamSubscription> _subscriptions = [];

  @override
  void initState() {
    super.initState();

    _service = context.read<DaxyService>();
    final locator = context.read<RepositoryLocator>();

    _containerRepository = locator.containerRepository;
    _ignoreRepository = locator.ignoreRepository;
    _sessionRepository = locator.sessionRepository;

    _subscriptions.add(
      _containerRepository.toStream().listen((_) {
        _rebuildRows();
        // If the user is already near the bottom, keep following the newest
        // entries as they stream in.
        SchedulerBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            final maxExtant = _scrollController.position.maxScrollExtent;

            final offset = _scrollController.offset;
            if (maxExtant - offset < 120.0) {
              _scrollController.jumpTo(maxExtant);
            }
          }
        });
      }),
    );

    _rebuildRows();
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    _sortController.dispose();
    for (final s in _subscriptions) {
      s.cancel();
    }

    super.dispose();
  }

  void _rebuildRows() {
    final rows = <FlexTableRow>[];
    const interceptedStyle = TextStyle(color: DaxyTheme.accentCyan);

    for (final container in _containerRepository.containers) {
      // A Builder gives each cell its own context so it can look up providers.
      Widget builder({required Widget child}) => Builder(builder: (_) => child);
      rows.add(
        FlexTableRow(
          columns: [
            FlexTableCell(
              value: container.intercepted.toString(),
              child: StreamBuilder(
                stream: container.toStream(),
                builder: (context, _) => Center(
                  child: container.intercepted
                      ? Icon(
                          Icons.check_circle,
                          color: DaxyTheme.accentCyan,
                          size: 14.0,
                        )
                      : SizedBox.shrink(),
                ),
              ),
            ),
            FlexTableCell(
              value: container.plugin,
              child: StreamBuilder(
                stream: container.toStream(),
                builder: (context, _) => Text(
                  container.plugin,
                  style: container.intercepted ? interceptedStyle : null,
                ),
              ),
            ),
            FlexTableCell(
              value: container.display.status,
              child: StreamBuilder(
                stream: container.toStream(),
                builder: (context, _) => Text(
                  container.display.status,
                  style: container.intercepted ? interceptedStyle : null,
                ),
              ),
            ),
            FlexTableCell(
              value: container.display.method,
              child: StreamBuilder(
                stream: container.toStream(),
                builder: (context, _) => Text(
                  container.display.method,
                  style: container.intercepted ? interceptedStyle : null,
                ),
              ),
            ),
            FlexTableCell(
              value: container.display.uri,
              child: StreamBuilder(
                stream: container.toStream(),
                builder: (context, _) => Text(
                  container.display.uri,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: container.intercepted ? interceptedStyle : null,
                ),
              ),
            ),
            FlexTableCell(
              value: container.display.start,
              child: Align(
                alignment: Alignment.centerRight,
                child: StreamBuilder(
                  stream: container.toStream(),
                  builder: (context, _) => Text(
                    container.display.start,
                    style: container.intercepted ? interceptedStyle : null,
                  ),
                ),
              ),
            ),
            FlexTableCell(
              value: container.display.duration,
              child: Align(
                alignment: Alignment.centerRight,
                child: StreamBuilder(
                  stream: container.toStream(),
                  builder: (context, _) => Text(
                    container.display.duration,
                    style: container.intercepted ? interceptedStyle : null,
                  ),
                ),
              ),
            ),
            FlexTableCell(
              value: container.display.size,
              child: Align(
                alignment: Alignment.centerRight,
                child: StreamBuilder(
                  stream: container.toStream(),
                  builder: (context, _) => Text(
                    container.display.size,
                    style: container.intercepted ? interceptedStyle : null,
                  ),
                ),
              ),
            ),
            FlexTableCell(
              value: 'actions',
              child: builder(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.add, color: DaxyTheme.accentCyan),
                      iconSize: 18.0,
                      onPressed: () {
                        _sessionRepository.workingInterceptor =
                            ProxyInterceptor(
                              conditions: [
                                InterceptorCondition(
                                  contextPath: 'method',
                                  criteria: container.method,
                                ),
                              ],
                              on: ProxyOnType.request,
                              plugin: container.plugin,
                              responder: InterceptorResponder(
                                context:
                                    container.response?.context ??
                                    container.request.context,
                                respondTo: container.response == null
                                    ? ProxyOnType.request
                                    : ProxyOnType.response,
                              ),
                              uri: container.uri.toString(),
                              variables: {},
                            );
                        _sessionRepository.selectedRequestId = container.id;
                        _sessionRepository.selectedTabIndex =
                            Tabs.interceptors.index;
                      },
                      tooltip: 'Create Interceptor',
                      visualDensity: VisualDensity.compact,
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.visibility_off,
                        color: DaxyTheme.textSecondary,
                      ),
                      iconSize: 18.0,
                      onPressed: () {
                        final uri = container.uri.toString();
                        if (_ignoreRepository.addPattern(uri)) {
                          _service.updateIgnores(_ignoreRepository.patterns);
                        }
                        final removedIds = _containerRepository
                            .removeIgnored();
                        if (removedIds.contains(
                          _sessionRepository.selectedRequestId,
                        )) {
                          _sessionRepository.selectedRequestId = null;
                          setState(() {});
                        }
                      },
                      tooltip: 'Ignore',
                      visualDensity: VisualDensity.compact,
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.delete,
                        color: DaxyTheme.dangerLight,
                      ),
                      iconSize: 18.0,
                      onPressed: () {
                        _containerRepository.remove(container.id);
                        if (container.id ==
                            _sessionRepository.selectedRequestId) {
                          _sessionRepository.selectedRequestId = null;
                          setState(() {});
                        }
                      },
                      tooltip: 'Delete',
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ),
            ),
          ],
          key: ValueKey(container.id),
        ),
      );
    }

    _controller.setRows(rows);
  }

  @override
  Widget build(BuildContext context) {
    const columns = [
      FlexTableCell(value: ''),
      FlexTableCell(value: 'Plugin'),
      FlexTableCell(value: 'Status'),
      FlexTableCell(value: 'Method'),
      FlexTableCell(value: 'URI'),
      FlexTableCell(
        value: 'Start',
        child: Align(
          alignment: Alignment.centerRight,
          child: Text('Start', maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ),
      FlexTableCell(
        value: 'Duration',
        child: Align(
          alignment: Alignment.centerRight,
          child: Text('Duration', maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ),
      FlexTableCell(
        value: 'Size',
        child: Align(
          alignment: Alignment.centerRight,
          child: Text('Size', maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ),
      FlexTableCell(
        value: 'Actions',
        child: Center(
          child: Text('Actions', maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ),
    ];

    return StreamBuilder(
      stream: _sessionRepository.toStream(),
      builder: (context, asyncSnapshot) {
        return FlexTable(
          controller: _controller,
          dataBuilder: FlexStripeCellBuilder(
            selectedColor: DaxyTheme.accent.withValues(alpha: 0.3),
          ),
          dataStyle: DaxyTheme.monospace.copyWith(fontSize: 12),
          headerBuilder: FlexSortHeaderCellBuilder(
            ascendingIcon: const Icon(
              Icons.arrow_downward,
              color: Colors.white,
              size: 16.0,
            ),
            controller: _sortController,
            descendingIcon: const Icon(
              Icons.arrow_upward,
              color: Colors.white,
              size: 16.0,
            ),
          ),
          headerStyle: const TextStyle(
            color: DaxyTheme.textPrimary,
            fontWeight: FontWeight.bold,
          ),
          headers: columns,
          initialColumnSizes: [
            FlexTableColumnSize(size: 48.0),
            ...[
              0.075, // Plugin
              0.075, // Status
              0.065, // Method
              0.475, // URI
              0.1, // Start
              0.1, // Duration
              0.1, // Size
              0.1, // Actions
            ].map((f) => FlexTableColumnSize(flex: f)),
          ],
          onRowSelected: (index) {
            final key = _controller.rows[index].key;
            if (key is ValueKey) {
              _sessionRepository.selectedRequestId = key.value;
              setState(() {});
            }
          },
          scrollController: _scrollController,
          selectedRows: [
            _controller.rows.indexWhere(
              (r) =>
                  (r.key as ValueKey).value ==
                  _sessionRepository.selectedRequestId,
            ),
          ],
        );
      },
    );
  }
}
