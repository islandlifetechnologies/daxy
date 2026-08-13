import 'package:daxy/src/core/theme/daxy_theme.dart';
import 'package:flutter/material.dart';

class DaxyTabBar extends StatefulWidget {
  const DaxyTabBar({
    this.builder = _defaultBuilder,
    this.index,
    this.initialIndex = 0,
    super.key,
    required this.onChanged,
    required this.tabs,
  });

  final Widget Function(Widget tab) builder;
  final int initialIndex;
  final int? index;
  final ValueChanged<int> onChanged;
  final List<String> tabs;

  static Widget _defaultBuilder(Widget child) => child;

  @override
  State createState() => _DaxyTabBarState();
}

class _DaxyTabBarState extends State<DaxyTabBar> {
  late var _stateIndex = widget.initialIndex;

  int get _index => widget.index ?? _stateIndex;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        for (var i = 0; i < widget.tabs.length; i++)
          DecoratedBox(
            decoration: BoxDecoration(
              border: i == _index
                  ? Border(
                      bottom: BorderSide(
                        color: DaxyTheme.accent,
                        width: DaxyPadding.sm,
                      ),
                    )
                  : null,
              color: Colors.black,
            ),
            child: widget.builder(
              TextButton(
                onPressed: i == _index
                    ? null
                    : () {
                        _stateIndex = i;
                        widget.onChanged(i);
                        setState(() {});
                      },
                child: Text(
                  widget.tabs[i],
                  style: _index == i
                      ? TextStyle(
                          color: DaxyTheme.accentLight,
                          fontSize:
                              (theme.textTheme.bodyMedium?.fontSize ?? 1) * 1.1,
                        )
                      : null,
                ),
              ),
            ),
          ),
      ].map((e) => Expanded(child: SizedBox(height: 54.0, child: e))).toList(),
    );
  }
}
