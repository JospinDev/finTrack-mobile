import 'dart:convert';
import 'dart:io';

import 'package:excel/excel.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../database/database.dart';
import '../database/enums.dart';
import '../ledger/ledger_queries.dart';
import '../ledger/views.dart';
import '../money/money.dart';
import '../money/money_format.dart';

enum ExportFormat {
  pdf('PDF', 'pdf', 'application/pdf'),
  excel('Excel', 'xlsx',
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'),
  csv('CSV', 'csv', 'text/csv');

  const ExportFormat(this.label, this.extension, this.mimeType);
  final String label;
  final String extension;
  final String mimeType;
}

/// Report export (§8.3): PDF to read or print, Excel to work with, CSV to
/// import anywhere.
///
/// All three are built from the same snapshot so they always agree, and
/// fees stay in their own column everywhere — exporting must not undo the
/// separation the rest of the app maintains (decision 4).
class ExportService {
  ExportService(this.db) : queries = LedgerQueries(db);

  final AppDatabase db;
  final LedgerQueries queries;

  Future<File> export({
    required ExportFormat format,
    required Period period,
    required String primaryCurrency,
  }) async {
    final data = await _snapshot(period, primaryCurrency);
    final bytes = switch (format) {
      ExportFormat.pdf => await _pdf(data),
      ExportFormat.excel => _excel(data),
      ExportFormat.csv => _csv(data),
    };

    final dir = await getTemporaryDirectory();
    final stamp =
        '${period.from.year}${period.from.month.toString().padLeft(2, '0')}';
    final file = File(p.join(
        dir.path, 'fintrack-rapport-$stamp.${format.extension}'));
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  // ───────────────────────────── Snapshot ─────────────────────────────────

  Future<_ExportData> _snapshot(Period period, String primary) async {
    final txs = (await queries
            .watchTransactions(from: period.from, to: period.to, limit: 100000)
            .first)
        .reversed
        .toList();

    // One summary per currency: amounts are never summed across currencies.
    final currencies = <String>{
      primary,
      for (final t in txs)
        for (final e in t.entries) e.currencyCode,
    };
    final summaries = <PeriodStats>[
      for (final c in currencies)
        await queries
            .watchPeriodStats(currencyCode: c, from: period.from, to: period.to)
            .first,
    ]..removeWhere((s) => s.txCount == 0 && s.currencyCode != primary);

    final categories = await queries
        .watchCategoryBreakdown(
            currencyCode: primary, from: period.from, to: period.to)
        .first;
    final wallets = await queries.watchWalletViews().first;

    return _ExportData(
      period: period,
      primary: primary,
      transactions: txs,
      summaries: summaries,
      categories: categories,
      wallets: wallets,
    );
  }

  // ─────────────────────────────── CSV ────────────────────────────────────

  static const _headers = [
    'Date',
    'Référence',
    'Type',
    'Statut',
    'Catégorie',
    'Portefeuille',
    'Destination',
    'Montant',
    'Frais',
    'Devise',
    'Description',
    'Tiers',
  ];

  List<List<Object?>> _rows(_ExportData d) => [
        for (final t in d.transactions)
          [
            _isoDate(t.date),
            t.row.reference,
            t.type.label,
            t.status.label,
            t.category?.name ?? '',
            t.sourceWallet?.name ?? '',
            t.type == TxType.transfer ? (t.destinationWallet?.name ?? '') : '',
            // Plain decimals, no grouping: spreadsheets must read them.
            t.type == TxType.fee ? 0 : t.principalAmount.asDouble,
            t.fee.asDouble,
            t.principalAmount.currencyCode,
            t.row.description ?? '',
            t.row.counterparty ?? '',
          ],
      ];

  List<int> _csv(_ExportData d) {
    String cell(Object? v) {
      final s = v?.toString() ?? '';
      // Semicolon separator and quoting, as French Excel expects.
      return s.contains(RegExp(r'[;"\n\r]')) ? '"${s.replaceAll('"', '""')}"' : s;
    }

    final buf = StringBuffer()..writeln(_headers.join(';'));
    for (final r in _rows(d)) {
      buf.writeln(r.map((v) => v is double
              ? v.toStringAsFixed(2).replaceAll('.', ',')
              : cell(v))
          .join(';'));
    }
    // BOM so Excel opens accented text as UTF-8 instead of mojibake.
    return [0xEF, 0xBB, 0xBF, ...utf8.encode(buf.toString())];
  }

  // ────────────────────────────── Excel ───────────────────────────────────

  List<int> _excel(_ExportData d) {
    final x = Excel.createExcel();
    final bold = CellStyle(bold: true);

    // Summary
    x.rename(x.getDefaultSheet()!, 'Résumé');
    final s = x['Résumé'];
    s.appendRow([TextCellValue('FinTrack — ${d.period.label}')]);
    s.appendRow([
      TextCellValue('Du ${_isoDate(d.period.from)} au ${_isoDate(d.period.to.subtract(const Duration(days: 1)))}'),
    ]);
    s.appendRow([]);
    s.appendRow([
      for (final h in ['Devise', 'Revenus', 'Dépenses', 'Frais', 'Solde net', 'Opérations'])
        TextCellValue(h),
    ]);
    _boldRow(s, s.maxRows - 1, 6, bold);
    for (final st in d.summaries) {
      s.appendRow([
        TextCellValue(st.currencyCode),
        DoubleCellValue(st.income.asDouble),
        DoubleCellValue(st.expense.asDouble),
        DoubleCellValue(st.fees.asDouble),
        DoubleCellValue(st.net.asDouble),
        IntCellValue(st.txCount),
      ]);
    }
    s.appendRow([]);
    s.appendRow([TextCellValue('Dépenses par catégorie (${d.primary})')]);
    _boldRow(s, s.maxRows - 1, 1, bold);
    for (final c in d.categories) {
      s.appendRow([TextCellValue(c.name), DoubleCellValue(c.amount.asDouble)]);
    }
    s.setColumnWidth(0, 26);

    // Operations
    final o = x['Opérations'];
    o.appendRow([for (final h in _headers) TextCellValue(h)]);
    _boldRow(o, 0, _headers.length, bold);
    for (final r in _rows(d)) {
      o.appendRow([
        for (final v in r)
          switch (v) {
            double n => DoubleCellValue(n),
            int n => IntCellValue(n),
            _ => TextCellValue(v?.toString() ?? ''),
          },
      ]);
    }
    for (var i = 0; i < _headers.length; i++) {
      o.setColumnWidth(i, i == 10 ? 34 : 16);
    }

    // Wallets
    final w = x['Portefeuilles'];
    w.appendRow([
      for (final h in ['Portefeuille', 'Propriétaire', 'Type', 'Devise', 'Solde'])
        TextCellValue(h),
    ]);
    _boldRow(w, 0, 5, bold);
    for (final wv in d.wallets) {
      w.appendRow([
        TextCellValue(wv.name),
        TextCellValue(wv.owner.fullName),
        TextCellValue(wv.type.label),
        TextCellValue(wv.row.currencyCode),
        DoubleCellValue(wv.balance.asDouble),
      ]);
    }
    w.setColumnWidth(0, 24);
    w.setColumnWidth(1, 20);

    x.setDefaultSheet('Résumé');
    return x.encode()!;
  }

  void _boldRow(Sheet s, int row, int cols, CellStyle style) {
    for (var c = 0; c < cols; c++) {
      s.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: row))
          .cellStyle = style;
    }
  }

