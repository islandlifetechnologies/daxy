import 'package:daxy/src/core/theme/daxy_theme.dart';
import 'package:material_ui/material_ui.dart';

/// A custom tab bar used throughout Daxy.
///
/// Either fully controlled (via [index]) or self-managed from [initialIndex], it
/// renders [tabs] as buttons, underlining the active one, and lets the [builder]
/// wrap each tab's content.
class const DaxyTabBar({
  /// The externally controlled active tab, if provided; otherwise the bar keeps
  /// its own selection.
  final int? index,

  /// The starting tab when the bar manages its own selection.
  final int initialIndex = 0,
  super.key,

  /// Invoked with the newly selected tab index.
  required final ValueChanged<int> onChanged,

  /// The tab labels.
  required final List<String> tabs,

  /// Wraps each tab's child widget before it is built.
  final Widget Function(Widget tab) builder = _defaultBuilder,
}) extends StatefulWidget {
  static Widget _defaultBuilder(Widget child) => child;

  @override
  State createState() => _DaxyTabBarState();
}

class _DaxyTabBarState() extends State<DaxyTabBar> {
  late var _stateIndex = widget.initialIndex;

  // Prefer the externally controlled index, falling back to internal state.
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
