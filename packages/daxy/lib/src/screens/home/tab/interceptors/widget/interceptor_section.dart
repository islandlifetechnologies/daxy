import 'package:daxy/src/core/theme/daxy_theme.dart';
import 'package:flutter/widgets.dart';

class InterceptorSection extends StatelessWidget {
  const InterceptorSection({
    required this.children,
    super.key,
    required this.title,
  });

  final List<Widget> children;
  final String title;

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
