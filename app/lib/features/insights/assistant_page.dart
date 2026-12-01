import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/insights/insights_engine.dart';
import '../../core/providers/feature_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/motion.dart';
import '../../shared/widgets/surfaces.dart';
import '../dashboard/dashboard_page.dart' show InsightCard;

/// The financial assistant (V3, §11.7).
///
/// Grouped by what the user should do about each observation — act now,
/// keep an eye on, or simply know — rather than by topic.
class AssistantPage extends ConsumerWidget {
  const AssistantPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(insightsProvider);
    final insights = async.value ?? const <Insight>[];

    final urgent = insights
        .where((i) =>
            i.tone == InsightTone.critical || i.tone == InsightTone.warning)
        .toList();
    final good = insights.where((i) => i.tone == InsightTone.positive).toList();
    final info = insights.where((i) => i.tone == InsightTone.info).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Assistant')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.xl, Gap.xxxl),
        children: [
          GradientPanel(
            gradient: const LinearGradient(
              colors: [Color(0xFF312E81), Color(0xFF6366F1), Color(0xFF0EA5E9)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            child: Row(
              children: [
                const FloatingIcon(
                  child: Icon(Icons.auto_awesome_rounded,
                      color: Colors.white, size: 34),
                ),
                const SizedBox(width: Gap.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        insights.isEmpty
                            ? 'Rien à signaler'
                            : urgent.isEmpty
                                ? 'Tout va bien'
                                : '${urgent.length} point${urgent.length > 1 ? 's' : ''} d’attention',
                        style: context.text.titleLarge
                            ?.copyWith(color: Colors.white),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Analyse faite sur ce téléphone, à partir de vos '
                        'seules données. Rien n’est envoyé ailleurs.',
                        style: context.text.bodySmall?.copyWith(
                            color: Colors.white.withValues(alpha: 0.82)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (async.isLoading && insights.isEmpty)
            const Padding(
              padding: EdgeInsets.all(Gap.xxxl),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (insights.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: Gap.xxl),
              child: EmptyState(
                icon: Icons.insights_rounded,
                title: 'Pas encore assez d’historique',
                message: 'Enregistrez vos opérations quelques semaines : '
                    'l’assistant repérera vos habitudes, vos frais et '
                    'les écarts à vos budgets.',
              ),
            ),
          ..._section(context, 'À traiter', urgent),
          ..._section(context, 'Bonnes nouvelles', good),
          ..._section(context, 'À savoir', info),
        ],
      ),
    );
  }

  List<Widget> _section(BuildContext context, String title, List<Insight> items) {
    if (items.isEmpty) return const [];
    return [
      SectionHeader(title,
          padding: const EdgeInsets.only(top: Gap.xxl, bottom: Gap.md)),
      for (var i = 0; i < items.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: Gap.md),
          child: StaggeredFadeIn(index: i, child: InsightCard(items[i])),
        ),
    ];
  }
}
