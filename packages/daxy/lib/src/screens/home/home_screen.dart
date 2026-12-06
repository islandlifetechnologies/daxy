import 'package:async/async.dart';
import 'package:daxy/src/core/model/tabs.dart';
import 'package:daxy/src/core/repository/container_repository.dart';
import 'package:daxy/src/core/repository/ignore_repository.dart';
import 'package:daxy/src/core/repository/interceptor_repository.dart';
import 'package:daxy/src/core/repository/repository_locator.dart';
import 'package:daxy/src/core/repository/session_repository.dart';
import 'package:daxy/src/core/repository/variable_repository.dart';
import 'package:daxy/src/core/service/daxy_service.dart';
import 'package:daxy/src/screens/home/tab/interceptors/interceptor_tab.dart';
import 'package:daxy/src/screens/home/tab/proxy_container/proxy_container_tab.dart';
import 'package:daxy/src/screens/home/tab/proxy_container/widget/ignore_list_dialog.dart';
import 'package:daxy/src/screens/home/tab/variables/variables_tab.dart';
import 'package:daxy/src/widgets/daxy_tab_bar.dart';
import 'package:daxy/src/widgets/not_connected_bar.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// The top-level screen of the Daxy GUI.
///
/// Hosts the main [DaxyTabBar] switching between the three primary areas of the
/// application (proxied request/response containers, interceptors, and
/// variables) and the body that renders the active tab below it.  The screen
/// listens to the session and service repositories so that connection state and
/// the list of available tabs stay in sync with the server.
class const HomeScreen({
  super.key,

  /// The index of the tab to show initially, see [Tabs].
  final int tabIndex = 0,
}) extends StatefulWidget {
  @override
  State createState() => _HomeScreenState();
}

class _HomeScreenState()
    extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  late final ContainerRepository _containerRepository;
  late final IgnoreRepository _ignoreRepository;
  late final InterceptorRepository _interceptorRepository;
  late final DaxyService _service;
  late final SessionRepository _sessionRepository;
  late final VariableRepository _variableRepository;

  @override
  void initState() {
    super.initState();

    // The repositories and the RPC service are all resolved once through the
    // RepositoryLocator (or directly from the widget tree for the service) so
    // the screen can listen to their streams without owning their lifecycles.
    final locator = context.read<RepositoryLocator>();
    _service = context.read<DaxyService>();

    _containerRepository = locator.containerRepository;
    _ignoreRepository = locator.ignoreRepository;
    _interceptorRepository = locator.interceptorRepository;
    _sessionRepository = locator.sessionRepository;
    _variableRepository = locator.variableRepository;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: StreamBuilder(
        stream: StreamGroup.merge([
          _sessionRepository.toStream(),
          _service.toStream(),
        ]),
        builder: (context, asyncSnapshot) {
          final tabIndex = _sessionRepository.selectedTabIndex;

          // When the server connection is dropped the tabs are kept visible but
          // made non-interactive: the child is dimmed with a translucent overlay
          // and ignores pointer events so nothing can be edited while offline.
          Widget wrapChild(Widget child) => _service.isConnected
              ? child
              : IgnorePointer(
                  child: Stack(
                    children: [
                      child,
                      Positioned.fill(child: Container(color: Colors.white38)),
                    ],
                  ),
                );
          return Column(
            children: [
              NotConnectedBar(),
              wrapChild(
                Row(
                  children: [
                    Expanded(
                      child: StreamBuilder(
                        stream: StreamGroup.merge([
                          _containerRepository.toStream(),
                          _interceptorRepository.toStream(),
                          _variableRepository.toStream(),
                        ]),
                        builder: (context, asyncSnapshot) {
                          return DaxyTabBar(
                            index: _sessionRepository.selectedTabIndex,
                            onChanged: (index) =>
                                _sessionRepository.selectedTabIndex = index,
                            tabs: [
                              'Proxy (${_containerRepository.containers.length})',
                              'Interceptors (${_interceptorRepository.interceptors.length})',
                              'Variables (${_variableRepository.variables.length})',
                            ],
                          );
                        },
                      ),
                    ),
                    // The trailing action buttons change depending on the active
                    // tab: the proxy tab clears its session list, the interceptors
                    // tab can add a new interceptor and clear the whole list, and
                    // the variables tab has none.
                    Row(
                      children: [
                        ...switch (Tabs.values[tabIndex]) {
                          Tabs.proxy => [
                            StreamBuilder(
                              stream: _ignoreRepository.toStream(),
                              builder: (context, _) => IconButton(
                                icon: const Icon(Icons.visibility_off),
                                onPressed: () {
                                  showDialog(
                                    builder: (_) => const IgnoreListDialog(),
                                    context: context,
                                  );
                                },
                                tooltip:
                                    'Ignore List (${_ignoreRepository.patterns.length})',
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _containerRepository.clear();
                                setState(() {});
                              },
                              tooltip: 'Clear Requests',
                            ),
                          ],
                          Tabs.interceptors => [
                            IconButton(
                              icon: const Icon(Icons.add_circle),
                              onPressed: () {
                                context.go(Tabs.interceptors.route);
                              },
                            ),
                            IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _service.clearInterceptors();
                              },
                            ),
                          ],
                          Tabs.variables => [],
                        },
                      ],
                    ),
                  ],
                ),
              ),
              // The active tab body is chosen from a fixed list that mirrors the
              // tab bar order, so the index used here must stay in sync with the
              // [Tabs.values] switch above.
              Expanded(
                child: wrapChild(
                  const [
                    ProxyContainerTab(),
                    InterceptorTab(),
                    VariablesTab(),
                  ][tabIndex],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
