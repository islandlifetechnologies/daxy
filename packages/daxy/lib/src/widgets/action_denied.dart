import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:vector_math/vector_math_64.dart' as v;

class ActionDenied extends StatefulWidget {
  const ActionDenied({
    required this.child,
    this.duration = const Duration(milliseconds: 500),
    super.key,
    required this.stream,
  });

  final Widget child;
  final Duration duration;
  final Stream<void> stream;

  @override
  State createState() => _ActionDeniedState();
}

class _ActionDeniedState extends State<ActionDenied>
    with SingleTickerProviderStateMixin {
  late final _animationController = AnimationController(
    duration: widget.duration,
    vsync: this,
  );
  final List<StreamSubscription> _subscriptions = [];

  @override
  void initState() {
    super.initState();

    _subscriptions.add(
      widget.stream.listen((_) {
        _animationController.forward(from: 0.0);
      }),
    );

    _animationController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _animationController.dispose();
    for (final s in _subscriptions) {
      s.cancel();
    }
    super.dispose();
  }

  /// Logic here originated in the answer by [peopletookallthegoodnames] which
  /// can be viewed here:
  ///
  /// https://stackoverflow.com/questions/49609296/flipping-and-shaking-of-tile-animation-using-flutter-dart
  v.Vector3 _getTranslation() {
    final progress = _animationController.value;
    var offset = sin(progress * pi * 5);

    offset *= 12;
    return v.Vector3(offset, 0.0, 0.0);
  }

  @override
  Widget build(BuildContext context) => Transform(
    transform: Matrix4.translation(_getTranslation()),
    child: widget.child,
  );
}
