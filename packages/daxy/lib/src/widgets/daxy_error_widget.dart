import 'package:daxy/src/core/theme/daxy_theme.dart';
import 'package:flutter/material.dart';

class DaxyErrorWidget extends StatelessWidget {
  const DaxyErrorWidget({required this.error, super.key});

  final String error;

  @override
  Widget build(BuildContext context) {
    return error.isEmpty
        ? SizedBox.shrink()
        : Padding(
            padding: EdgeInsets.all(DaxyPadding.lg),
            child: Material(
              borderRadius: BorderRadius.circular(DaxyPadding.md),
              color: DaxyTheme.danger,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: 300.0),
                child: SingleChildScrollView(
                  child: Padding(
                    padding: EdgeInsets.all(DaxyPadding.lg),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.warning, size: 40.0),
                        SizedBox(width: DaxyPadding.lg),
                        Expanded(
                          child: Container(
                            alignment: Alignment.centerLeft,
                            constraints: BoxConstraints(minHeight: 40.0),
                            child: Text(
                              error,
                              style: DaxyTheme.monospace.copyWith(
                                color: DaxyTheme.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
  }
}
