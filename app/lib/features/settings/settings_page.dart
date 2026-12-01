import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money/currency.dart';
import '../../core/money/money.dart';
import '../../core/money/money_format.dart';
import '../../core/providers/app_providers.dart';
import '../../core/security/security_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/form_fields.dart';
import '../../shared/widgets/pickers.dart';
import '../../shared/widgets/surfaces.dart';
import 'lock_screen.dart';

/// General preferences (§15 "App Settings").
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsValueProvider);
    final notifier = ref.read(settingsProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('Paramètres')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Gap.xxxl),
        children: [
          const SectionHeader(
            'Devise de référence',
            subtitle: 'Utilisée pour les totaux et les rapports.',
            padding: EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.md, Gap.md),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
            child: PickerRow(
              label: 'Devise principale',
              value:
                  '${settings.primaryCurrency} · ${Currencies.of(settings.primaryCurrency).name}',
              icon: Icons.payments_outlined,
              onTap: () async {
                final c = await pickCurrency(context,
                    selectedCode: settings.primaryCurrency);
                if (c != null) await notifier.setPrimaryCurrency(c.code);
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.md, Gap.xl, 0),
            child: FinCard(
              color: context.c.surfaceContainerHighest,
              border: false,
              child: Row(
                children: [
                  Icon(Icons.info_outline_rounded,
                      size: 18, color: context.c.onSurfaceVariant),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: Text(
                      'Les soldes d’autres devises ne sont jamais additionnés '
                      'automatiquement à ce total : ils sont affichés à part, '
                      'ou convertis avec un taux daté que vous enregistrez.',
                      style: context.text.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SectionHeader('Apparence'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
            child: SegmentedChoice<ThemeMode>(
              values: const [ThemeMode.system, ThemeMode.light, ThemeMode.dark],
              selected: settings.themeMode,
              labelOf: (m) => switch (m) {
                ThemeMode.system => 'Système',
                ThemeMode.light => 'Clair',
                ThemeMode.dark => 'Sombre',
              },
              iconOf: (m) => switch (m) {
                ThemeMode.system => Icons.brightness_auto_rounded,
                ThemeMode.light => Icons.light_mode_rounded,
                ThemeMode.dark => Icons.dark_mode_rounded,
              },
              onChanged: notifier.setThemeMode,
            ),
          ),

          const SectionHeader('Confidentialité de l’affichage'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
            child: FinCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _switchRow(
                    context,
                    icon: Icons.visibility_off_rounded,
                    title: 'Masquer les montants à l’ouverture',
                    subtitle:
                        'Les soldes sont cachés à chaque lancement et '
                        's’affichent sur simple appui.',
                    value: settings.hideBalancesByDefault,
                    onChanged: notifier.setHideBalances,
                  ),
                ],
              ),
            ),
          ),

          const SectionHeader('Format'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
            child: FinCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MicroLabel('Aperçu'),
                  const SizedBox(height: Gap.sm),
                  Text(
                    MoneyFormat.amount(
                      Money(
                        1850000 *
                            Currencies.of(settings.primaryCurrency).scale,
                        settings.primaryCurrency,
                      ),
                    ),
                    style: context.text.headlineSmall?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: Gap.xs),
                  Text(
                    'Les montants sont stockés en unités entières, jamais en '
                    'nombres à virgule flottante : aucun arrondi ne peut '
                    'altérer un solde.',
                    style: context.text.bodySmall,
                  ),
                ],
              ),
            ),
          ),

          const SectionHeader('Maintenance'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
            child: FinCard(
              onTap: () => _recompute(context, ref),
              child: Row(
                children: [
                  IconChip(Icons.calculate_rounded, size: 40, iconSize: 19),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Recalculer tous les soldes',
                            style: context.text.titleSmall),
                        Text(
                          'Reconstruit chaque solde à partir des écritures.',
                          style: context.text.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _switchRow(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) =>
      Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: Gap.lg, vertical: Gap.sm),
        child: Row(
          children: [
            IconChip(icon, size: 40, iconSize: 19),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: context.text.titleSmall),
                  Text(subtitle, style: context.text.bodySmall),
                ],
              ),
            ),
            Switch(value: value, onChanged: onChanged),
          ],
        ),
      );

  Future<void> _recompute(BuildContext context, WidgetRef ref) async {
    final changed = await ref.read(ledgerProvider).recomputeAllBalances();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          changed == 0
              ? 'Tous les soldes étaient déjà exacts.'
              : '$changed solde${changed > 1 ? 's' : ''} recalculé${changed > 1 ? 's' : ''}.',
        ),
      ),
    );
  }
}

