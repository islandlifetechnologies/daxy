import 'package:daxy/src/core/navigation/routes.dart';
import 'package:daxy/src/core/repository/container_repository.dart';
import 'package:daxy/src/core/repository/interceptor_repository.dart';
import 'package:daxy/src/core/repository/repository_locator.dart';
import 'package:daxy/src/core/repository/session_repository.dart';
import 'package:daxy/src/core/repository/variable_repository.dart';
import 'package:daxy/src/core/service/daxy_service.dart';
import 'package:daxy/src/core/theme/daxy_theme.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class Daxy extends StatefulWidget {
  const Daxy({super.key});

  @override
  State createState() => DaxyState();
}

class DaxyState extends State<Daxy> {
  late final RepositoryLocator _locator;
  late final DaxyService _service;

  @override
  void initState() {
    super.initState();

    _locator = RepositoryLocator(
      containerFactory: (locator) => ContainerRepository(),
      interceptorFactory: (locator) => InterceptorRepository(),
      sessionFactory: (locator) => SessionRepository(),
      variableFactory: (locator) => VariableRepository(),
    );

    _service = DaxyService(
      locator: _locator,
      uri: Uri.parse('ws://localhost:5433'),
    );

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
        scrollBehavior: const MaterialScrollBehavior().copyWith(
          physics: const ClampingScrollPhysics(),
        ),
        routerConfig: Routes.routerConfig(),
        title: 'Daxy',
        theme: DaxyTheme.theme,
      ),
    );
  }
}
