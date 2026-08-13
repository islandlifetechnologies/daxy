import 'dart:async';
import 'dart:math';

import 'package:daxy/src/core/theme/daxy_theme.dart';
import 'package:flutter/material.dart';
import 'package:vector_math/vector_math_64.dart' as v;

class AnimatedActionButton extends StatefulWidget {
  const AnimatedActionButton({
    required this.child,
    this.curve = Curves.fastOutSlowIn,
    required this.errorBuilder,
    this.errorDuration = const Duration(milliseconds: 500),
    super.key,
    this.loadingColor = DaxyTheme.textPrimary,
    required this.onPressed,
    this.size = const Size(240.0, 40.0),
    required this.successBuilder,
    this.successDuration = const Duration(seconds: 2),
  });

  final Widget child;
  final Curve curve;
  final WidgetBuilder errorBuilder;
  final Duration errorDuration;
  final Color loadingColor;
  final FutureOr<bool> Function()? onPressed;
  final Size size;
  final WidgetBuilder successBuilder;
  final Duration successDuration;

  @override
  State createState() => _AnimatedActionButtonState();
}

class _AnimatedActionButtonState extends State<AnimatedActionButton>
    with TickerProviderStateMixin {
  late final _errorController = AnimationController(
    duration: widget.errorDuration,
    vsync: this,
  );
  late final Animation<double> _successAnimation;
  late final _successController = AnimationController(
    duration: widget.successDuration,
    vsync: this,
  );
  final List<StreamSubscription> _subscriptions = [];

  var _loading = false;

  @override
  void initState() {
    super.initState();

    _successAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: CurveTween(curve: Curves.fastEaseInToSlowEaseOut),
        weight: 30.0,
      ),
      TweenSequenceItem(tween: ConstantTween(1.0), weight: 40.0),
      TweenSequenceItem(
        tween: Tween(
          begin: 1.0,
          end: 0.0,
        ).chain(CurveTween(curve: Curves.fastEaseInToSlowEaseOut)),
        weight: 30.0,
      ),
    ]).animate(_successController);
  }

  @override
  void didUpdateWidget(AnimatedActionButton oldWidget) {
    super.didUpdateWidget(oldWidget);
  }

  @override
  void dispose() {
    _errorController.dispose();
    _successController.dispose();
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
    final progress = _errorController.value;
    var offset = sin(progress * pi * 5);

    offset *= 12;
    return v.Vector3(offset, 0.0, 0.0);
  }

  double _successHeight(BoxConstraints constraints) =>
      (constraints.maxHeight * _successAnimation.value -
          (widget.size.height * _successAnimation.value)) +
      widget.size.height;

  double _successWidth(BoxConstraints constraints) =>
      (constraints.maxWidth * _successAnimation.value -
          (widget.size.width * _successAnimation.value)) +
      widget.size.width;

  Widget _buildButton() {
    final onPressed = widget.onPressed;
    return MouseRegion(
      cursor:
          _loading ||
              onPressed == null ||
              (_successController.isAnimating || _errorController.isAnimating)
          ? MouseCursor.defer
          : SystemMouseCursors.click,
      child: GestureDetector(
        onTap:
            _loading ||
                onPressed == null ||
                (_successController.isAnimating || _errorController.isAnimating)
            ? null
            : () async {
                setState(() => _loading = true);
                final result = await onPressed();

                if (mounted) {
                  setState(() => _loading = false);
                  if (result) {
                    await _successController.forward(from: 0.0);
                  } else {
                    await _errorController.forward(from: 0.0);
                  }
                }
              },
        child: Stack(
          children: [
            widget.child,
            if (_loading) ...[
              Positioned.fill(child: ColoredBox(color: Colors.black54)),
              Positioned(
                bottom: 0.0,
                height: 2.0,
                left: 0.0,
                right: 0.0,
                child: LinearProgressIndicator(
                  backgroundColor: Colors.transparent,
                  color: widget.loadingColor,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => AnimatedBuilder(
      animation: _errorController,
      builder: (context, _) => AnimatedBuilder(
        animation: _successController,
        builder: (context, child) => Transform(
          transform: Matrix4.translation(_getTranslation()),
          child: Container(
            alignment: Alignment.center,
            child: SizedBox(
              height: _successHeight(constraints),
              width: _successWidth(constraints),
              child: Stack(
                children: [
                  _buildButton(),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: Opacity(
                        opacity: _successAnimation.value,
                        child: widget.successBuilder(context),
                      ),
                    ),
                  ),
                  if (_errorController.isAnimating)
                    widget.errorBuilder(context),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
