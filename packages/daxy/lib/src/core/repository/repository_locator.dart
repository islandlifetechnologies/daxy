import 'package:daxy/src/core/repository/container_repository.dart';
import 'package:daxy/src/core/repository/interceptor_repository.dart';
import 'package:daxy/src/core/repository/session_repository.dart';
import 'package:daxy/src/core/repository/variable_repository.dart';

typedef ContainerFactory =
    ContainerRepository Function(RepositoryLocator locator);
typedef InterceptorFactory =
    InterceptorRepository Function(RepositoryLocator locator);
typedef SessionFactory = SessionRepository Function(RepositoryLocator locator);
typedef VariableFactory =
    VariableRepository Function(RepositoryLocator locator);

class RepositoryLocator {
  RepositoryLocator({
    required ContainerFactory containerFactory,
    required InterceptorFactory interceptorFactory,
    required SessionFactory sessionFactory,
    required VariableFactory variableFactory,
  }) {
    containerRepository = containerFactory(this);
    interceptorRepository = interceptorFactory(this);
    sessionRepository = sessionFactory(this);
    variableRepository = variableFactory(this);
  }

  late final ContainerRepository containerRepository;
  late final InterceptorRepository interceptorRepository;
  late final SessionRepository sessionRepository;
  late final VariableRepository variableRepository;
}
