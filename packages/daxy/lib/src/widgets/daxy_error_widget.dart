import 'package:daxy/src/core/theme/daxy_theme.dart';
import 'package:material_ui/material_ui.dart';

/// A red banner that displays a validation [error] message.
///
/// Renders nothing while [error] is empty, then collapses into a scrollable,
/// icon-led error box when a message is present.
class const DaxyErrorWidget({
  /// The error message to display; empty means no error is shown.
  required final String error,
  super.key,
}) extends StatelessWidget {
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
