import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/bootstrap/app_bootstrap.dart';

/// Launch screen, shown while [AppBootstrap] opens the database, loads the
/// settings and checks the lock — and not one frame longer.
///
/// Only the two illustrations are images. The wordmark, texts, icons,
/// background and progress are drawn by Flutter, so they stay sharp on any
/// screen and the progress reflects the real start-up steps.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key, required this.state, this.onRetry});

  final BootState state;
  final VoidCallback? onRetry;

  static const logoAsset = 'assets/splash/logo.png';
  static const heroAsset = 'assets/splash/hero.png';

  // Colours sampled from the reference design.
  static const navyTop = Color(0xFF00143A);
  static const navyMid = Color(0xFF011C48);
  static const navyBottom = Color(0xFF00163F);
  static const teal = Color(0xFF2EE6C1);
  static const green = Color(0xFF16D68C);

  @override
  Widget build(BuildContext context) {
    return Material(
      color: navyTop,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const CustomPaint(painter: _BackgroundPainter()),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, c) => _Composition(
                height: c.maxHeight,
                state: state,
                onRetry: onRetry,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Composition extends StatelessWidget {
  const _Composition({
    required this.height,
    required this.state,
    required this.onRetry,
  });

  final double height;
  final BootState state;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    // On short phones the subtitle gives way first, then the feature row, so
    // the illustrations keep their presence and the progress stays visible.
    // The wordmark scales with the height instead of dominating a small
    // screen.
    final showSubtitle = height >= 700;
    final showFeatures = height >= 560;
    final wordmarkSize = (height * 0.078).clamp(40.0, 66.0);

    return Column(
      children: [
        const Spacer(flex: 3),
        const Expanded(
          flex: 18,
          child: _FloatingLogo(),
        ),
        const SizedBox(height: 14),
        _Wordmark(size: wordmarkSize),
        const SizedBox(height: 6),
        const _Tagline(),
        const SizedBox(height: 16),
        const _Rule(),
        if (showSubtitle) ...[
          const SizedBox(height: 18),
          const _Subtitle(),
        ],
        const Spacer(flex: 2),
        const Expanded(
          flex: 30,
          child: _Illustration(SplashScreen.heroAsset),
        ),
        const Spacer(flex: 2),
        if (showFeatures) const _Features(),
        const Spacer(flex: 3),
        if (state.failed)
          _Failure(error: state.error!, onRetry: onRetry)
        else
          _Progress(state: state),
        // Room for the bottom waves.
        SizedBox(height: showSubtitle ? 52 : 36),
      ],
    );
  }
}

// ─────────────────────────────── Brand ──────────────────────────────────────

class _FloatingLogo extends StatefulWidget {
  const _FloatingLogo();

  @override
  State<_FloatingLogo> createState() => _FloatingLogoState();
}

class _FloatingLogoState extends State<_FloatingLogo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Respect "reduce motion"; the start-up is short anyway.
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduce) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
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
          offset: Offset(0, -6 * Curves.easeInOut.transform(_c.value)),
          child: child,
        ),
        child: const _Illustration(SplashScreen.logoAsset, widthFactor: 0.6),
      );
}

/// An illustration that fits its slot and fades in once decoded, instead of
/// popping in half-way through the first frames.
class _Illustration extends StatelessWidget {
  const _Illustration(this.asset, {this.widthFactor = 1});

  final String asset;
  final double widthFactor;

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
        widthFactor: widthFactor,
        child: Image.asset(
          asset,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          excludeFromSemantics: true,
          frameBuilder: (context, child, frame, sync) => sync
              ? child
              : AnimatedOpacity(
                  opacity: frame == null ? 0 : 1,
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOut,
                  child: child,
                ),
        ),
      );
}