  // ─────────────────────────────── PDF ────────────────────────────────────

  Future<List<int>> _pdf(_ExportData d) async {
    final doc = pw.Document(
      title: 'FinTrack — ${d.period.label}'.pdfSafe,
      author: 'FinTrack',
    );
    const ink = PdfColor.fromInt(0xFF0B1220);
    const muted = PdfColor.fromInt(0xFF64748B);
    const brand = PdfColor.fromInt(0xFF0F766E);
    const line = PdfColor.fromInt(0xFFE3E7ED);

    String m(Money v) => MoneyFormat.amount(v).pdfSafe;

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        header: (ctx) => pw.Container(
          padding: const pw.EdgeInsets.only(bottom: 12),
          decoration: const pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(color: line)),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('FinTrack',
                  style: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold, color: brand, fontSize: 14)),
              pw.Text('Rapport financier · ${d.period.label}'.pdfSafe,
                  style: const pw.TextStyle(color: muted, fontSize: 10)),
            ],
          ),
        ),
        footer: (ctx) => pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            'Page ${ctx.pageNumber}/${ctx.pagesCount} · généré le ${_isoDate(DateTime.now())}'
                .pdfSafe,
            style: const pw.TextStyle(color: muted, fontSize: 8),
          ),
        ),
        build: (ctx) => [
          pw.SizedBox(height: 12),
          pw.Text('Synthèse'.pdfSafe,
              style: pw.TextStyle(
                  fontSize: 18, fontWeight: pw.FontWeight.bold, color: ink)),
          pw.SizedBox(height: 4),
          pw.Text(
            'Les transferts internes ne sont comptés ni en revenus ni en '
                    'dépenses. Les frais sont isolés. Les devises ne sont '
                    'jamais additionnées entre elles.'
                .pdfSafe,
            style: const pw.TextStyle(color: muted, fontSize: 9),
          ),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headers: ['Devise', 'Revenus', 'Dépenses', 'Frais', 'Solde net']
                .map((h) => h.pdfSafe)
                .toList(),
            data: [
              for (final s in d.summaries)
                [s.currencyCode, m(s.income), m(s.expense), m(s.fees), m(s.net)],
            ],
            headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold, color: ink, fontSize: 10),
            headerDecoration:
                const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF1F3F6)),
            cellStyle: const pw.TextStyle(fontSize: 10),
            cellAlignments: {
              for (var i = 1; i < 5; i++) i: pw.Alignment.centerRight,
            },
            border: const pw.TableBorder(
                horizontalInside: pw.BorderSide(color: line, width: .5)),
          ),
          if (d.categories.isNotEmpty) ...[
            pw.SizedBox(height: 24),
            pw.Text('Dépenses par catégorie (${d.primary})'.pdfSafe,
                style: pw.TextStyle(
                    fontSize: 14, fontWeight: pw.FontWeight.bold, color: ink)),
            pw.SizedBox(height: 8),
            ..._categoryBars(d, m),
          ],
          pw.SizedBox(height: 24),
          pw.Text('Opérations (${d.transactions.length})'.pdfSafe,
              style: pw.TextStyle(
                  fontSize: 14, fontWeight: pw.FontWeight.bold, color: ink)),
          pw.SizedBox(height: 8),
          if (d.transactions.isEmpty)
            pw.Text('Aucune opération sur cette période.'.pdfSafe,
                style: const pw.TextStyle(color: muted))
          else
            pw.TableHelper.fromTextArray(
              headers: ['Date', 'Libellé', 'Portefeuille', 'Montant', 'Frais']
                  .map((h) => h.pdfSafe)
                  .toList(),
              data: [
                for (final t in d.transactions)
                  [
                    _isoDate(t.date),
                    '${t.title}${t.isVoided ? ' (annulée)' : ''}'.pdfSafe,
                    (t.sourceWallet?.name ?? '').pdfSafe,
                    t.type == TxType.fee
                        ? '-'
                        : '${t.type.isOutflow ? '- ' : t.type.isInflow ? '+ ' : ''}${m(t.principalAmount)}',
                    t.fee.isPositive ? m(t.fee) : '',
                  ],
              ],
              headerStyle: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold, color: ink, fontSize: 9),
              headerDecoration:
                  const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF1F3F6)),
              cellStyle: const pw.TextStyle(fontSize: 8.5),
              cellAlignments: {
                3: pw.Alignment.centerRight,
                4: pw.Alignment.centerRight,
              },
              columnWidths: {
                0: const pw.FixedColumnWidth(58),
                1: const pw.FlexColumnWidth(3),
                2: const pw.FlexColumnWidth(2),
                3: const pw.FixedColumnWidth(78),
                4: const pw.FixedColumnWidth(56),
              },
              border: const pw.TableBorder(
                  horizontalInside: pw.BorderSide(color: line, width: .5)),
            ),
        ],
      ),
    );
    return doc.save();
  }

  List<pw.Widget> _categoryBars(_ExportData d, String Function(Money) m) {
    final total = d.categories.fold(0, (s, c) => s + c.amount.minor);
    return [
      for (final c in d.categories.take(10))
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 6),
          child: pw.Row(
            children: [
              pw.SizedBox(
                width: 120,
                child: pw.Text(c.name.pdfSafe,
                    style: const pw.TextStyle(fontSize: 9)),
              ),
              pw.Expanded(
                child: () {
                  // The pdf package has no FractionallySizedBox: two flexes
                  // in a 1000-unit row draw the same proportional bar.
                  final filled = total == 0
                      ? 0
                      : (c.amount.minor / total * 1000).round().clamp(0, 1000);
                  return pw.Container(
                    height: 8,
                    color: const PdfColor.fromInt(0xFFF1F3F6),
                    child: pw.Row(children: [
                      if (filled > 0)
                        pw.Expanded(
                          flex: filled,
                          child: pw.Container(
                              color: PdfColor.fromInt(c.color.toARGB32())),
                        ),
                      if (filled < 1000)
                        pw.Expanded(flex: 1000 - filled, child: pw.SizedBox()),
                    ]),
                  );
                }(),
              ),
              pw.SizedBox(
                width: 90,
                child: pw.Text(m(c.amount),
                    textAlign: pw.TextAlign.right,
                    style: const pw.TextStyle(fontSize: 9)),
              ),
            ],
          ),
        ),
    ];
  }

  static String _isoDate(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

class _ExportData {
  const _ExportData({
    required this.period,
    required this.primary,
    required this.transactions,
    required this.summaries,
    required this.categories,
    required this.wallets,
  });

  final Period period;
  final String primary;
  final List<TxView> transactions;
  final List<PeriodStats> summaries;
  final List<CategorySlice> categories;
  final List<WalletView> wallets;
}

extension on String {
  /// The PDF standard fonts cover Latin-1 only (U+0000–U+00FF). Anything
  /// outside — the narrow no-break space used as thousands separator, curly
  /// quotes, arrows — would abort the whole document, so it is mapped to the
  /// nearest Latin-1 equivalent.
  String get pdfSafe {
    final b = StringBuffer();
    for (final r in runes) {
      if (r <= 0xFF) {
        b.writeCharCode(r);
        continue;
      }
      b.write(switch (r) {
        0x202F || 0x2009 || 0x2007 => ' ',
        0x2018 || 0x2019 || 0x201B => "'",
        0x201C || 0x201D => '"',
        0x2013 || 0x2014 || 0x2212 => '-',
        0x2026 => '...',
        0x2192 => '->',
        0x2022 => '*',
        0x20AC => 'EUR',
        _ => '?',
      });
    }
    return b.toString();
  }
}
