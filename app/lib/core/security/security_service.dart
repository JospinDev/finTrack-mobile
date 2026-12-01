import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

import '../providers/app_providers.dart';

/// Local authentication (§10.1, §10.2).
///
/// The PIN is never stored. What is stored is a salted SHA-256 digest, kept in
/// the platform's secure storage (Android Keystore / EncryptedSharedPrefs), so
/// reading the app's files does not reveal the code. Comparison is
/// constant-time to avoid leaking how many leading digits were right.
class SecurityService {
  SecurityService();

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: true),
  );

  static const _kHash = 'pin_hash';
  static const _kSalt = 'pin_salt';
  static const _kAttempts = 'pin_attempts';

  final _auth = LocalAuthentication();

  // ──────────────────────────────── PIN ───────────────────────────────────

  Future<bool> hasPin() async =>
      await _storage.read(key: _kHash) != null;

  Future<void> setPin(String pin) async {
    final salt = _newSalt();
    await _storage.write(key: _kSalt, value: salt);
    await _storage.write(key: _kHash, value: _digest(pin, salt));
    await _storage.delete(key: _kAttempts);
  }

  Future<bool> verifyPin(String pin) async {
    final salt = await _storage.read(key: _kSalt);
    final expected = await _storage.read(key: _kHash);
    if (salt == null || expected == null) return false;

    final ok = _constantTimeEquals(_digest(pin, salt), expected);
    final attempts = int.tryParse(
            await _storage.read(key: _kAttempts) ?? '0') ??
        0;
    await _storage.write(
      key: _kAttempts,
      value: ok ? '0' : '${attempts + 1}',
    );
    return ok;
  }

  Future<int> failedAttempts() async =>
      int.tryParse(await _storage.read(key: _kAttempts) ?? '0') ?? 0;

  Future<void> clearPin() async {
    await _storage.delete(key: _kHash);
    await _storage.delete(key: _kSalt);
    await _storage.delete(key: _kAttempts);
  }

  static String _newSalt() {
    final rnd = Random.secure();
    return base64Url.encode(
      List<int>.generate(24, (_) => rnd.nextInt(256)),
    );
  }

  static String _digest(String pin, String salt) {
    // Stretching the input makes a brute force over a 4-6 digit space
    // meaningfully slower on device without a noticeable unlock delay.
    List<int> bytes = utf8.encode('$salt|$pin|fintrack');
    for (var i = 0; i < 20000; i++) {
      bytes = sha256.convert(bytes).bytes;
    }
    return base64Url.encode(bytes);
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  // ───────────────────────────── Biometrics ───────────────────────────────

  static const _system = MethodChannel('fintrack/system');

  /// Separates the three situations the UI must explain differently:
  /// no sensor at all, a sensor with nothing enrolled, or ready to use.
  Future<BiometricStatus> biometricStatus() async {
    try {
      if (!await _auth.isDeviceSupported()) return BiometricStatus.unsupported;
      if (!await _auth.canCheckBiometrics) return BiometricStatus.unsupported;
      final enrolled = await _auth.getAvailableBiometrics();
      return enrolled.isEmpty
          ? BiometricStatus.notEnrolled
          : BiometricStatus.ready;
    } catch (e) {
      debugPrint('FinTrack: biometrics check failed: $e');
      return BiometricStatus.unsupported;
    }
  }

  Future<bool> biometricsAvailable() async =>
      await biometricStatus() == BiometricStatus.ready;

  /// Opens the system screen where the user enrols a fingerprint. An app can
  /// never enrol one itself — Android reserves that to the system settings.
  Future<bool> openBiometricEnrollment() async {
    try {
      return await _system.invokeMethod<bool>('openBiometricEnrollment') ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Shows the system biometric prompt. Returns a reason when it fails so
  /// the UI can say something more useful than "it didn't work".
  Future<BiometricResult> authenticateWithBiometrics({
    String reason =
        'Déverrouillez FinTrack pour accéder à vos données financières',
  }) async {
    try {
      final ok = await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: true,
        sensitiveTransaction: true,
        persistAcrossBackgrounding: true,
      );
      return ok ? BiometricResult.success : BiometricResult.cancelled;
    } on LocalAuthException catch (e) {
      debugPrint('FinTrack: biometric auth failed: ${e.code} ${e.description}');
      return switch (e.code) {
        LocalAuthExceptionCode.noBiometricsEnrolled =>
          BiometricResult.notEnrolled,
        LocalAuthExceptionCode.noBiometricHardware ||
        LocalAuthExceptionCode.biometricHardwareTemporarilyUnavailable =>
          BiometricResult.unavailable,
        LocalAuthExceptionCode.temporaryLockout ||
        LocalAuthExceptionCode.biometricLockout =>
          BiometricResult.lockedOut,
        _ => BiometricResult.cancelled,
      };
    } catch (e) {
      debugPrint('FinTrack: biometric auth failed: $e');
      return BiometricResult.unavailable;
    }
  }
}

enum BiometricStatus { unsupported, notEnrolled, ready }

enum BiometricResult { success, cancelled, notEnrolled, unavailable, lockedOut }

final securityServiceProvider =
    Provider<SecurityService>((ref) => SecurityService());

final biometricsAvailableProvider = FutureProvider<bool>(
  (ref) => ref.watch(securityServiceProvider).biometricsAvailable(),
);

final biometricStatusProvider = FutureProvider<BiometricStatus>(
  (ref) => ref.watch(securityServiceProvider).biometricStatus(),
);

final hasPinProvider = FutureProvider<bool>(
  (ref) => ref.watch(securityServiceProvider).hasPin(),
);

/// Lock state for the whole app.
///
/// The app locks on launch when a PIN exists, and again after the configured
/// idle period — the "verrouillage automatique après inactivité" of §10.2.
class LockState {
  const LockState({required this.locked, this.lastActive});
  final bool locked;
  final DateTime? lastActive;
}

class LockController extends Notifier<LockState> {
  @override
  LockState build() => const LockState(locked: true);

  void unlock() =>
      state = LockState(locked: false, lastActive: DateTime.now());

  void lock() => state = const LockState(locked: true);

  void touch() {
    if (!state.locked) {
      state = LockState(locked: false, lastActive: DateTime.now());
    }
  }

  /// Called when the app returns to the foreground.
  void onResume() {
    final settings = ref.read(settingsValueProvider);
    if (!settings.pinEnabled || state.locked) return;

    final minutes = settings.autoLockMinutes;
    if (minutes <= 0) {
      lock();
      return;
    }
    final last = state.lastActive;
    if (last == null ||
        DateTime.now().difference(last) >= Duration(minutes: minutes)) {
      lock();
    }
  }
}

final lockProvider =
    NotifierProvider<LockController, LockState>(LockController.new);
