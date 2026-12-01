import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/money/money.dart';
import '../../core/money/money_format.dart';
import '../../core/theme/app_theme.dart';

/// Tilts its child in 3D toward the finger, with a specular highlight that
/// follows the touch — the physical feel of picking up a card.
///
/// Built on [Listener], not a gesture detector, so it never competes with the
/// horizontal scroll of a carousel or the tap of the card itself.
class TiltCard extends StatefulWidget {
  const TiltCard({
    super.key,
    required this.child,
    this.maxTilt = 0.14,
    this.radius = Radii.xl,
    this.enabled = true,
  });

  final Widget child;

  /// Maximum rotation in radians (~8°).
  final double maxTilt;
  final double radius;
  final bool enabled;

  @override
  State<TiltCard> createState() => _TiltCardState();
}

class _TiltCardState extends State<TiltCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _release = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );

  Offset _tilt = Offset.zero; // -1..1 on each axis
  Offset _from = Offset.zero;
  bool _touching = false;

  @override
  void initState() {
    super.initState();
    _release.addListener(() {
      final t = Curves.elasticOut.transform(_release.value);
      setState(() => _tilt = Offset.lerp(_from, Offset.zero, t)!);
    });
  }

  @override
  void dispose() {
    _release.dispose();
    super.dispose();
  }

  void _update(Offset local, Size size) {
    if (!widget.enabled || size.isEmpty) return;
    _release.stop();
    setState(() {
      _touching = true;
      _tilt = Offset(
        ((local.dx / size.width) * 2 - 1).clamp(-1.0, 1.0),
        ((local.dy / size.height) * 2 - 1).clamp(-1.0, 1.0),
      );
    });
  }

  void _end() {
    if (!_touching) return;
    _touching = false;
    _from = _tilt;
    _release.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final size = Size(
            constraints.maxWidth.isFinite ? constraints.maxWidth : 0,
            constraints.maxHeight.isFinite ? constraints.maxHeight : 0,
          );
          final transform = Matrix4.identity()
            ..setEntry(3, 2, 0.0012) // perspective
            ..rotateX(-_tilt.dy * widget.maxTilt)
            ..rotateY(_tilt.dx * widget.maxTilt);

          return Listener(
            onPointerDown: (e) => _update(e.localPosition, context.size ?? size),
            onPointerMove: (e) => _update(e.localPosition, context.size ?? size),
            onPointerUp: (_) => _end(),
            onPointerCancel: (_) => _end(),
            child: Transform(
              alignment: Alignment.center,
              transform: transform,
              child: Stack(
                children: [
                  widget.child,
                  // Specular highlight: a soft light that sits where the
                  // finger is, fading in only while the card is held.
                  Positioned.fill(
                    child: IgnorePointer(
                      child: AnimatedOpacity(
                        opacity: _touching ? 1 : 0,
                        duration: const Duration(milliseconds: 220),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(widget.radius),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: RadialGradient(
                                center: Alignment(_tilt.dx, _tilt.dy),
                                radius: 0.9,
                                colors: [
                                  Colors.white.withValues(alpha: 0.22),
                                  Colors.white.withValues(alpha: 0),
                                ],
                              ),
                            ),
                          ),
                        ),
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

/// A single diagonal glint that sweeps across a card when it first appears —
/// the "fresh card" moment. Runs once, never loops: an endlessly animating
/// surface drains battery and distracts from the figures.
class ShineSweep extends StatefulWidget {
  const ShineSweep({
    super.key,
    required this.child,
    this.delay = const Duration(milliseconds: 350),
    this.radius = Radii.xl,
  });

  final Widget child;
  final Duration delay;
  final double radius;

  @override
  State<ShineSweep> createState() => _ShineSweepState();
}

class _ShineSweepState extends State<ShineSweep>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(widget.delay, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
        children: [
          widget.child,
          Positioned.fill(
            child: IgnorePointer(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(widget.radius),
                child: AnimatedBuilder(
                  animation: _c,
                  builder: (_, _) {
                    if (_c.value == 0 || _c.isCompleted) {
                      return const SizedBox.shrink();
                    }
                    final t = Curves.easeInOutCubic.transform(_c.value);
                    // The band travels from beyond the left edge to beyond
                    // the right edge.
                    final x = -1.6 + t * 3.2;
                    return DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment(x - 0.6, -1),
                          end: Alignment(x + 0.6, 1),
                          colors: [
                            Colors.white.withValues(alpha: 0),
                            Colors.white.withValues(alpha: 0.28),
                            Colors.white.withValues(alpha: 0),
                          ],
                          stops: const [0.35, 0.5, 0.65],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      );
}

/// An amount that counts to its new value instead of snapping. Used for
/// balances: seeing the figure roll from the old to the new one makes it
/// obvious that something changed and by roughly how much.
class AnimatedAmount extends StatelessWidget {
  const AnimatedAmount(
    this.money, {
    super.key,
    this.style,
    this.hidden = false,
    this.color,
    this.withCode = true,
    this.duration = const Duration(milliseconds: 900),
  });

  final Money money;
  final TextStyle? style;
  final bool hidden;
  final Color? color;
  final bool withCode;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final base = (style ?? context.text.headlineMedium!).copyWith(
      color: color,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.25), end: Offset.zero)
              .animate(anim),
          child: child,
        ),
      ),
      child: hidden
          ? Text(
              MoneyFormat.hidden(money.currencyCode),
              key: const ValueKey('hidden'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: base,
            )
          : TweenAnimationBuilder<double>(
              key: const ValueKey('shown'),
              tween: Tween(end: money.minor.toDouble()),
              duration: duration,
              curve: Curves.easeOutCubic,
              builder: (_, v, _) => Text(
                MoneyFormat.amount(Money(v.round(), money.currencyCode),
                    withCode: withCode),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: base,
              ),
            ),
    );
  }
}

/// Page indicator: the active dot stretches into a pill.
class PageDots extends StatelessWidget {
  const PageDots({
    super.key,
    required this.count,
    required this.page,
    this.color,
  });

  final int count;
  final double page;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final active = color ?? context.c.primary;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++)
          () {
            final closeness = (1 - (page - i).abs()).clamp(0.0, 1.0);
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: 7 + 14 * closeness,
              height: 7,
              decoration: BoxDecoration(
                color: Color.lerp(
                  context.c.outline,
                  active,
                  closeness,
                ),
                borderRadius: BorderRadius.circular(Radii.pill),
              ),
            );
          }(),
      ],
    );
  }
}

/// Gentle continuous bobbing for an icon in an empty state — bounded to a
/// few pixels, and only where nothing else on screen is moving.
class FloatingIcon extends StatefulWidget {
  const FloatingIcon({super.key, required this.child});
  final Widget child;

  @override
  State<FloatingIcon> createState() => _FloatingIconState();
}

class _FloatingIconState extends State<FloatingIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void initState() {
    super.initState();
    // Disabled under test and for users who asked the OS to reduce motion.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      if (!reduce) _c.repeat(reverse: true);
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, child) => Transform.translate(
          offset: Offset(
              0, -4 * math.sin(Curves.easeInOut.transform(_c.value) * math.pi)),
          child: child,
        ),
        child: widget.child,
      );
}
