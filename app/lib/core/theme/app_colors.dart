import 'package:flutter/material.dart';

/// FinTrack design tokens.
///
/// The palette is built around a deep "ink" navy for trust, a teal/emerald
/// accent for positive money movement, and a warm coral for outflows.
/// Every token exists in a light and a dark variant so the whole app reads as
/// one system in either theme.
class FinColors {
  const FinColors._();

  // ── Brand ────────────────────────────────────────────────────────────────
  static const brand = Color(0xFF0F766E); // teal-700
  static const brandBright = Color(0xFF14B8A6); // teal-500
  static const brandSoft = Color(0xFF99F6E4); // teal-200
  static const accent = Color(0xFF6366F1); // indigo-500
  static const accentSoft = Color(0xFFC7D2FE);

  // ── Semantic ─────────────────────────────────────────────────────────────
  static const income = Color(0xFF16A34A);
  static const incomeDark = Color(0xFF4ADE80);
  static const expense = Color(0xFFE11D48);
  static const expenseDark = Color(0xFFFB7185);
  static const fee = Color(0xFFD97706);
  static const feeDark = Color(0xFFFBBF24);
  static const transfer = Color(0xFF0EA5E9);
  static const transferDark = Color(0xFF38BDF8);

  // ── Light surfaces ───────────────────────────────────────────────────────
  static const lightBg = Color(0xFFF6F7F9);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightSurfaceAlt = Color(0xFFF1F3F6);
  static const lightBorder = Color(0xFFE3E7ED);
  static const lightInk = Color(0xFF0B1220);
  static const lightInkMuted = Color(0xFF64748B);

  // ── Dark surfaces ────────────────────────────────────────────────────────
  static const darkBg = Color(0xFF070B14);
  static const darkSurface = Color(0xFF101828);
  static const darkSurfaceAlt = Color(0xFF18212F);
  static const darkBorder = Color(0xFF263040);
  static const darkInk = Color(0xFFF8FAFC);
  static const darkInkMuted = Color(0xFF94A3B8);

  /// Curated gradient presets for wallet cards. Users pick one of these so
  /// cards always look designed rather than randomly coloured.
  static const walletPalettes = <WalletPalette>[
    WalletPalette('ocean', 'Océan', Color(0xFF0E5C7C), Color(0xFF176B87)),
    WalletPalette('violet', 'Violet', Color(0xFF4C3594), Color(0xFF6046A8)),
    WalletPalette('emerald', 'Émeraude', Color(0xFF065F46), Color(0xFF10B981)),
    WalletPalette('sunset', 'Crépuscule', Color(0xFF9A3412), Color(0xFFEA580C)),
    WalletPalette('rose', 'Rose', Color(0xFF9F1239), Color(0xFFE11D48)),
    WalletPalette('indigo', 'Indigo', Color(0xFF312E81), Color(0xFF4F46E5)),
    WalletPalette('slate', 'Graphite', Color(0xFF111827), Color(0xFF374151)),
    WalletPalette('gold', 'Or', Color(0xFF854D0E), Color(0xFFCA8A04)),
    WalletPalette('teal', 'Turquoise', Color(0xFF0F766E), Color(0xFF14B8A6)),
    WalletPalette('cobalt', 'Cobalt', Color(0xFF1E3A8A), Color(0xFF2563EB)),
  ];

  static WalletPalette paletteById(String? id) => walletPalettes.firstWhere(
        (p) => p.id == id,
        orElse: () => walletPalettes.first,
      );

  /// Deterministic, evenly-spread colours for category charts.
  static const categorical = <Color>[
    Color(0xFF14B8A6),
    Color(0xFF6366F1),
    Color(0xFFF59E0B),
    Color(0xFFE11D48),
    Color(0xFF0EA5E9),
    Color(0xFF8B5CF6),
    Color(0xFF22C55E),
    Color(0xFFEC4899),
    Color(0xFF64748B),
    Color(0xFFCA8A04),
  ];
}

class WalletPalette {
  const WalletPalette(this.id, this.label, this.start, this.end);
  final String id;
  final String label;
  final Color start;
  final Color end;

  LinearGradient get gradient => LinearGradient(
        colors: [start, end],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );
}
