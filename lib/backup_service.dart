import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';

import 'piggy_repository.dart';
import 'price_api.dart';

class BackupService {
  const BackupService(this._repository);

  final PiggyRepository _repository;

  /// Exports all local data to a user-chosen location via Storage Access
  /// Framework (SAF), so the backup file survives APK uninstallation.
  /// Returns `true` if saved, `false` if the user cancelled.
  Future<bool> exportBackup() async {
    final jsonString = await _repository.exportBackupJson();
    final bytes = utf8.encode(jsonString);
    final now = DateTime.now();
    final stamp =
        '${now.year.toString().padLeft(4, '0')}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    final fileName = 'piggylog_backup_$stamp.json';

    final savedPath = await FilePicker.saveFile(
      dialogTitle: 'Simpan Cadangan PiggyLog',
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: ['json'],
      bytes: bytes,
    );
    return savedPath != null;
  }

  /// Lets the user pick a previously exported `.json` backup file and restores
  /// all data into the local database.
  /// Returns `true` if restored, `false` if the user cancelled.
  Future<bool> restoreBackup() async {
    final result = await FilePicker.pickFiles(
      dialogTitle: 'Pilih File Cadangan PiggyLog',
      type: FileType.custom,
      allowedExtensions: ['json'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) {
      return false;
    }

    final file = result.files.first;
    String jsonString;
    if (file.bytes != null) {
      jsonString = utf8.decode(file.bytes!);
    } else if (file.path != null) {
      jsonString = await File(file.path!).readAsString();
    } else {
      throw const ApiException('Tidak dapat membaca file cadangan.');
    }

    await _repository.restoreBackupJson(jsonString);
    return true;
  }
}
