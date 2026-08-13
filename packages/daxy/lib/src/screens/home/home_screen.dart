import 'package:async/async.dart';
import 'package:daxy/src/core/model/tabs.dart';
import 'package:daxy/src/core/repository/container_repository.dart';
import 'package:daxy/src/core/repository/interceptor_repository.dart';
import 'package:daxy/src/core/repository/repository_locator.dart';
import 'package:daxy/src/core/repository/session_repository.dart';
import 'package:daxy/src/core/repository/variable_repository.dart';
import 'package:daxy/src/core/service/daxy_service.dart';
import 'package:daxy/src/screens/home/tab/interceptors/interceptor_tab.dart';
import 'package:daxy/src/screens/home/tab/proxy_container/proxy_container_tab.dart';
import 'package:daxy/src/screens/home/tab/variables/variables_tab.dart';
import 'package:daxy/src/widgets/daxy_tab_bar.dart';
import 'package:daxy/src/widgets/not_connected_bar.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.tabIndex = 0});

  final int tabIndex;

  @override
  State createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  late final ContainerRepository _containerRepository;
  late final InterceptorRepository _interceptorRepository;
  late final DaxyService _service;
  late final SessionRepository _sessionRepository;
  late final VariableRepository _variableRepository;

  @override
  void initState() {
    super.initState();

    final locator = context.read<RepositoryLocator>();
    _service = context.read<DaxyService>();

    _containerRepository = locator.containerRepository;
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
                    Row(
                      children: [
                        ...switch (Tabs.values[tabIndex]) {
                          Tabs.proxy => [
                            const Opacity(
                              opacity: 0.0,
                              child: IconButton(
                                icon: Icon(Icons.clear),
                                onPressed: null,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _containerRepository.clear();
                                setState(() {});
                              },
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
