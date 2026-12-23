import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_sqlcipher/sqflite.dart' as sqlcipher;

/// Returns `true` when the file starts with the plaintext SQLite magic header.
Future<bool> isPlaintextSqliteFile(File file) async {
  if (!await file.exists()) return false;
  final raf = await file.open();
  try {
    final header = await raf.read(16);
    if (header.length < 15) return false;
    const magic = 'SQLite format 3';
    for (var i = 0; i < magic.length; i++) {
      if (header[i] != magic.codeUnitAt(i)) return false;
    }
    return true;
  } finally {
    await raf.close();
  }
}

/// Opens the persistent SQLCipher-encrypted database on Android/iOS.
///
/// If an existing plaintext `artha_local.db` is found from an older app build,
/// migrates it safely into `artha_local_enc.db` using `sqlcipher_export`,
/// verifies every core table row count matches, and deletes the plaintext file
/// (plus WAL/SHM sidecars) ONLY after verification succeeds.
Future<Database> openEncryptedLocalDatabase({
  required String password,
  required int schemaVersion,
  required Future<void> Function(Database db) onConfigure,
  required Future<void> Function(Database db, int version) onCreate,
  required Future<void> Function(Database db, int oldVersion, int newVersion)
      onUpgrade,
  String? pathOverride,
}) async {
  final dir = await sqlcipher.getDatabasesPath();
  final encPath = pathOverride ?? p.join(dir, 'artha_local_enc.db');
  final legacyPath = pathOverride != null
      ? '${pathOverride}_legacy_plain.db'
      : p.join(dir, 'artha_local.db');

  final encFile = File(encPath);
  final legacyFile = File(legacyPath);

  if (!await encFile.exists() && await isPlaintextSqliteFile(legacyFile)) {
    await _migratePlaintextToSqlcipher(
      legacyPath: legacyPath,
      encryptedPath: encPath,
      password: password,
    );
  }

  return sqlcipher.openDatabase(
    encPath,
    password: password,
    version: schemaVersion,
    onConfigure: onConfigure,
    onCreate: onCreate,
    onUpgrade: onUpgrade,
  );
}

Future<void> _migratePlaintextToSqlcipher({
  required String legacyPath,
  required String encryptedPath,
  required String password,
}) async {
  final tmpPath = '$encryptedPath.migrating';
  final tmpFile = File(tmpPath);
  if (await tmpFile.exists()) {
    await tmpFile.delete();
  }

  final escapedTmp = tmpPath.replaceAll("'", "''");
  final escapedKey = password.replaceAll("'", "''");

  // Open legacy plaintext database through SQLCipher with an empty key so we
  // can export it cleanly into a new encrypted SQLCipher database file.
  final plainCounts = <String, int>{};
  final plainDb = await sqlcipher.openDatabase(legacyPath, password: '');
  try {
    const tablesToVerify = [
      'expenses',
      'ledger_people',
      'ledger_entries',
      'offline_queue',
      'failed_mutations',
    ];
    for (final table in tablesToVerify) {
      final exists = await plainDb.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
        [table],
      );
      if (exists.isNotEmpty) {
        final cntRows = await plainDb.rawQuery('SELECT COUNT(*) AS c FROM $table');
        plainCounts[table] = (cntRows.first['c'] as num?)?.toInt() ?? 0;
      }
    }

    await plainDb.execute(
      "ATTACH DATABASE '$escapedTmp' AS encrypted KEY '$escapedKey'",
    );
    await plainDb.rawQuery("SELECT sqlcipher_export('encrypted')");
    await plainDb.execute('DETACH DATABASE encrypted');
  } finally {
    await plainDb.close();
  }

  // Verify encrypted copy opens with the key and has identical row counts.
  final encDb = await sqlcipher.openDatabase(tmpPath, password: password);
  try {
    for (final entry in plainCounts.entries) {
      final cntRows =
          await encDb.rawQuery('SELECT COUNT(*) AS c FROM ${entry.key}');
      final actual = (cntRows.first['c'] as num?)?.toInt() ?? 0;
      if (actual != entry.value) {
        throw StateError(
          'SQLCipher migration row-count mismatch on ${entry.key}: '
          'expected ${entry.value}, got $actual',
        );
      }
    }
  } finally {
    await encDb.close();
  }

  await tmpFile.rename(encryptedPath);

  // Remove plaintext DB and sidecars ONLY after encrypted file is verified & in place.
  for (final suffix in ['', '-wal', '-shm', '-journal']) {
    final f = File('$legacyPath$suffix');
    if (await f.exists()) {
      await f.delete();
    }
  }

  debugPrint('Migrated local SQLite database to encrypted SQLCipher storage.');
}
