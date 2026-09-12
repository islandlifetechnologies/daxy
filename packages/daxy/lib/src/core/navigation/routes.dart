import 'package:daxy/src/core/model/tabs.dart';
import 'package:daxy/src/screens/home/home_screen.dart';
import 'package:go_router/go_router.dart';

class Routes {
  const Routes._();

  static GoRouter routerConfig() => GoRouter(
    initialLocation: '/',
    routes: <RouteBase>[
      ShellRoute(
        builder: (context, state, child) => const HomeScreen(),
        routes: [
          for (final tab in Tabs.values)
            GoRoute(
              path: tab.route,
              builder: (context, state) => HomeScreen(tabIndex: tab.index),
            ),
        ],
      ),
      GoRoute(path: '/', redirect: (_, _) => Tabs.proxy.route),
    ],
  );
}

enum HomeTab { proxy, interceptors, logs }
