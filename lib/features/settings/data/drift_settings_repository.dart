import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/error/app_failure.dart';
import '../domain/app_settings.dart';
import '../domain/settings_repository.dart';

class DriftSettingsRepository implements SettingsRepository {
  DriftSettingsRepository(this._db);

  final AppDatabase _db;

  @override
  Future<AppSettings> load() async {
    try {
      final row = await (_db.select(
        _db.settings,
      )..where((s) => s.id.equals(1))).getSingleOrNull();
      if (row == null) {
        // The seed row is created with the schema; its absence is corruption,
        // not something to silently paper over.
        throw const AppFailure(
          FailureKind.database,
          debugDetail: 'settings singleton missing',
        );
      }
      return _toDomain(row);
    } on AppFailure {
      rethrow;
    } catch (e) {
      throw AppFailure.from(e, fallback: FailureKind.database);
    }
  }

  @override
  Future<void> save(AppSettings s) async {
    final problems = s.validate();
    if (problems.isNotEmpty) {
      throw AppFailure(
        FailureKind.validation,
        debugDetail: problems.join('; '),
      );
    }
    try {
      await _db.transaction(() async {
        final updated =
            await (_db.update(
              _db.settings,
            )..where((t) => t.id.equals(1))).write(
              SettingsCompanion(
                themeId: Value(s.themeId),
                presetId: Value(s.presetId.name),
                focusSeconds: Value(s.focusSeconds),
                breakSeconds: Value(s.breakSeconds),
                cycles: Value(s.cycles),
                focusPlaylistId: Value(s.focusPlaylistId),
                musicGain: Value(s.musicGain),
                cueGain: Value(s.cueGain),
                cueEnabled: Value(s.cueEnabled ? 1 : 0),
                hapticEnabled: Value(s.hapticEnabled ? 1 : 0),
                dndEnabled: Value(s.dndEnabled ? 1 : 0),
                keepAwake: Value(s.keepAwake ? 1 : 0),
                focusShuffle: Value(s.focusShuffle ? 1 : 0),
              ),
            );
        if (updated != 1) {
          throw const AppFailure(
            FailureKind.database,
            debugDetail: 'settings singleton missing',
          );
        }
      });
    } on AppFailure {
      rethrow;
    } catch (e) {
      throw AppFailure.from(e, fallback: FailureKind.database);
    }
  }

  static AppSettings _toDomain(SettingsRow r) => AppSettings(
    themeId: r.themeId,
    presetId: PresetId.values.byName(r.presetId),
    focusSeconds: r.focusSeconds,
    breakSeconds: r.breakSeconds,
    cycles: r.cycles,
    focusPlaylistId: r.focusPlaylistId,
    musicGain: r.musicGain,
    cueGain: r.cueGain,
    cueEnabled: r.cueEnabled == 1,
    hapticEnabled: r.hapticEnabled == 1,
    dndEnabled: r.dndEnabled == 1,
    keepAwake: r.keepAwake == 1,
    focusShuffle: r.focusShuffle == 1,
  );
}
