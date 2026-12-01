import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/database/enums.dart';
import '../../core/export/export_service.dart';
import '../../core/ledger/ledger_queries.dart';
import '../../core/providers/app_providers.dart';
import '../../core/providers/feature_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/form_fields.dart';
import '../../shared/widgets/surfaces.dart';

/// Report export (§8.3): choose a period and a format, then hand the file to
/// the system share sheet (WhatsApp, Gmail, Drive, files…).
Future<void> showExportSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _ExportSheet(),
    );

class _ExportSheet extends ConsumerStatefulWidget {
  const _ExportSheet();

  @override
  ConsumerState<_ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends ConsumerState<_ExportSheet> {
  late ReportRange _range = ref.read(reportRangeProvider);
  ExportFormat? _busy;
  String? _error;

  @override
  Widget build(BuildContext context) {
    final period = Period.of(_range);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Exporter un rapport', style: context.text.titleLarge),
          Text(period.label, style: context.text.bodySmall),
          const SizedBox(height: Gap.lg),
          SegmentedChoice<ReportRange>(
            values: const [
              ReportRange.month,
              ReportRange.year,
              ReportRange.all,
            ],
            selected: _range == ReportRange.day || _range == ReportRange.week
                ? ReportRange.month
                : _range,
            labelOf: (r) => r.label,
            onChanged: (r) => setState(() => _range = r),
          ),
          const SizedBox(height: Gap.lg),
          for (final f in ExportFormat.values)
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.sm),
              child: FinCard(
                onTap: _busy == null ? () => _export(f) : null,
                padding: const EdgeInsets.all(Gap.md),
                child: Row(
                  children: [
                    IconChip(
                      switch (f) {
                        ExportFormat.pdf => Icons.picture_as_pdf_rounded,
                        ExportFormat.excel => Icons.grid_on_rounded,
                        ExportFormat.csv => Icons.table_rows_rounded,
                      },
                      color: switch (f) {
                        ExportFormat.pdf => context.expenseColor,
                        ExportFormat.excel => context.incomeColor,
                        ExportFormat.csv => context.c.secondary,
                      },
                    ),
                    const SizedBox(width: Gap.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(f.label, style: context.text.titleSmall),
                          Text(
                            switch (f) {
                              ExportFormat.pdf =>
                                'Synthèse, catégories et opérations, prêt à imprimer',
                              ExportFormat.excel =>
                                'Trois feuilles : résumé, opérations, portefeuilles',
                              ExportFormat.csv =>
                                'Toutes les opérations, importable partout',
                            },
                            style: context.text.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    if (_busy == f)
                      const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.2),
                      )
                    else
                      const Icon(Icons.ios_share_rounded, size: 20),
                  ],
                ),
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: Gap.sm),
              child: Text(_error!,
                  style: context.text.bodySmall
                      ?.copyWith(color: context.c.error)),
            ),
        ],
      ),
    );
  }

  Future<void> _export(ExportFormat format) async {
    setState(() {
      _busy = format;
      _error = null;
    });
    try {
      final file = await ref.read(exportServiceProvider).export(
            format: format,
            period: Period.of(_range),
            primaryCurrency: ref.read(primaryCurrencyProvider),
          );
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: format.mimeType)],
          subject: 'Rapport FinTrack — ${Period.of(_range).label}',
        ),
      );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = null;
          _error = 'Export impossible : $e';
        });
      }
    }
  }
}
