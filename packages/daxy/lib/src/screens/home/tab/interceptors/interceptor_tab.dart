import 'package:daxy/src/core/repository/repository_locator.dart';
import 'package:daxy/src/core/repository/session_repository.dart';
import 'package:daxy/src/screens/home/tab/interceptors/interceptor_sub_tabs.dart';
import 'package:daxy/src/screens/home/tab/interceptors/widget/interceptor_table.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multi_split_view/multi_split_view.dart';
import 'package:provider/provider.dart';

/// The interceptors tab of the home screen.
///
/// Presents a resizable split: a compact [InterceptorTable] on top listing every
/// interceptor, and the [InterceptorSubTabs] for the interceptor currently being
/// worked on below.
class const InterceptorTab({super.key}) extends StatefulWidget {
  @override
  State createState() => _InterceptorTabState();
}

class _InterceptorTabState() extends State<InterceptorTab> {
  late final SessionRepository _sessionRepository;

  @override
  void initState() {
    super.initState();

    final locator = context.read<RepositoryLocator>();

    _sessionRepository = locator.sessionRepository;
  }

  @override
  Widget build(BuildContext context) => MultiSplitView(
    // Stack the interceptor list and the editor vertically.
    axis: Axis.vertical,
    dividerBuilder: (_, _, _, _, _, _) => const Divider(height: 0.0),
    initialAreas: [
      Area(builder: (context, area) => const InterceptorTable(), flex: 0.3),
      Area(
        builder: (context, area) => StreamBuilder(
          // Rebuild when the working interceptor selection changes so the sub
          // tabs follow whichever interceptor is active.
          stream: _sessionRepository.toStream(),
          builder: (context, snapshot) => Material(
            child: SizedBox(
              width: double.infinity,
              child: InterceptorSubTabs(
                key: ValueKey(_sessionRepository.workingInterceptor.id),
              ),
            ),
          ),
        ),
        flex: 0.7,
      ),
    ],
  );
}
