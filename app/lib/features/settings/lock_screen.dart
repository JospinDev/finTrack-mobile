import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/app_providers.dart';
import '../../core/security/security_service.dart';
import '../../core/theme/app_theme.dart';

/// The unlock screen (§10.1).
///
/// The keypad is custom rather than a text field: large targets, no keyboard
/// animation, and no chance of the code appearing in a system suggestion
/// strip. Biometrics is attempted automatically on arrival when enabled, so
/// the common case costs no taps at all.
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen>
    with SingleTickerProviderStateMixin {
  String _entry = '';
  bool _checking = false;
  bool _error = false;
  int _attempts = 0;
  bool _biometricsTried = false;

  late final AnimationController _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  static const _pinLength = 4;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _tryBiometrics());
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  Future<void> _tryBiometrics() async {
    if (_biometricsTried) return;
    _biometricsTried = true;

    final settings = ref.read(settingsValueProvider);
    if (!settings.biometricsEnabled) return;

    final service = ref.read(securityServiceProvider);
    if (!await service.biometricsAvailable()) return;
    final result = await service.authenticateWithBiometrics();
    if (result == BiometricResult.success && mounted) {
      ref.read(lockProvider.notifier).unlock();
    }
  }

  Future<void> _press(String digit) async {
    if (_checking || _entry.length >= _pinLength) return;
    HapticFeedback.selectionClick();
    setState(() {
      _entry += digit;
      _error = false;
    });
    if (_entry.length == _pinLength) await _verify();
  }

  void _backspace() {
    if (_entry.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      _entry = _entry.substring(0, _entry.length - 1);
      _error = false;
    });
  }

  Future<void> _verify() async {
    setState(() => _checking = true);
    final ok = await ref.read(securityServiceProvider).verifyPin(_entry);

    if (!mounted) return;
    if (ok) {
      HapticFeedback.mediumImpact();
      ref.read(lockProvider.notifier).unlock();
      return;
    }

    HapticFeedback.heavyImpact();
    _shake.forward(from: 0);
    setState(() {
      _checking = false;
      _error = true;
      _entry = '';
      _attempts++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsValueProvider);
    final biometrics = ref.watch(biometricsAvailableProvider).value ?? false;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.xxl),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [context.c.primary, context.c.secondary],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: [
                        BoxShadow(
                          color: context.c.primary.withValues(alpha: 0.3),
                          blurRadius: 22,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: const Icon(Icons.lock_rounded,
                        color: Colors.white, size: 32),
                  ),
                  const SizedBox(height: Gap.xl),
                  Text('FinTrack', style: context.text.headlineSmall),
                  const SizedBox(height: Gap.xs),
                  Text(
                    _error
                        ? 'Code incorrect, réessayez.'
                        : 'Saisissez votre code pour continuer',
                    textAlign: TextAlign.center,
                    style: context.text.bodyMedium?.copyWith(
                      color: _error
                          ? context.c.error
                          : context.c.onSurfaceVariant,
                    ),
                  ),
                  if (_attempts >= 3)
                    Padding(
                      padding: const EdgeInsets.only(top: Gap.xs),
                      child: Text(
                        '$_attempts tentatives échouées',
                        style: context.text.labelSmall
                            ?.copyWith(color: context.c.error),
                      ),
                    ),
                  const SizedBox(height: Gap.xxxl),

                  // ── Dots ──────────────────────────────────────────────
                  AnimatedBuilder(
                    animation: _shake,
                    builder: (_, child) {
                      final t = _shake.value;
                      final dx = t == 0
                          ? 0.0
                          : 10 *
                              (1 - t) *
                              (t * 10 % 2 < 1 ? 1 : -1);
                      return Transform.translate(
                          offset: Offset(dx, 0), child: child);
                    },
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < _pinLength; i++)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            margin: const EdgeInsets.symmetric(
                                horizontal: Gap.sm),
                            width: i < _entry.length ? 16 : 14,
                            height: i < _entry.length ? 16 : 14,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: i < _entry.length
                                  ? (_error
                                      ? context.c.error
                                      : context.c.primary)
                                  : Colors.transparent,
                              border: Border.all(
                                color: _error
                                    ? context.c.error
                                    : i < _entry.length
                                        ? context.c.primary
                                        : context.c.outline,
                                width: 1.6,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),

                  const SizedBox(height: Gap.xxxl),

                  // ── Keypad ────────────────────────────────────────────
                  for (final row in const [
                    ['1', '2', '3'],
                    ['4', '5', '6'],
                    ['7', '8', '9'],
                  ])
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (final d in row) _Key(label: d, onTap: () => _press(d)),
                      ],
                    ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (settings.biometricsEnabled && biometrics)
                        _Key(
                          icon: Icons.fingerprint_rounded,
                          onTap: () {
                            _biometricsTried = false;
                            _tryBiometrics();
                          },
                        )
                      else
                        const _Key(),
                      _Key(label: '0', onTap: () => _press('0')),
                      _Key(
                        icon: Icons.backspace_outlined,
                        onTap: _backspace,
                      ),
                    ],
                  ),

                  const SizedBox(height: Gap.xl),
                  if (_checking)
                    const SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    )
                  else
                    SizedBox(
                      height: 22,
                      child: Text(
                        'Vos données restent sur cet appareil.',
                        style: context.text.labelSmall,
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

class _Key extends StatelessWidget {
  const _Key({this.label, this.icon, this.onTap});

  final String? label;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (label == null && icon == null) {
      return const SizedBox(width: 76, height: 70);
    }
    return SizedBox(
      width: 76,
      height: 70,
      child: Center(
        child: Material(
          color: label == null
              ? Colors.transparent
              : context.c.surfaceContainerHighest,
          shape: const CircleBorder(),
          child: InkWell(
            onTap: onTap,
            customBorder: const CircleBorder(),
            child: SizedBox(
              width: 62,
              height: 62,
              child: Center(
                child: icon != null
                    ? Icon(icon, size: 24, color: context.c.onSurfaceVariant)
                    : Text(
                        label!,
                        style: context.text.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// PIN creation / change flow: enter, then confirm.
class PinSetupSheet extends ConsumerStatefulWidget {
  const PinSetupSheet({super.key});

  @override
  ConsumerState<PinSetupSheet> createState() => _PinSetupSheetState();
}

class _PinSetupSheetState extends ConsumerState<PinSetupSheet> {
  String _first = '';
  String _second = '';
  bool _confirming = false;
  String? _error;

  static const _pinLength = 4;

  String get _current => _confirming ? _second : _first;

  void _press(String d) {
    if (_current.length >= _pinLength) return;
    HapticFeedback.selectionClick();
    setState(() {
      if (_confirming) {
        _second += d;
      } else {
        _first += d;
      }
      _error = null;
    });

    if (!_confirming && _first.length == _pinLength) {
      setState(() => _confirming = true);
    } else if (_confirming && _second.length == _pinLength) {
      _finish();
    }
  }

  void _backspace() {
    if (_current.isEmpty) {
      if (_confirming) setState(() => _confirming = false);
      return;
    }
    setState(() {
      if (_confirming) {
        _second = _second.substring(0, _second.length - 1);
      } else {
        _first = _first.substring(0, _first.length - 1);
      }
    });
  }

  Future<void> _finish() async {
    if (_first != _second) {
      HapticFeedback.heavyImpact();
      setState(() {
        _error = 'Les deux codes ne correspondent pas.';
        _first = '';
        _second = '';
        _confirming = false;
      });
      return;
    }
    await ref.read(securityServiceProvider).setPin(_first);
    await ref.read(settingsProvider.notifier).setPinEnabled(true);
    ref.invalidate(hasPinProvider);
    if (!mounted) return;
    ref.read(lockProvider.notifier).unlock();
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _confirming ? 'Confirmez votre code' : 'Choisissez un code',
                style: context.text.titleLarge,
              ),
              const SizedBox(height: Gap.xs),
              Text(
                _error ??
                    (_confirming
                        ? 'Saisissez à nouveau les $_pinLength chiffres.'
                        : 'Ce code protègera l’accès à vos données financières.'),
                textAlign: TextAlign.center,
                style: context.text.bodyMedium?.copyWith(
                  color: _error != null
                      ? context.c.error
                      : context.c.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: Gap.xxl),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < _pinLength; i++)
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: Gap.sm),
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i < _current.length
                            ? context.c.primary
                            : Colors.transparent,
                        border: Border.all(
                          color: i < _current.length
                              ? context.c.primary
                              : context.c.outline,
                          width: 1.6,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: Gap.xxl),
              for (final row in const [
                ['1', '2', '3'],
                ['4', '5', '6'],
                ['7', '8', '9'],
              ])
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final d in row) _Key(label: d, onTap: () => _press(d)),
                  ],
                ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const _Key(),
                  _Key(label: '0', onTap: () => _press('0')),
                  _Key(icon: Icons.backspace_outlined, onTap: _backspace),
                ],
              ),
            ],
          ),
        ),
      );
}

Future<bool?> showPinSetup(BuildContext context) => showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: true,
      builder: (_) => const PinSetupSheet(),
    );
