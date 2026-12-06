import 'package:daxy/src/core/theme/daxy_theme.dart';
import 'package:flutter/widgets.dart';

/// A titled section used to group the interceptor editor UI.
///
/// Renders a bold [title] followed by its [children] in a full-width column.
class const InterceptorSection({
  super.key,

  /// The heading shown above the [children].
  required final String title,

  /// The widgets that make up the body of the section.
  required final List<Widget> children,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: TextStyle(fontSize: 24.0, fontWeight: FontWeight.bold),
        ),
        SizedBox(height: DaxyPadding.lg),
        ...children,
      ],
    ),
  );
}
