import 'package:daxy/src/core/model/daxy_proxy_entry_container.dart';
import 'package:daxy/src/core/model/tabs.dart';
import 'package:daxy/src/core/repository/interceptor_repository.dart';
import 'package:daxy/src/core/repository/repository_locator.dart';
import 'package:daxy/src/core/repository/session_repository.dart';
import 'package:daxy/src/core/service/daxy_service.dart';
import 'package:daxy/src/core/theme/daxy_theme.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class OverviewSubTab extends StatefulWidget {
  const OverviewSubTab({required this.container, super.key});

  final DaxyProxyEntryContainer container;

  @override
  State createState() => _OverviewSubTabState();
}

class _OverviewSubTabState extends State<OverviewSubTab>
    with AutomaticKeepAliveClientMixin {
  late final InterceptorRepository _interceptorRepository;
  late final DaxyService _service;
  late final SessionRepository _sessionRepository;

  var _loadingInterceptorResults = false;

  bool get loadingInterceptorResults => _loadingInterceptorResults;
  set loadingInterceptorResults(bool loadingInterceptorResults) {
    _loadingInterceptorResults = loadingInterceptorResults;
    if (mounted) {
      setState(() {});
    }
  }

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();

    _service = context.read<DaxyService>();
    final locator = context.read<RepositoryLocator>();
    _interceptorRepository = locator.interceptorRepository;
    _sessionRepository = locator.sessionRepository;
  }

  Widget _buildInterceptors(BuildContext context) {
    loadingInterceptorResults = true;
    final monospace = DaxyTheme.monospace;
    final titleStyle = Theme.of(context).textTheme.headlineMedium!;
    final interceptorId = widget.container.interceptor;

    final future = _service.testInterceptors(container: widget.container);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(title: Text('Interceptor Evaluation', style: titleStyle)),
        FutureBuilder(
          future: future,
          builder: (context, snapshot) {
            final children = <Widget>[];

            final response = snapshot.data;
            final error = snapshot.error;
            if (error != null) {
              children.add(
                ListTile(
                  subtitle: Text(error.toString()),
                  title: Text('Error'),
                ),
              );
            } else if (response == null) {
              children.add(
                SizedBox(
                  height: 80.0,
                  child: Center(child: CircularProgressIndicator()),
                ),
              );
            } else {
              final sorted = _interceptorRepository.sortedInterceptors;

              for (final interceptor in sorted) {
                final display = interceptor.display;
                final reason = response.results.containsKey(interceptor.id)
                    ? response.results[interceptor.id]
                    : '<interceptor not on server>';

                children.add(
                  ListTile(
                    leading: Tooltip(
                      message: interceptor.id == interceptorId
                          ? 'Intercepted'
                          : reason == null
                          ? 'Matches; not intercepted'
                          : 'No match',
                      child: Icon(
                        interceptor.id == interceptorId
                            ? Icons.check_circle
                            : reason == null
                            ? Icons.warning
                            : Icons.cancel,
                        color: interceptor.id == interceptorId
                            ? DaxyTheme.secondary
                            : reason == null
                            ? Colors.yellow
                            : DaxyTheme.danger,
                      ),
                    ),
                    onTap: () {
                      _sessionRepository.workingInterceptor = interceptor;
                      _sessionRepository.selectedTabIndex =
                          Tabs.interceptors.index;
                    },
                    subtitle: reason == null
                        ? null
                        : SelectableText(
                            reason,
                            style: monospace.copyWith(
                              color: DaxyTheme.textSecondary,
                            ),
                          ),
                    title: Text(display),
                  ),
                );
              }
            }

            return Column(children: children);
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    return ListView(
      padding: const EdgeInsets.all(DaxyPadding.lg),
      children: [
        TextFormField(
          decoration: InputDecoration(label: Text('URI')),
          initialValue: widget.container.request.uri.toString(),
          readOnly: true,
        ),
        SizedBox(height: DaxyPadding.lg),
        Row(
          children: [
            Padding(
              padding: const EdgeInsets.only(right: DaxyPadding.md),
              child: TextFormField(
                decoration: InputDecoration(label: Text('Status')),
                initialValue: widget.container.status ?? 'RUNNING',
                readOnly: true,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: DaxyPadding.md),
              child: TextFormField(
                decoration: InputDecoration(label: Text('Method')),
                initialValue: widget.container.method,
                readOnly: true,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: DaxyPadding.md),
              child: TextFormField(
                decoration: InputDecoration(label: Text('Duration')),
                initialValue: widget.container.display.duration,
                readOnly: true,
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: DaxyPadding.md),
              child: TextFormField(
                decoration: InputDecoration(label: Text('Size')),
                initialValue: widget.container.display.size,
                readOnly: true,
              ),
            ),
          ].map((e) => Flexible(child: e)).toList(),
        ),
        const Divider(),
        _buildInterceptors(context),
      ],
    );
  }
}
