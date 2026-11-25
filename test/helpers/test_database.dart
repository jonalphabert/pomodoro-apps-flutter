import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:focusflow/core/database/app_database.dart';

/// Isolated in-memory database; never touches user data.
AppDatabase memoryDatabase() => AppDatabase(NativeDatabase.memory());

/// Temporary on-disk database for reopen/persistence tests.
({AppDatabase Function() open, File file, Directory dir}) tempFileDatabase() {
  final dir = Directory.systemTemp.createTempSync('focusflow_db_test_');
  final file = File('${dir.path}/test.sqlite');
  return (open: () => AppDatabase(NativeDatabase(file)), file: file, dir: dir);
}

extension RawSql on AppDatabase {
  Future<List<String>> names(String type) async => (await customSelect(
    "SELECT name FROM sqlite_master WHERE type = ? AND name NOT LIKE 'sqlite_%' ORDER BY name",
    variables: [Variable.withString(type)],
  ).get()).map((r) => r.read<String>('name')).toList();
}
