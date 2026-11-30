import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/ids.dart';
import '../../shared/widgets/form_fields.dart';
import '../../shared/widgets/pickers.dart';
import '../../shared/widgets/surfaces.dart';

/// Create or edit a person (§5).
///
/// A person here is an owner of money, not a user account — the spec is
/// explicit about that, so the sheet asks for nothing that would imply a
/// login.
Future<PersonRow?> showPersonFormSheet(
  BuildContext context,
  WidgetRef ref, {
  PersonRow? existing,
}) =>
    showModalBottomSheet<PersonRow>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(ctx).bottom,
        ),
        child: _PersonForm(existing: existing),
      ),
    );

class _PersonForm extends ConsumerStatefulWidget {
  const _PersonForm({this.existing});
  final PersonRow? existing;

  @override
  ConsumerState<_PersonForm> createState() => _PersonFormState();
}

class _PersonFormState extends ConsumerState<_PersonForm> {
  late final _name = TextEditingController(text: widget.existing?.fullName ?? '');
  late final _phone = TextEditingController(text: widget.existing?.phone ?? '');
  late final _relation =
      TextEditingController(text: widget.existing?.relation ?? '');
  late final _description =
      TextEditingController(text: widget.existing?.description ?? '');

  late String _colorId = widget.existing?.colorId ?? 'teal';
  bool _saving = false;
  String? _nameError;

  bool get _isEdit => widget.existing != null;

  static const _relationSuggestions = [
    'Moi-même',
    'Mon frère',
    'Ma sœur',
    'Mon père',
    'Ma mère',
    'Mon épouse',
    'Mon époux',
    'Mon enfant',
    'Un ami',
    'Un associé',
  ];

  @override
  void dispose() {
    for (final c in [_name, _phone, _relation, _description]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = FinColors.paletteById(_colorId);

    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    gradient: palette.gradient,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    _name.text.trim().isEmpty
                        ? '?'
                        : initialsOf(_name.text),
                    style: context.text.titleMedium
                        ?.copyWith(color: Colors.white),
                  ),
                ),
                const SizedBox(width: Gap.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isEdit ? 'Modifier la personne' : 'Nouvelle personne',
                        style: context.text.titleLarge,
                      ),
                      Text(
                        'Un propriétaire d’argent, pas un compte utilisateur.',
                        style: context.text.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: Gap.xxl),
            FinTextField
            (
              controller: _name,
              label: 'Nom complet',
              icon: Icons.person_outline_rounded,
              autofocus: !_isEdit,
              errorText: _nameError,
              onChanged: (_) => setState(() => _nameError = null),
            ),
            const SizedBox(height: Gap.md),
            FinTextField(
              controller: _relation,
              label: 'Relation (facultatif)',
              hint: 'Mon frère, ma mère…',
              icon: Icons.favorite_outline_rounded,
            ),
            const SizedBox(height: Gap.sm),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final s in _relationSuggestions)
                    Padding(
                      padding: const EdgeInsets.only(right: Gap.sm),
                      child: ActionChip(
                        label: Text(s),
                        onPressed: () => setState(() => _relation.text = s),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: Gap.md),
            FinTextField(
              controller: _phone,
              label: 'Téléphone (facultatif)',
              icon: Icons.phone_outlined,
              keyboardType: TextInputType.phone,
              textCapitalization: TextCapitalization.none,
            ),
            const SizedBox(height: Gap.md),
            FinTextField(
              controller: _description,
              label: 'Description (facultatif)',
              maxLines: 2,
              icon: Icons.notes_rounded,
            ),
            const SizedBox(height: Gap.xl),
            MicroLabel('Couleur'),
            const SizedBox(height: Gap.sm),
            SizedBox(
              height: 46,
              child: PaletteSelector(
                selectedId: _colorId,
                onSelect: (id) => setState(() => _colorId = id),
                palettes: [
                  for (final p in FinColors.walletPalettes)
                    (id: p.id, gradient: p.gradient, label: p.label),
                ],
              ),
            ),
            const SizedBox(height: Gap.xxl),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2.2, color: Colors.white),
                    )
                  : Text(_isEdit ? 'Enregistrer' : 'Ajouter'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _nameError = 'Le nom est obligatoire.');
      return;
    }
    setState(() => _saving = true);

    final db = ref.read(databaseProvider);
    final now = DateTime.now();

    try {
      if (_isEdit) {
        await (db.update(db.persons)
              ..where((p) => p.id.equals(widget.existing!.id)))
            .write(
          PersonsCompanion(
            fullName: Value(_name.text.trim()),
            phone: Value(_nullable(_phone.text)),
            relation: Value(_nullable(_relation.text)),
            description: Value(_nullable(_description.text)),
            colorId: Value(_colorId),
            updatedAt: Value(now),
          ),
        );
        await db.logAudit(
          entity: 'person',
          entityId: widget.existing!.id,
          action: 'edit',
          oldValue: widget.existing!.fullName,
          newValue: _name.text.trim(),
        );
        if (!mounted) return;
        Navigator.of(context).pop(
          widget.existing!.copyWith(
            fullName: _name.text.trim(),
            colorId: _colorId,
          ),
        );
      } else {
        final count = (ref.read(personsProvider).value ?? const []).length;
        final row = PersonRow(
          id: Ids.newId(),
          fullName: _name.text.trim(),
          phone: _nullable(_phone.text),
          relation: _nullable(_relation.text),
          description: _nullable(_description.text),
          colorId: _colorId,
          isSelf: false,
          isArchived: false,
          sortOrder: count,
          createdAt: now,
          updatedAt: now,
        );
        await db.into(db.persons).insert(row);
        await db.logAudit(
          entity: 'person',
          entityId: row.id,
          action: 'create',
          newValue: row.fullName,
        );
        if (!mounted) return;
        Navigator.of(context).pop(row);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Enregistrement impossible : $e')),
      );
    }
  }

  static String? _nullable(String s) => s.trim().isEmpty ? null : s.trim();
}
