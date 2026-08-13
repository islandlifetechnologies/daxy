import 'package:daxy/src/core/repository/repository_locator.dart';
import 'package:daxy/src/core/repository/session_repository.dart';
import 'package:daxy/src/screens/home/tab/interceptors/interceptor_sub_tabs.dart';
import 'package:daxy/src/screens/home/tab/interceptors/widget/interceptor_table.dart';
import 'package:flutter/material.dart';
import 'package:multi_split_view/multi_split_view.dart';
import 'package:provider/provider.dart';

class InterceptorTab extends StatefulWidget {
  const InterceptorTab({super.key});

  @override
  State createState() => _InterceptorTabState();
}

class _InterceptorTabState extends State<InterceptorTab> {
  late final SessionRepository _sessionRepository;

  @override
  void initState() {
    super.initState();

    final locator = context.read<RepositoryLocator>();

    _sessionRepository = locator.sessionRepository;
  }

  @override
  Widget build(BuildContext context) => MultiSplitView(
    axis: Axis.vertical,
    dividerBuilder: (_, _, _, _, _, _) => const Divider(height: 0.0),
    initialAreas: [
      Area(flex: 0.3, builder: (context, area) => const InterceptorTable()),
      Area(
        flex: 0.7,
        builder: (context, area) => StreamBuilder(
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
      ),
    ],
  );
}
