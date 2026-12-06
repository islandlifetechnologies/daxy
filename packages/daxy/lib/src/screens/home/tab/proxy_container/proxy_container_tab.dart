import 'package:collection/collection.dart';
import 'package:daxy/src/core/repository/container_repository.dart';
import 'package:daxy/src/core/repository/repository_locator.dart';
import 'package:daxy/src/core/repository/session_repository.dart';
import 'package:daxy/src/screens/home/tab/proxy_container/proxy_container_sub_tabs.dart';
import 'package:daxy/src/screens/home/tab/proxy_container/widget/proxy_container_table.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multi_split_view/multi_split_view.dart';
import 'package:provider/provider.dart';

/// The proxy-container tab: a split showing the live list of proxied requests on
/// top and the sub-tabs (overview/request/response/evaluate) for the selected
/// request below.
class const ProxyContainerTab({super.key}) extends StatefulWidget {
  @override
  State createState() => _ProxyContainerTabState();
}

class _ProxyContainerTabState() extends State<ProxyContainerTab> {
  late final ContainerRepository _containerRepository;
  late final SessionRepository _sessionRepository;

  @override
  void initState() {
    super.initState();

    final locator = context.read<RepositoryLocator>();
    _containerRepository = locator.containerRepository;
    _sessionRepository = locator.sessionRepository;
  }

  @override
  Widget build(BuildContext context) {
    return MultiSplitView(
      axis: Axis.vertical,
      dividerBuilder: (_, _, _, _, _, _) => const Divider(height: 0.0),
      initialAreas: [
        Area(
          builder: (context, area) =>
              const Material(child: ProxyContainerTable()),
          flex: 0.3,
        ),
        Area(
          builder: (context, area) => StreamBuilder(
            stream: _sessionRepository.toStream(),
            builder: (context, snapshot) {
              return ProxyContainerSubTabs(
                container: _containerRepository.containers.firstWhereOrNull(
                  (c) => c.id == _sessionRepository.selectedRequestId,
                ),
                key: ValueKey(
                  'container_${_sessionRepository.selectedRequestId}',
                ),
              );
            },
          ),
          flex: 0.7,
        ),
      ],
    );
  }
}