/// Security settings (§10.1, §10.2).
class SecurityPage extends ConsumerStatefulWidget {
  const SecurityPage({super.key});

  @override
  ConsumerState<SecurityPage> createState() => _SecurityPageState();
}

class _SecurityPageState extends ConsumerState<SecurityPage>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Coming back from the system fingerprint settings: the user may have
  /// just enrolled one, so the status is re-read.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(biometricStatusProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsValueProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final hasPin = ref.watch(hasPinProvider).value ?? false;
    final status = ref.watch(biometricStatusProvider).value;

    return Scaffold(
      appBar: AppBar(title: const Text('Sécurité')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Gap.xxxl),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.xl, 0),
            child: FinCard(
              color: hasPin
                  ? context.incomeColor.withValues(alpha: 0.08)
                  : context.feeColor.withValues(alpha: 0.08),
              border: false,
              padding: const EdgeInsets.all(Gap.xl),
              child: Row(
                children: [
                  IconChip(
                    hasPin ? Icons.verified_user_rounded : Icons.warning_rounded,
                    color: hasPin ? context.incomeColor : context.feeColor,
                    size: 46,
                    iconSize: 22,
                  ),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          hasPin ? 'Application protégée' : 'Aucune protection',
                          style: context.text.titleSmall,
                        ),
                        Text(
                          hasPin
                              ? 'Un code est exigé à chaque ouverture.'
                              : 'Vos données financières sont accessibles à '
                                  'quiconque ouvre cet appareil.',
                          style: context.text.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SectionHeader('Verrouillage'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
            child: FinCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: Gap.lg, vertical: Gap.sm),
                    child: Row(
                      children: [
                        IconChip(Icons.pin_rounded, size: 40, iconSize: 19),
                        const SizedBox(width: Gap.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Code PIN', style: context.text.titleSmall),
                              Text(
                                hasPin
                                    ? 'Code à 4 chiffres configuré'
                                    : 'Non configuré',
                                style: context.text.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: settings.pinEnabled && hasPin,
                          onChanged: (v) async {
                            if (v) {
                              await showPinSetup(context);
                            } else {
                              final ok = await _confirmDisable(context);
                              if (ok == true) {
                                await ref
                                    .read(securityServiceProvider)
                                    .clearPin();
                                await notifier.setPinEnabled(false);
                                await notifier.setBiometricsEnabled(false);
                                ref.invalidate(hasPinProvider);
                              }
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  if (hasPin) ...[
                    Padding(
                      padding: const EdgeInsets.only(left: 68),
                      child:
                          Divider(color: context.c.outlineVariant, height: 1),
                    ),
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: Gap.lg),
                      leading: const IconChip(Icons.password_rounded,
                          size: 40, iconSize: 19),
                      title: const Text('Changer le code'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => showPinSetup(context),
                    ),
                  ],
                  Padding(
                    padding: const EdgeInsets.only(left: 68),
                    child: Divider(color: context.c.outlineVariant, height: 1),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: Gap.lg, vertical: Gap.sm),
                    child: Row(
                      children: [
                        IconChip(Icons.fingerprint_rounded,
                            size: 40, iconSize: 19),
                        const SizedBox(width: Gap.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Biométrie',
                                  style: context.text.titleSmall),
                              Text(
                                !hasPin
                                    ? 'Configurez d\u2019abord un code PIN'
                                    : switch (status) {
                                        BiometricStatus.unsupported =>
                                          'Aucun capteur compatible sur ce t\u00E9l\u00E9phone',
                                        BiometricStatus.notEnrolled =>
                                          'Aucune empreinte enregistr\u00E9e dans Android',
                                        BiometricStatus.ready =>
                                          settings.biometricsEnabled
                                              ? 'Activ\u00E9e \u00E0 l\u2019ouverture'
                                              : 'Empreinte ou reconnaissance faciale',
                                        null => 'V\u00E9rification\u2026',
                                      },
                                style: context.text.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: settings.biometricsEnabled,
                          // Enabled whenever a PIN exists: tapping it on a
                          // phone with no fingerprint leads to the system
                          // enrolment screen instead of doing nothing.
                          onChanged: hasPin && status != BiometricStatus.unsupported
                              ? (v) => _toggleBiometrics(v, notifier)
                              : null,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SectionHeader(
            'Verrouillage automatique',
            subtitle: 'Délai d’inactivité avant de redemander le code.',
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
            child: SegmentedChoice<int>(
              values: const [0, 1, 2, 5, 15],
              selected: settings.autoLockMinutes,
              labelOf: (m) => m == 0 ? 'Immédiat' : '$m min',
              onChanged: notifier.setAutoLockMinutes,
            ),
          ),

          const SectionHeader('Ce que FinTrack protège'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
            child: FinCard(
              child: Column(
                children: [
                  _bullet(context, Icons.phone_android_rounded,
                      'Toutes vos données restent sur cet appareil, dans une '
                      'base locale. Aucun serveur ne les reçoit.'),
                  _bullet(context, Icons.key_rounded,
                      'Votre code n’est jamais stocké : seule une empreinte '
                      'cryptographique salée est conservée dans le coffre '
                      'sécurisé du système.'),
                  _bullet(context, Icons.visibility_off_rounded,
                      'Les numéros de compte sont masqués dans les listes et '
                      'affichés uniquement sur demande.'),
                  _bullet(context, Icons.history_rounded,
                      'Aucune opération validée n’est supprimée '
                      'silencieusement : elle est annulée ou contre-passée, '
                      'avec un motif.',
                      last: true),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleBiometrics(
    bool enable,
    AppSettingsNotifier notifier,
  ) async {
    if (!enable) {
      await notifier.setBiometricsEnabled(false);
      return;
    }
    final security = ref.read(securityServiceProvider);
    final status = await security.biometricStatus();
    if (!mounted) return;

    if (status == BiometricStatus.notEnrolled) {
      await _askToEnroll(security);
      return;
    }
    if (status == BiometricStatus.unsupported) {
      _snack('Ce t\u00E9l\u00E9phone n\u2019a pas de capteur biom\u00E9trique compatible.');
      return;
    }

    // Ready: prove the sensor works with this user before trusting it to
    // unlock the app. This is the system fingerprint dialog.
    final result = await security.authenticateWithBiometrics(
      reason: 'Posez votre doigt pour activer le d\u00E9verrouillage par empreinte',
    );
    if (!mounted) return;
    switch (result) {
      case BiometricResult.success:
        await notifier.setBiometricsEnabled(true);
        _snack('Empreinte activ\u00E9e : elle d\u00E9verrouillera FinTrack.');
      case BiometricResult.notEnrolled:
        await _askToEnroll(security);
      case BiometricResult.lockedOut:
        _snack('Trop d\u2019essais. D\u00E9verrouillez le t\u00E9l\u00E9phone avec son code, puis r\u00E9essayez.');
      case BiometricResult.unavailable:
        _snack('Le capteur est indisponible pour le moment.');
      case BiometricResult.cancelled:
        break;
    }
  }

  Future<void> _askToEnroll(SecurityService security) async {
    final open = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.fingerprint_rounded, size: 36),
        title: const Text('Aucune empreinte enregistr\u00E9e'),
        content: const Text(
          'Ce t\u00E9l\u00E9phone n\u2019a pas encore d\u2019empreinte. Android r\u00E9serve leur '
          'enregistrement \u00E0 ses propres r\u00E9glages : aucune application ne peut '
          'le faire elle-m\u00EAme.\n\nAjoutez une empreinte dans les r\u00E9glages, '
          'puis revenez ici pour l\u2019activer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Plus tard'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(ctx).pop(true),
            icon: const Icon(Icons.settings_rounded, size: 18),
            label: const Text('Ouvrir les r\u00E9glages'),
          ),
        ],
      ),
    );
    if (open == true) {
      final opened = await security.openBiometricEnrollment();
      if (!opened && mounted) {
        _snack('Ouvrez R\u00E9glages \u203A S\u00E9curit\u00E9 \u203A Empreintes pour en ajouter une.');
      }
    }
  }

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Widget _bullet(BuildContext context, IconData icon, String text,
          {bool last = false}) =>
      Padding(
        padding: EdgeInsets.only(bottom: last ? 0 : Gap.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 17, color: context.c.primary),
            const SizedBox(width: Gap.md),
            Expanded(child: Text(text, style: context.text.bodySmall)),
          ],
        ),
      );

  Future<bool?> _confirmDisable(BuildContext context) => showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Désactiver la protection ?'),
          content: const Text(
            'N’importe qui pourra consulter vos portefeuilles, vos soldes '
            'et vos opérations en ouvrant l’application.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Conserver'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: FilledButton.styleFrom(
                  backgroundColor: ctx.c.error),
              child: const Text('Désactiver'),
            ),
          ],
        ),
      );
}
