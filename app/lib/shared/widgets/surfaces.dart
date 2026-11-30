import 'dart:ui';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// The app's single card primitive.
///
/// One primitive with a few knobs beats a dozen bespoke containers: radius,
/// border and elevation stay identical everywhere, which is most of what makes
/// an interface feel designed rather than assembled.
class FinCard extends StatelessWidget {
  const FinCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Gap.lg),
    this.onTap,
    this.radius = Radii.lg,
    this.color,
    this.border = true,
    this.elevated = false,
    this.gradient,
    this.margin,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final double radius;
  final Color? color;
  final bool border;
  final bool elevated;
  final Gradient? gradient;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    final body = Container(
      decoration: BoxDecoration(
        color: gradient == null ? (color ?? context.c.surface) : null,
        gradient: gradient,
        borderRadius: shape,
        border: border
            ? Border.all(color: context.c.outlineVariant)
            : null,
        boxShadow: elevated && !context.isDark
            ? [
                BoxShadow(
                  color: const Color(0xFF0B1220).withValues(alpha: 0.06),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: shape,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
    return margin == null ? body : Padding(padding: margin!, child: body);
  }
}

/// A gradient panel with soft light blooms — used for the hero net-worth card
/// and the wallet cards. The blooms are drawn, not images, so the whole app
/// still ships with zero assets and works offline.
class GradientPanel extends StatelessWidget {
  const GradientPanel({
    super.key,
    required this.child,
    required this.gradient,
    this.padding = const EdgeInsets.all(Gap.xl),
    this.radius = Radii.xl,
    this.onTap,
    this.height,
  });

  final Widget child;
  final Gradient gradient;
  final EdgeInsetsGeometry padding;
  final double radius;
  final VoidCallback? onTap;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: [
          BoxShadow(
            color: _shadowSeed(gradient).withValues(alpha: 0.32),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: shape,
        child: Container(
          height: height,
          decoration: BoxDecoration(gradient: gradient),
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              // Two offset radial highlights give the surface depth without
              // looking like a stock gradient.
              Positioned(
                top: -70,
                right: -50,
                child: _Bloom(size: 190, opacity: 0.22),
              ),
              Positioned(
                bottom: -90,
                left: -40,
                child: _Bloom(size: 210, opacity: 0.12),
              ),
              Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: onTap,
                  child: Padding(padding: padding, child: child),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Color _shadowSeed(Gradient g) =>
      g.colors.isEmpty ? Colors.black : g.colors.last;
}

class _Bloom extends StatelessWidget {
  const _Bloom({required this.size, required this.opacity});
  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                Colors.white.withValues(alpha: opacity),
                Colors.white.withValues(alpha: 0),
              ],
            ),
          ),
        ),
      );
}

/// Frosted panel used for overlays on top of gradients.
class FrostedBox extends StatelessWidget {
  const FrostedBox({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(
        horizontal: Gap.md, vertical: Gap.sm),
    this.radius = Radii.pill,
    this.tint = 0.18,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final double tint;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: tint),
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
            ),
            child: child,
          ),
        ),
      );
}

/// Section title with an optional trailing action.
class SectionHeader extends StatelessWidget {
  const SectionHeader(
    this.title, {
    super.key,
    this.actionLabel,
    this.onAction,
    this.subtitle,
    this.padding = const EdgeInsets.only(
        left: Gap.xl, right: Gap.md, top: Gap.xxl, bottom: Gap.md),
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Padding(
        padding: padding,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: context.text.titleMedium),
                  if (subtitle != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(subtitle!, style: context.text.bodySmall),
                    ),
                ],
              ),
            ),
            if (actionLabel != null)
              TextButton(
                onPressed: onAction,
                child: Row(
                  children: [
                    Text(actionLabel!),
                    const SizedBox(width: 2),
                    const Icon(Icons.chevron_right_rounded, size: 18),
                  ],
                ),
              ),
          ],
        ),
      );
}

/// Small status pill, mirroring the badges used throughout the spec.
class FinBadge extends StatelessWidget {
  const FinBadge(
    this.label, {
    super.key,
    this.color,
    this.icon,
    this.onSurface = false,
  });

  final String label;
  final Color? color;
  final IconData? icon;

  /// true when the badge sits on a coloured gradient rather than a surface.
  final bool onSurface;