class _Wordmark extends StatelessWidget {
  const _Wordmark({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w800,
      letterSpacing: -1.8,
      height: 1.0,
    );
    return Semantics(
      header: true,
      label: 'FinTrack',
      child: ExcludeSemantics(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Fin', style: style.copyWith(color: Colors.white)),
              ShaderMask(
                blendMode: BlendMode.srcIn,
                shaderCallback: (r) => const LinearGradient(
                  colors: [SplashScreen.teal, SplashScreen.green],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ).createShader(r),
                child: Text('Track', style: style.copyWith(color: Colors.white)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tagline extends StatelessWidget {
  const _Tagline();

  @override
  Widget build(BuildContext context) => Text(
        'Suivez • Gérez • Économisez',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 18,
          fontStyle: FontStyle.italic,
          fontWeight: FontWeight.w500,
          color: Colors.white.withValues(alpha: 0.92),
        ),
      );
}

class _Rule extends StatelessWidget {
  const _Rule();

  @override
  Widget build(BuildContext context) => Container(
        width: 72,
        height: 3,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(2),
          gradient: LinearGradient(
            colors: [
              SplashScreen.teal.withValues(alpha: 0.1),
              SplashScreen.teal,
              SplashScreen.teal.withValues(alpha: 0.1),
            ],
          ),
        ),
      );
}

class _Subtitle extends StatelessWidget {
  const _Subtitle();

  @override
  Widget build(BuildContext context) => const Text(
        'Votre compagnon financier\nau quotidien',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 21,
          fontWeight: FontWeight.w600,
          height: 1.3,
          color: Colors.white,
        ),
      );
}

// ─────────────────────────────── Features ───────────────────────────────────

class _Features extends StatelessWidget {
  const _Features();

  @override
  Widget build(BuildContext context) {
    final divider = Container(
      width: 1,
      height: 56,
      color: Colors.white.withValues(alpha: 0.14),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Expanded(
            child: _Feature(icon: _LockShield(), label: 'Sécurisé'),
          ),
          divider,
          const Expanded(
            child: _Feature(
              icon: Icon(Icons.wifi_off_rounded, color: Colors.white, size: 30),
              label: 'Hors ligne',
            ),
          ),
          divider,
          const Expanded(
            child: _Feature(
              icon: SizedBox(
                width: 32,
                height: 28,
                child: CustomPaint(painter: _DriveMarkPainter()),
              ),
              label: 'Sauvegarde\nGoogle Drive',
            ),
          ),
          divider,
          const Expanded(
            child: _Feature(
              icon: Icon(Icons.insert_chart_outlined_rounded,
                  color: Colors.white, size: 30),
              label: 'Statistiques\ndétaillées',
            ),
          ),
        ],
      ),
    );
  }
}

class _Feature extends StatelessWidget {
  const _Feature({required this.icon, required this.label});

  final Widget icon;
  final String label;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(height: 32, child: Center(child: icon)),
          const SizedBox(height: 8),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              height: 1.2,
              color: Colors.white.withValues(alpha: 0.94),
            ),
          ),
        ],
      );
}

/// Shield with a padlock, as in the reference.
class _LockShield extends StatelessWidget {
  const _LockShield();

  @override
  Widget build(BuildContext context) => const Stack(
        alignment: Alignment.center,
        children: [
          Icon(Icons.shield_outlined, color: Colors.white, size: 32),
          Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(Icons.lock_rounded, color: Colors.white, size: 13),
          ),
        ],
      );
}

/// The Drive mark drawn as three faces, so it is crisp at any size and needs
/// no extra asset. It names the integration the app really has.
class _DriveMarkPainter extends CustomPainter {
  const _DriveMarkPainter();

  /// Three parallelograms tiling a triangle (3 units wide, 2.6 tall), as in
  /// the Drive mark: green rising left, yellow rising right, blue at the base.
  static const _green = [(1.0, 0.0), (0.0, 1.73), (0.5, 2.6), (1.5, 0.87)];
  static const _yellow = [(1.0, 0.0), (2.0, 0.0), (3.0, 1.73), (2.0, 1.73)];
  static const _blue = [(1.0, 1.73), (3.0, 1.73), (2.5, 2.6), (0.5, 2.6)];

