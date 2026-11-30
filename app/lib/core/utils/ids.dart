import 'dart:math';

import 'package:uuid/uuid.dart';

class Ids {
  const Ids._();
  static const _uuid = Uuid();
  static final _rnd = Random.secure();

  static String newId() => _uuid.v4();

  /// Human-facing transaction reference, unique per row (§20 "double
  /// transaction" risk). Shape: `TX-26B4K9-7F2Q`.
  static String reference({DateTime? at}) {
    final d = at ?? DateTime.now();
    final stamp = _base36(
      (d.millisecondsSinceEpoch ~/ 1000) % 2176782336,
    ).padLeft(6, '0').toUpperCase();
    final salt = List.generate(4, (_) => _alphabet[_rnd.nextInt(_alphabet.length)]).join();
    return 'TX-$stamp-$salt';
  }

  static const _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  static String _base36(int v) => v.toRadixString(36);
}
