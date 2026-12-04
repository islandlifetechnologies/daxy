import 'package:daxy/src/core/repository/container_repository.dart';
import 'package:daxy/src/core/repository/ignore_repository.dart';
import 'package:daxy/src/core/repository/interceptor_repository.dart';
import 'package:daxy/src/core/repository/session_repository.dart';
import 'package:daxy/src/core/repository/variable_repository.dart';

/// Constructs a [ContainerRepository], handed the [RepositoryLocator] itself so
/// the repository can look up its siblings.
typedef ContainerFactory = ContainerRepository Function(
  RepositoryLocator locator,
);

/// Constructs an [IgnoreRepository], handed the [RepositoryLocator].
typedef IgnoreFactory = IgnoreRepository Function(RepositoryLocator locator);

/// Constructs an [InterceptorRepository], handed the [RepositoryLocator].
typedef InterceptorFactory = InterceptorRepository Function(
  RepositoryLocator locator,
);

/// Constructs a [SessionRepository], handed the [RepositoryLocator].
typedef SessionFactory = SessionRepository Function(RepositoryLocator locator);

/// Constructs a [VariableRepository], handed the [RepositoryLocator].
typedef VariableFactory = VariableRepository Function(
  RepositoryLocator locator,
);

/// The dependency-injection hub for the GUI.
///
/// Each repository is produced by a factory that receives the locator, allowing
/// repositories to reference one another.  The service and the widget tree both
/// hold a single locator instance and reach the repositories through it.
class RepositoryLocator({
  required ContainerFactory containerFactory,
  required IgnoreFactory ignoreFactory,
  required InterceptorFactory interceptorFactory,
  required SessionFactory sessionFactory,
  required VariableFactory variableFactory,
}) {
  this {
    // Each factory is invoked immediately with the locator, so the repositories
    // are fully wired by the time the locator is returned.
    ignoreRepository = ignoreFactory(this);
    containerRepository = containerFactory(this);
    interceptorRepository = interceptorFactory(this);
    sessionRepository = sessionFactory(this);
    variableRepository = variableFactory(this);
  }

  /// Holds the live proxied request/response conversations.
  late final ContainerRepository containerRepository;

  /// Holds the GUI's editable copy of the persisted URI ignore patterns.
  late final IgnoreRepository ignoreRepository;

  /// Holds the GUI's editable copy of the persisted interceptors.
  late final InterceptorRepository interceptorRepository;

  /// Holds GUI selection/navigation state (selected request, active tab).
  late final SessionRepository sessionRepository;

  /// Holds standard and transient variables.
  late final VariableRepository variableRepository;
}