  @override
  void paint(Canvas canvas, Size s) {
    final sx = s.width / 3, sy = s.height / 2.6;
    void face(List<(double, double)> pts, Color c) {
      final path = Path()..moveTo(pts.first.$1 * sx, pts.first.$2 * sy);
      for (final p in pts.skip(1)) {
        path.lineTo(p.$1 * sx, p.$2 * sy);
      }
      canvas.drawPath(path..close(), Paint()..color = c..isAntiAlias = true);
    }

    face(_blue, const Color(0xFF4285F4));
    face(_green, const Color(0xFF0F9D58));
    face(_yellow, const Color(0xFFFFC107));
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

// ─────────────────────────────── Progress ───────────────────────────────────

class _Progress extends StatelessWidget {
  const _Progress({required this.state});
  final BootState state;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 34,
            height: 34,
            child: CircularProgressIndicator(
              strokeWidth: 3.5,
              strokeCap: StrokeCap.round,
              color: SplashScreen.teal,
              backgroundColor: Colors.white.withValues(alpha: 0.08),
            ),
          ),
          const SizedBox(height: 16),
          // The real step, announced to screen readers as it changes.
          Semantics(
            liveRegion: true,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: Text(
                state.stage == BootStage.database
                    ? 'Chargement de votre espace…'
                    : state.stage.label,
                key: ValueKey(state.stage),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontStyle: FontStyle.italic,
                  color: Colors.white.withValues(alpha: 0.88),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: 160,
            height: 3,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: Stack(
                children: [
                  Container(color: Colors.white.withValues(alpha: 0.10)),
                  TweenAnimationBuilder<double>(
                    tween: Tween(end: math.max(0.08, state.progress)),
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, _) => FractionallySizedBox(
                      widthFactor: v,
                      child: Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [SplashScreen.green, SplashScreen.teal],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
}

/// Start-up failed (e.g. storage full during a migration). The data is left
/// untouched; the only action offered is to try again.
class _Failure extends StatelessWidget {
  const _Failure({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded,
                color: Color(0xFFFB7185), size: 30),
            const SizedBox(height: 10),
            const Text(
              'Impossible d’ouvrir votre espace',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Colors.white),
            ),
            const SizedBox(height: 4),
            Text(
              'Vos données n’ont pas été modifiées. '
              'Libérez de l’espace sur le téléphone si nécessaire, puis réessayez.\n$error',
              textAlign: TextAlign.center,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 12, color: Colors.white.withValues(alpha: 0.75)),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: onRetry,
              style: FilledButton.styleFrom(
                backgroundColor: SplashScreen.teal,
                foregroundColor: const Color(0xFF00143A),
                minimumSize: const Size(160, 44),
              ),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Réessayer'),
            ),
          ],
        ),
      );
}

// ─────────────────────────────── Background ─────────────────────────────────

/// Deep navy gradient, soft blue glows, the teal arc in the top-right
/// corner and the waves along the bottom — all from the reference design.
class _BackgroundPainter extends CustomPainter {
  const _BackgroundPainter();

  @override
  void paint(Canvas canvas, Size s) {
    final rect = Offset.zero & s;
    final w = s.width, h = s.height;

    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            SplashScreen.navyTop,
            SplashScreen.navyMid,
            Color(0xFF011A45),
            SplashScreen.navyBottom,
          ],
          stops: [0, 0.45, 0.72, 1],
        ).createShader(rect),
    );

    void glow(Offset c, double r, Color color) => canvas.drawCircle(
          c,
          r,
          Paint()
            ..shader = RadialGradient(
              colors: [color, color.withValues(alpha: 0)],
            ).createShader(Rect.fromCircle(center: c, radius: r)),
        );

    // Bluer light behind the logo, haze on the left around the middle, and
    // behind the hero — the reference is never a flat navy.
    glow(Offset(w * 0.5, h * 0.14), w * 0.7, const Color(0xE601245A));
    glow(Offset(-w * 0.05, h * 0.5), w * 0.75, const Color(0x7A0E4A86));
    glow(Offset(w * 0.55, h * 0.6), w * 0.6, const Color(0x400B3E7A));

    // Top-right: a broad, soft teal sweep with a brighter rim, and light
    // pooling in the very corner.
    final arcCentre = Offset(w * 1.22, -h * 0.06);
    final arcRadius = w * 0.9;
    canvas.drawCircle(
      arcCentre,
      arcRadius,
      Paint()
        ..shader = RadialGradient(
          colors: const [
            Color(0x00000000),
            Color(0x0000A6D6),
            Color(0x2A00B8D0),
            Color(0x6600D1C4),
            Color(0x00000000),
          ],
          stops: const [0, 0.55, 0.80, 0.92, 1],
        ).createShader(Rect.fromCircle(center: arcCentre, radius: arcRadius)),
    );
    glow(Offset(w, 0), w * 0.42, const Color(0x8800C5CB));

    // Bottom: a bright teal wave sweeping up to the right…
    final teal = Path()
      ..moveTo(0, h)
      ..lineTo(0, h - 26)
      ..cubicTo(w * 0.35, h - 18, w * 0.62, h - 54, w, h - 104)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(
      teal,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF00A9A0), Color(0xFF00C7A5), Color(0xFF00C2D6)],
          stops: [0, 0.5, 1],
        ).createShader(Rect.fromLTWH(0, h - 110, w, 110)),
    );

    // …partly covered by a navy wave, leaving a lit crest.
    final navy = Path()
      ..moveTo(0, h)
      ..lineTo(0, h - 8)
      ..cubicTo(w * 0.3, h - 2, w * 0.6, h - 34, w, h - 66)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(
      navy,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF032650), Color(0xFF00163F)],
        ).createShader(Rect.fromLTWH(0, h - 70, w, 70)),
    );
    canvas.drawPath(
      Path()
        ..moveTo(0, h - 8)
        ..cubicTo(w * 0.3, h - 2, w * 0.6, h - 34, w, h - 66),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = const Color(0x6600E0C8),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
