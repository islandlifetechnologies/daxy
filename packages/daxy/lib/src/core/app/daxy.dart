import 'package:daxy/src/core/navigation/routes.dart';
import 'package:daxy/src/core/repository/container_repository.dart';
import 'package:daxy/src/core/repository/ignore_repository.dart';
import 'package:daxy/src/core/repository/interceptor_repository.dart';
import 'package:daxy/src/core/repository/repository_locator.dart';
import 'package:daxy/src/core/repository/session_repository.dart';
import 'package:daxy/src/core/repository/variable_repository.dart';
import 'package:daxy/src/core/service/daxy_service.dart';
import 'package:daxy/src/core/theme/daxy_theme.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as material;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// The root widget of the Daxy GUI.
///
/// It constructs the dependency-injection [RepositoryLocator] and the
/// [DaxyService] (which owns the connection to the Daxy server) and exposes both
/// to the widget tree via [MultiProvider] so descendants can access them.
class const Daxy({super.key}) extends StatefulWidget {
  @override
  State createState() => DaxyState();
}

/// Holds the application-level services and builds the root [MaterialApp.router].
class DaxyState() extends State<Daxy> {
  /// Central holder of the container/interceptor/session/variable repositories.
  late final RepositoryLocator _locator;

  /// The service that maintains the WebSocket connection to the Daxy server.
  late final DaxyService _service;

  @override
  void initState() {
    super.initState();

    // Build the DI graph.  Each factory receives the locator itself, allowing
    // repositories to look up siblings during construction.
    _locator = RepositoryLocator(
      containerFactory: (locator) =>
          ContainerRepository(ignoreRepository: locator.ignoreRepository),
      ignoreFactory: (locator) => IgnoreRepository(),
      interceptorFactory: (locator) => InterceptorRepository(),
      sessionFactory: (locator) => SessionRepository(),
      variableFactory: (locator) => VariableRepository(),
    );

    // Connect the GUI to the headless Daxy server over a local WebSocket.
    _service = DaxyService(
      locator: _locator,
      uri: Uri.parse('ws://localhost:5433'),
    );

    // Kick off the (re)connection loop; it runs for the life of the widget.
    _service.initialize();
  }

  @override
  Widget build(BuildContext context) {
    final service = _service;
    return MultiProvider(
      providers: [
        Provider<DaxyService>.value(value: service),
        Provider<RepositoryLocator>.value(value: _locator),
      ],
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        routerConfig: Routes.routerConfig(),
        // Use clamping physics so the list scrolls to a hard stop instead of
        // bouncing like on a touch device.
        scrollBehavior: const MaterialScrollBehavior().copyWith(
          physics: const ClampingScrollPhysics(),
        ),
        theme: DaxyTheme.theme,
        title: 'Daxy',
        builder: (context, child) => material.Theme(
          data: DaxyTheme.materialTheme,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    );
  }
}
