import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../database/database.dart';
import '../utils/ids.dart';

/// Receipts and proofs attached to operations (§11.1, V2).
///
/// Photos are copied into the app's private storage — never left in the
/// gallery cache, where they could vanish or be seen by other apps — and
/// downscaled so a year of receipts does not fill an entry-level phone.
class AttachmentStore {
  AttachmentStore(this.db);

  final AppDatabase db;
  final _picker = ImagePicker();

  /// Opens the camera or the gallery. Returns null when the user cancels.
  Future<XFile?> pick(ImageSource source) => _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 78,
      );

  /// Copies picked files into private storage and links them to [txId].
  Future<void> attach(String txId, List<XFile> files) async {
    if (files.isEmpty) return;
    final dir = await _dirFor(txId);
    for (final f in files) {
      final ext = p.extension(f.path).isEmpty ? '.jpg' : p.extension(f.path);
      final dest = p.join(dir.path, '${Ids.newId()}$ext');
      await File(f.path).copy(dest);
      await db.into(db.attachments).insert(AttachmentsCompanion.insert(
            id: Ids.newId(),
            transactionId: txId,
            filePath: dest,
            mimeType: Value(f.mimeType ?? 'image/jpeg'),
            sizeBytes: Value(await File(dest).length()),
          ));
    }
    await db.logAudit(
      entity: 'attachment',
      entityId: txId,
      action: 'create',
      newValue: '${files.length} justificatif(s)',
    );
  }

  /// A receipt is supporting material, not a financial record: it can be
  /// removed, but the removal is still logged.
  Future<void> remove(AttachmentRow row) async {
    final f = File(row.filePath);
    if (await f.exists()) await f.delete();
    await (db.delete(db.attachments)..where((a) => a.id.equals(row.id))).go();
    await db.logAudit(
      entity: 'attachment',
      entityId: row.transactionId,
      action: 'delete',
      oldValue: p.basename(row.filePath),
    );
  }

  Future<Directory> _dirFor(String txId) async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'attachments', txId));
    await dir.create(recursive: true);
    return dir;
  }
}