  @override
  Widget build(BuildContext context) {
    final base = color ?? context.c.primary;
    final fg = onSurface ? Colors.white : base;
    final bg = onSurface
        ? Colors.white.withValues(alpha: 0.18)
        : base.withValues(alpha: context.isDark ? 0.18 : 0.12);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Gap.md, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(Radii.pill),
        border: onSurface
            ? Border.all(color: Colors.white.withValues(alpha: 0.26))
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: context.text.labelMedium?.copyWith(color: fg),
          ),
        ],
      ),
    );
  }
}

/// Uppercase micro-label used on cards (TITULAIRE, NUMÉRO, OBJECTIF).
class MicroLabel extends StatelessWidget {
  const MicroLabel(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
        text.toUpperCase(),
        style: context.text.labelSmall?.copyWith(
          color: color ?? context.c.onSurfaceVariant,
          letterSpacing: 1.0,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      );
}

/// Round icon chip used in list leading slots.
class IconChip extends StatelessWidget {
  const IconChip(
    this.icon, {
    super.key,
    this.color,
    this.size = 42,
    this.iconSize = 20,
  });

  final IconData icon;
  final Color? color;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final base = color ?? context.c.primary;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: base.withValues(alpha: context.isDark ? 0.18 : 0.11),
        borderRadius: BorderRadius.circular(size / 3),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: iconSize, color: base),
    );
  }
}

/// Empty state with a single clear next action.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(Gap.xxxl),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  color: context.c.primary
                      .withValues(alpha: context.isDark ? 0.14 : 0.09),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 34, color: context.c.primary),
              ),
              const SizedBox(height: Gap.xl),
              Text(
                title,
                textAlign: TextAlign.center,
                style: context.text.titleMedium,
              ),
              const SizedBox(height: Gap.sm),
              Text(
                message,
                textAlign: TextAlign.center,
                style: context.text.bodyMedium
                    ?.copyWith(color: context.c.onSurfaceVariant),
              ),
              if (actionLabel != null) ...[
                const SizedBox(height: Gap.xxl),
                FilledButton.icon(
                  onPressed: onAction,
                  icon: const Icon(Icons.add_rounded),
                  label: Text(actionLabel!),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 50),
                    padding: const EdgeInsets.symmetric(horizontal: Gap.xxl),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
}

/// Press feedback used on cards and tiles. A 2% scale dip reads as physical
/// without being a distraction.
class PressableScale extends StatefulWidget {
  const PressableScale({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _down = false;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTapDown: widget.onTap == null ? null : (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: AnimatedScale(
          scale: _down ? 0.975 : 1,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOut,
          child: widget.child,
        ),
      );
}

/// Staggered fade-and-rise used when lists first appear.
class StaggeredFadeIn extends StatelessWidget {
  const StaggeredFadeIn({
    super.key,
    required this.index,
    required this.child,
    this.step = const Duration(milliseconds: 45),
  });

  final int index;
  final Widget child;
  final Duration step;

  @override
  Widget build(BuildContext context) {
    final delay = step * (index.clamp(0, 10));
    return _DelayedRise(delay: delay, child: child);
  }
}

class _DelayedRise extends StatefulWidget {
  const _DelayedRise({required this.delay, required this.child});

  final Duration delay;
  final Widget child;

  @override
  State<_DelayedRise> createState() => _DelayedRiseState();
}

class _DelayedRiseState extends State<_DelayedRise>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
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
  Widget build(BuildContext context) {
    final curve = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
    return AnimatedBuilder(
      animation: curve,
      builder: (_, child) => Opacity(
        opacity: curve.value,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - curve.value)),
          child: child,
        ),
      ),
      child: widget.child,
    );
  }
}

/// Thin rounded progress bar used by goals and budgets.
class ProgressTrack extends StatelessWidget {
  const ProgressTrack({
    super.key,
    required this.value,
    this.color,
    this.height = 10,
    this.background,
  });

  final double value;
  final Color? color;
  final double height;
  final Color? background;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(Radii.pill),
        child: SizedBox(
          height: height,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value.clamp(0.0, 1.0)),
            duration: const Duration(milliseconds: 650),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => LinearProgressIndicator(
              value: v,
              minHeight: height,
              backgroundColor: background ?? context.c.surfaceContainerHighest,
              valueColor: AlwaysStoppedAnimation(color ?? context.c.primary),
            ),
          ),
        ),
      );
}
