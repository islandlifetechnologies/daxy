import 'package:daxy/src/core/model/tabs.dart';
import 'package:daxy/src/screens/home/home_screen.dart';
import 'package:flutter_monaco/flutter_monaco.dart';
import 'package:go_router/go_router.dart';

/// Builds the application's [GoRouter] configuration.
class const Routes._() {
  /// Observes [ModalRoute] transitions (including dialogs and menus) so
  /// [MonacoFocusGuard] can disable Monaco pointer interception underneath
  /// modal overlays.
  static final routeObserver = MonacoRouteObserver();

  /// Returns the [GoRouter] that powers [MaterialApp.router].
  ///
  /// A single [ShellRoute] hosts the [HomeScreen] chrome and generates one
  /// sub-route per [Tabs] value (via [Tabs.route]).  The root `/` path
  /// redirects to the default [Tabs.proxy] tab.
  static GoRouter routerConfig() => GoRouter(
    initialLocation: '/',
    observers: [routeObserver],
    routes: <RouteBase>[
      ShellRoute(
        builder: (context, state, child) => const HomeScreen(),
        routes: [
          for (final tab in Tabs.values)
            GoRoute(
              builder: (context, state) => HomeScreen(tabIndex: tab.index),
              path: tab.route,
            ),
        ],
      ),
      // Landing on the root path sends the user to the proxy tab.
      GoRoute(path: '/', redirect: (_, _) => Tabs.proxy.route),
    ],
  );
}

/// The home tabs as rendered by [HomeScreen].
enum HomeTab { proxy, interceptors, logs }
