import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

/// The single FocusFlow SQLite database (Database_local.md).
///
/// Ownership: created once by `appDatabaseProvider` and closed when that
/// provider is disposed. Widgets never query it directly; repositories do.
@DriftDatabase(include: {'schema.drift'})
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  /// Opens the app-private on-device database. `drift_flutter` stores it in
  /// the application support directory (not shared storage) and runs SQLite
  /// in a background isolate.
  factory AppDatabase.onDevice() =>
      AppDatabase(driftDatabase(name: databaseName));

  static const databaseName = 'focusflow';

  /// Bump only together with Database_local.md, a schema snapshot
  /// (`dart run drift_dev make-migrations`) and migration tests.
  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      // The only seed defined by Database_local.md §2.
      await customStatement('INSERT INTO settings(id) VALUES (1)');
    },
    onUpgrade: (m, from, to) async {
      // No upgrade path exists yet. Never fall back to a destructive
      // reset: fail loudly so the startup error UI is shown instead.
      throw UnsupportedError(
        'No migration from schema $from to $to is defined.',
      );
    },
    beforeOpen: (details) async {
      // Foreign keys are off by default in SQLite; enable per connection.
      await customStatement('PRAGMA foreign_keys = ON');
      final fk = await customSelect('PRAGMA foreign_keys').getSingle();
      if (fk.read<int>('foreign_keys') != 1) {
        throw StateError('SQLite foreign key enforcement unavailable.');
      }
      if (details.versionBefore != null &&
          details.versionBefore! > schemaVersion) {
        // Opened by an older app build after a newer one wrote it.
        throw UnsupportedError(
          'Database schema ${details.versionBefore} is newer than '
          'supported schema $schemaVersion.',
        );
      }
    },
  );
}
