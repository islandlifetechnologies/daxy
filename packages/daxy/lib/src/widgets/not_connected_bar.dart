import 'package:daxy/src/core/service/daxy_service.dart';
import 'package:daxy/src/core/theme/daxy_theme.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// A collapsible red bar shown while the GUI is disconnected from the Daxy
/// server.
///
/// When [DaxyService] is not connected the bar animates open with instructions
/// and copyable commands to start the server; tapping it opens a dialog with the
/// same steps.
class const NotConnectedBar({super.key}) extends StatelessWidget {
  /// Builds a row of [text] with a copy-to-clipboard button.
  Row _buildCopyableRow(String text) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(text, style: DaxyTheme.monospace),
        SizedBox(width: DaxyPadding.lg),
        IconButton(
          icon: Icon(Icons.copy, color: DaxyTheme.accentCyan),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: text));
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final service = context.watch<DaxyService>();
    final theme = Theme.of(context);

    final textTheme = theme.textTheme.bodyMedium!;

    const maxHeight = 64.0;
    return FutureBuilder(
      future: Future.delayed(Duration(seconds: 1), () => true),
      initialData: false,
      builder: (context, snapshot) {
        return snapshot.data != true
            ? SizedBox()
            : AnimatedContainer(
                color: DaxyTheme.danger,
                curve: DaxyAnimation.standardCurve,
                duration: DaxyAnimation.standardDuration,
                height: service.isConnected ? 0.0 : maxHeight,
                padding: EdgeInsets.symmetric(
                  horizontal: DaxyPadding.lg,
                  vertical: DaxyPadding.md,
                ),
                child: InkWell(
                  mouseCursor: SystemMouseCursors.click,
                  onTap: () {
                    showDialog(
                      builder: (context) => AlertDialog(
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(context).pop(),
                            child: Text(
                              'CLOSE',
                              style: TextStyle(color: DaxyTheme.dangerLight),
                            ),
                          ),
                        ],
                        content: IntrinsicWidth(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Please make sure the Daxy Server is running.',
                              ),
                              Text(''),
                              _buildCopyableRow(
                                'dart pub global activate daxy_server',
                              ),
                              _buildCopyableRow('dart run daxy_server'),
                            ],
                          ),
                        ),
                        title: Text('Not Connected'),
                      ),
                      context: context,
                    );
                  },
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ClipRect(
                        child: Icon(
                          Icons.warning,
                          size: maxHeight - DaxyPadding.md * 2,
                        ),
                      ),
                      SizedBox(width: DaxyPadding.lg),
                      AnimatedContainer(
                        curve: DaxyAnimation.standardCurve,
                        duration: DaxyAnimation.standardDuration,
                        height: textTheme.height! * textTheme.fontSize!,
                        child: ClipRect(
                          clipBehavior: Clip.hardEdge,
                          child: Text(
                            'Not connected.  Please ensure the Daxy Server is running.',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
      },
    );
  }
}
