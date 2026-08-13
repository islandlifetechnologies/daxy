import 'package:daxy/src/core/service/daxy_service.dart';
import 'package:daxy/src/core/theme/daxy_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

class NotConnectedBar extends StatelessWidget {
  const NotConnectedBar({super.key});

  Row _buildCopyableRow(String text) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(text, style: DaxyTheme.monospace),
        SizedBox(width: DaxyPadding.lg),
        IconButton(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: text));
          },
          icon: Icon(Icons.copy, color: DaxyTheme.accentCyan),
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
                  onTap: () {
                    showDialog(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: Text('Not Connected'),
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
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(context).pop(),
                            child: Text(
                              'CLOSE',
                              style: TextStyle(color: DaxyTheme.dangerLight),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                  mouseCursor: SystemMouseCursors.click,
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
