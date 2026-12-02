import 'package:daxy/src/core/model/daxy_proxy_entry_container.dart';
import 'package:daxy/src/screens/home/tab/proxy_container/sub_tab/expression_evaluator_sub_tab.dart';
import 'package:daxy/src/screens/home/tab/proxy_container/sub_tab/overview_sub_tab.dart';
import 'package:daxy/src/widgets/context_widget.dart';
import 'package:daxy/src/widgets/daxy_tab_bar.dart';
import 'package:daxy_common/daxy_common.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yaml_writer/yaml_writer.dart';

/// Sub-tabs for a single proxied request/response container: Overview, Request,
/// Response, and an interactive Evaluate tab.
class const ProxyContainerSubTabs({
  /// The container being shown, or `null` when no request is selected.
  required final DaxyProxyEntryContainer? container,
  super.key,
}) extends StatefulWidget {
  @override
  State createState() => _ProxyContainerSubTabsState();
}

class _ProxyContainerSubTabsState() extends State<ProxyContainerSubTabs> {
  var _index = 0;

  /// Renders an entry's full context as YAML for the Monaco viewers.
  String _reformatContext(DaxyProxyEntry entry) =>
      YamlWriter(allowUnquotedStrings: true).convert(entry.fullContext);

  @override
  Widget build(BuildContext context) {
    final container = widget.container;

    return container == null
        ? const Center(child: Text('No request selected'))
        : StreamBuilder<void>(
            stream: container.toStream(),
            builder: (context, snapshot) {
              final request = container.request;
              final response = container.response;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 500,
                    child: DaxyTabBar(
                      onChanged: (index) => setState(() => _index = index),
                      tabs: ['Overview', 'Request', 'Response', 'Evaluate'],
                    ),
                  ),
                  Expanded(
                    child: [
                      OverviewSubTab(container: container),
                      ContextWidget(
                        key: ValueKey('${container.id}_request'),
                        onReady: (controller) => controller.document.setText(
                          _reformatContext(request),
                        ),
                      ),
                      response == null
                          ? const Center(child: CircularProgressIndicator())
                          : ContextWidget(
                              key: ValueKey('${container.id}_response'),
                              onReady: (controller) => controller.document
                                  .setText(_reformatContext(response)),
                            ),
                      ProxiedExpressionEvaluator(container: container),
                    ][_index],
                  ),
                ],
              );
            },
          );
  }
}
