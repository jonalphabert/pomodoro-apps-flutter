// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class Tracks extends Table with TableInfo<Tracks, TrackRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Tracks(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'PRIMARY KEY NOT NULL',
  );
  static const VerificationMeta _sourceKindMeta = const VerificationMeta(
    'sourceKind',
  );
  late final GeneratedColumn<String> sourceKind = GeneratedColumn<String>(
    'source_kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (source_kind IN (\'mediastore\', \'saf\', \'ios_bookmark\', \'managed_import\'))',
  );
  static const VerificationMeta _sourceKeyMeta = const VerificationMeta(
    'sourceKey',
  );
  late final GeneratedColumn<String> sourceKey = GeneratedColumn<String>(
    'source_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _locatorMeta = const VerificationMeta(
    'locator',
  );
  late final GeneratedColumn<String> locator = GeneratedColumn<String>(
    'locator',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _artistMeta = const VerificationMeta('artist');
  late final GeneratedColumn<String> artist = GeneratedColumn<String>(
    'artist',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _albumMeta = const VerificationMeta('album');
  late final GeneratedColumn<String> album = GeneratedColumn<String>(
    'album',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _durationMsMeta = const VerificationMeta(
    'durationMs',
  );
  late final GeneratedColumn<int> durationMs = GeneratedColumn<int>(
    'duration_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (duration_ms >= 0)',
  );
  static const VerificationMeta _mimeTypeMeta = const VerificationMeta(
    'mimeType',
  );
  late final GeneratedColumn<String> mimeType = GeneratedColumn<String>(
    'mime_type',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _sizeBytesMeta = const VerificationMeta(
    'sizeBytes',
  );
  late final GeneratedColumn<int> sizeBytes = GeneratedColumn<int>(
    'size_bytes',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (size_bytes >= 0)',
  );
  static const VerificationMeta _modifiedAtMsMeta = const VerificationMeta(
    'modifiedAtMs',
  );
  late final GeneratedColumn<int> modifiedAtMs = GeneratedColumn<int>(
    'modified_at_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _availabilityMeta = const VerificationMeta(
    'availability',
  );
  late final GeneratedColumn<String> availability = GeneratedColumn<String>(
    'availability',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT \'available\' CHECK (availability IN (\'available\', \'missing\', \'denied\', \'corrupt\'))',
    defaultValue: const CustomExpression('\'available\''),
  );
  static const VerificationMeta _lastSeenAtMsMeta = const VerificationMeta(
    'lastSeenAtMs',
  );
  late final GeneratedColumn<int> lastSeenAtMs = GeneratedColumn<int>(
    'last_seen_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    sourceKind,
    sourceKey,
    locator,
    title,
    artist,
    album,
    durationMs,
    mimeType,
    sizeBytes,
    modifiedAtMs,
    availability,
    lastSeenAtMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'tracks';
  @override
  VerificationContext validateIntegrity(
    Insertable<TrackRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('source_kind')) {
      context.handle(
        _sourceKindMeta,
        sourceKind.isAcceptableOrUnknown(data['source_kind']!, _sourceKindMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceKindMeta);
    }
    if (data.containsKey('source_key')) {
      context.handle(
        _sourceKeyMeta,
        sourceKey.isAcceptableOrUnknown(data['source_key']!, _sourceKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceKeyMeta);
    }
    if (data.containsKey('locator')) {
      context.handle(
        _locatorMeta,
        locator.isAcceptableOrUnknown(data['locator']!, _locatorMeta),
      );
    } else if (isInserting) {
      context.missing(_locatorMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('artist')) {
      context.handle(
        _artistMeta,
        artist.isAcceptableOrUnknown(data['artist']!, _artistMeta),
      );
    }
    if (data.containsKey('album')) {
      context.handle(
        _albumMeta,
        album.isAcceptableOrUnknown(data['album']!, _albumMeta),
      );
    }
    if (data.containsKey('duration_ms')) {
      context.handle(
        _durationMsMeta,
        durationMs.isAcceptableOrUnknown(data['duration_ms']!, _durationMsMeta),
      );
    }
    if (data.containsKey('mime_type')) {
      context.handle(
        _mimeTypeMeta,
        mimeType.isAcceptableOrUnknown(data['mime_type']!, _mimeTypeMeta),
      );
    }
    if (data.containsKey('size_bytes')) {
      context.handle(
        _sizeBytesMeta,
        sizeBytes.isAcceptableOrUnknown(data['size_bytes']!, _sizeBytesMeta),
      );
    }
    if (data.containsKey('modified_at_ms')) {
      context.handle(
        _modifiedAtMsMeta,
        modifiedAtMs.isAcceptableOrUnknown(
          data['modified_at_ms']!,
          _modifiedAtMsMeta,
        ),
      );
    }
    if (data.containsKey('availability')) {
      context.handle(
        _availabilityMeta,
        availability.isAcceptableOrUnknown(
          data['availability']!,
          _availabilityMeta,
        ),
      );
    }
    if (data.containsKey('last_seen_at_ms')) {
      context.handle(
        _lastSeenAtMsMeta,
        lastSeenAtMs.isAcceptableOrUnknown(
          data['last_seen_at_ms']!,
          _lastSeenAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_lastSeenAtMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {sourceKind, sourceKey},
  ];
  @override
  TrackRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TrackRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      sourceKind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_kind'],
      )!,
      sourceKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_key'],
      )!,
      locator: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}locator'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      artist: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}artist'],
      ),
      album: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}album'],
      ),
      durationMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}duration_ms'],
      ),
      mimeType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}mime_type'],
      ),
      sizeBytes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}size_bytes'],
      ),
      modifiedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}modified_at_ms'],
      ),
      availability: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}availability'],
      )!,
      lastSeenAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_seen_at_ms'],
      )!,
    );
  }

  @override
  Tracks createAlias(String alias) {
    return Tracks(attachedDatabase, alias);
  }

  @override
  List<String> get customConstraints => const [
    'UNIQUE(source_kind, source_key)',
  ];
  @override
  bool get dontWriteConstraints => true;
}

class TrackRow extends DataClass implements Insertable<TrackRow> {
  final String id;
  final String sourceKind;
  final String sourceKey;
  final String locator;
  final String title;
  final String? artist;
  final String? album;
  final int? durationMs;
  final String? mimeType;
  final int? sizeBytes;
  final int? modifiedAtMs;
  final String availability;
  final int lastSeenAtMs;
  const TrackRow({
    required this.id,
    required this.sourceKind,
    required this.sourceKey,
    required this.locator,
    required this.title,
    this.artist,
    this.album,
    this.durationMs,
    this.mimeType,
    this.sizeBytes,
    this.modifiedAtMs,
    required this.availability,
    required this.lastSeenAtMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['source_kind'] = Variable<String>(sourceKind);
    map['source_key'] = Variable<String>(sourceKey);
    map['locator'] = Variable<String>(locator);
    map['title'] = Variable<String>(title);
    if (!nullToAbsent || artist != null) {
      map['artist'] = Variable<String>(artist);
    }
    if (!nullToAbsent || album != null) {
      map['album'] = Variable<String>(album);
    }
    if (!nullToAbsent || durationMs != null) {
      map['duration_ms'] = Variable<int>(durationMs);
    }
    if (!nullToAbsent || mimeType != null) {
      map['mime_type'] = Variable<String>(mimeType);
    }
    if (!nullToAbsent || sizeBytes != null) {
      map['size_bytes'] = Variable<int>(sizeBytes);
    }
    if (!nullToAbsent || modifiedAtMs != null) {
      map['modified_at_ms'] = Variable<int>(modifiedAtMs);
    }
    map['availability'] = Variable<String>(availability);
    map['last_seen_at_ms'] = Variable<int>(lastSeenAtMs);
    return map;
  }

  TracksCompanion toCompanion(bool nullToAbsent) {
    return TracksCompanion(
      id: Value(id),
      sourceKind: Value(sourceKind),
      sourceKey: Value(sourceKey),
      locator: Value(locator),
      title: Value(title),
      artist: artist == null && nullToAbsent
          ? const Value.absent()
          : Value(artist),
      album: album == null && nullToAbsent
          ? const Value.absent()
          : Value(album),
      durationMs: durationMs == null && nullToAbsent
          ? const Value.absent()
          : Value(durationMs),
      mimeType: mimeType == null && nullToAbsent
          ? const Value.absent()
          : Value(mimeType),
      sizeBytes: sizeBytes == null && nullToAbsent
          ? const Value.absent()
          : Value(sizeBytes),
      modifiedAtMs: modifiedAtMs == null && nullToAbsent
          ? const Value.absent()
          : Value(modifiedAtMs),
      availability: Value(availability),
      lastSeenAtMs: Value(lastSeenAtMs),
    );
  }

  factory TrackRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TrackRow(
      id: serializer.fromJson<String>(json['id']),
      sourceKind: serializer.fromJson<String>(json['source_kind']),
      sourceKey: serializer.fromJson<String>(json['source_key']),
      locator: serializer.fromJson<String>(json['locator']),
      title: serializer.fromJson<String>(json['title']),
      artist: serializer.fromJson<String?>(json['artist']),
      album: serializer.fromJson<String?>(json['album']),
      durationMs: serializer.fromJson<int?>(json['duration_ms']),
      mimeType: serializer.fromJson<String?>(json['mime_type']),
      sizeBytes: serializer.fromJson<int?>(json['size_bytes']),
      modifiedAtMs: serializer.fromJson<int?>(json['modified_at_ms']),
      availability: serializer.fromJson<String>(json['availability']),
      lastSeenAtMs: serializer.fromJson<int>(json['last_seen_at_ms']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'source_kind': serializer.toJson<String>(sourceKind),
      'source_key': serializer.toJson<String>(sourceKey),
      'locator': serializer.toJson<String>(locator),
      'title': serializer.toJson<String>(title),
      'artist': serializer.toJson<String?>(artist),
      'album': serializer.toJson<String?>(album),
      'duration_ms': serializer.toJson<int?>(durationMs),
      'mime_type': serializer.toJson<String?>(mimeType),
      'size_bytes': serializer.toJson<int?>(sizeBytes),
      'modified_at_ms': serializer.toJson<int?>(modifiedAtMs),
      'availability': serializer.toJson<String>(availability),
      'last_seen_at_ms': serializer.toJson<int>(lastSeenAtMs),
    };
  }

  TrackRow copyWith({
    String? id,
    String? sourceKind,
    String? sourceKey,
    String? locator,
    String? title,
    Value<String?> artist = const Value.absent(),
    Value<String?> album = const Value.absent(),
    Value<int?> durationMs = const Value.absent(),
    Value<String?> mimeType = const Value.absent(),
    Value<int?> sizeBytes = const Value.absent(),
    Value<int?> modifiedAtMs = const Value.absent(),
    String? availability,
    int? lastSeenAtMs,
  }) => TrackRow(
    id: id ?? this.id,
    sourceKind: sourceKind ?? this.sourceKind,
    sourceKey: sourceKey ?? this.sourceKey,
    locator: locator ?? this.locator,
    title: title ?? this.title,
    artist: artist.present ? artist.value : this.artist,
    album: album.present ? album.value : this.album,
    durationMs: durationMs.present ? durationMs.value : this.durationMs,
    mimeType: mimeType.present ? mimeType.value : this.mimeType,
    sizeBytes: sizeBytes.present ? sizeBytes.value : this.sizeBytes,
    modifiedAtMs: modifiedAtMs.present ? modifiedAtMs.value : this.modifiedAtMs,
    availability: availability ?? this.availability,
    lastSeenAtMs: lastSeenAtMs ?? this.lastSeenAtMs,
  );
  TrackRow copyWithCompanion(TracksCompanion data) {
    return TrackRow(
      id: data.id.present ? data.id.value : this.id,
      sourceKind: data.sourceKind.present
          ? data.sourceKind.value
          : this.sourceKind,
      sourceKey: data.sourceKey.present ? data.sourceKey.value : this.sourceKey,
      locator: data.locator.present ? data.locator.value : this.locator,
      title: data.title.present ? data.title.value : this.title,
      artist: data.artist.present ? data.artist.value : this.artist,
      album: data.album.present ? data.album.value : this.album,
      durationMs: data.durationMs.present
          ? data.durationMs.value
          : this.durationMs,
      mimeType: data.mimeType.present ? data.mimeType.value : this.mimeType,
      sizeBytes: data.sizeBytes.present ? data.sizeBytes.value : this.sizeBytes,
      modifiedAtMs: data.modifiedAtMs.present
          ? data.modifiedAtMs.value
          : this.modifiedAtMs,
      availability: data.availability.present
          ? data.availability.value
          : this.availability,
      lastSeenAtMs: data.lastSeenAtMs.present
          ? data.lastSeenAtMs.value
          : this.lastSeenAtMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TrackRow(')
          ..write('id: $id, ')
          ..write('sourceKind: $sourceKind, ')
          ..write('sourceKey: $sourceKey, ')
          ..write('locator: $locator, ')
          ..write('title: $title, ')
          ..write('artist: $artist, ')
          ..write('album: $album, ')
          ..write('durationMs: $durationMs, ')
          ..write('mimeType: $mimeType, ')
          ..write('sizeBytes: $sizeBytes, ')
          ..write('modifiedAtMs: $modifiedAtMs, ')
          ..write('availability: $availability, ')
          ..write('lastSeenAtMs: $lastSeenAtMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    sourceKind,
    sourceKey,
    locator,
    title,
    artist,
    album,
    durationMs,
    mimeType,
    sizeBytes,
    modifiedAtMs,
    availability,
    lastSeenAtMs,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TrackRow &&
          other.id == this.id &&
          other.sourceKind == this.sourceKind &&
          other.sourceKey == this.sourceKey &&
          other.locator == this.locator &&
          other.title == this.title &&
          other.artist == this.artist &&
          other.album == this.album &&
          other.durationMs == this.durationMs &&
          other.mimeType == this.mimeType &&
          other.sizeBytes == this.sizeBytes &&
          other.modifiedAtMs == this.modifiedAtMs &&
          other.availability == this.availability &&
          other.lastSeenAtMs == this.lastSeenAtMs);
}

class TracksCompanion extends UpdateCompanion<TrackRow> {
  final Value<String> id;
  final Value<String> sourceKind;
  final Value<String> sourceKey;
  final Value<String> locator;
  final Value<String> title;
  final Value<String?> artist;
  final Value<String?> album;
  final Value<int?> durationMs;
  final Value<String?> mimeType;
  final Value<int?> sizeBytes;
  final Value<int?> modifiedAtMs;
  final Value<String> availability;
  final Value<int> lastSeenAtMs;
  final Value<int> rowid;
  const TracksCompanion({
    this.id = const Value.absent(),
    this.sourceKind = const Value.absent(),
    this.sourceKey = const Value.absent(),
    this.locator = const Value.absent(),
    this.title = const Value.absent(),
    this.artist = const Value.absent(),
    this.album = const Value.absent(),
    this.durationMs = const Value.absent(),
    this.mimeType = const Value.absent(),
    this.sizeBytes = const Value.absent(),
    this.modifiedAtMs = const Value.absent(),
    this.availability = const Value.absent(),
    this.lastSeenAtMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TracksCompanion.insert({
    required String id,
    required String sourceKind,
    required String sourceKey,
    required String locator,
    required String title,
    this.artist = const Value.absent(),
    this.album = const Value.absent(),
    this.durationMs = const Value.absent(),
    this.mimeType = const Value.absent(),
    this.sizeBytes = const Value.absent(),
    this.modifiedAtMs = const Value.absent(),
    this.availability = const Value.absent(),
    required int lastSeenAtMs,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       sourceKind = Value(sourceKind),
       sourceKey = Value(sourceKey),
       locator = Value(locator),
       title = Value(title),
       lastSeenAtMs = Value(lastSeenAtMs);
  static Insertable<TrackRow> custom({
    Expression<String>? id,
    Expression<String>? sourceKind,
    Expression<String>? sourceKey,
    Expression<String>? locator,
    Expression<String>? title,
    Expression<String>? artist,
    Expression<String>? album,
    Expression<int>? durationMs,
    Expression<String>? mimeType,
    Expression<int>? sizeBytes,
    Expression<int>? modifiedAtMs,
    Expression<String>? availability,
    Expression<int>? lastSeenAtMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (sourceKind != null) 'source_kind': sourceKind,
      if (sourceKey != null) 'source_key': sourceKey,
      if (locator != null) 'locator': locator,
      if (title != null) 'title': title,
      if (artist != null) 'artist': artist,
      if (album != null) 'album': album,
      if (durationMs != null) 'duration_ms': durationMs,
      if (mimeType != null) 'mime_type': mimeType,
      if (sizeBytes != null) 'size_bytes': sizeBytes,
      if (modifiedAtMs != null) 'modified_at_ms': modifiedAtMs,
      if (availability != null) 'availability': availability,
      if (lastSeenAtMs != null) 'last_seen_at_ms': lastSeenAtMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TracksCompanion copyWith({
    Value<String>? id,
    Value<String>? sourceKind,
    Value<String>? sourceKey,
    Value<String>? locator,
    Value<String>? title,
    Value<String?>? artist,
    Value<String?>? album,
    Value<int?>? durationMs,
    Value<String?>? mimeType,
    Value<int?>? sizeBytes,
    Value<int?>? modifiedAtMs,
    Value<String>? availability,
    Value<int>? lastSeenAtMs,
    Value<int>? rowid,
  }) {
    return TracksCompanion(
      id: id ?? this.id,
      sourceKind: sourceKind ?? this.sourceKind,
      sourceKey: sourceKey ?? this.sourceKey,
      locator: locator ?? this.locator,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      durationMs: durationMs ?? this.durationMs,
      mimeType: mimeType ?? this.mimeType,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      modifiedAtMs: modifiedAtMs ?? this.modifiedAtMs,
      availability: availability ?? this.availability,
      lastSeenAtMs: lastSeenAtMs ?? this.lastSeenAtMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (sourceKind.present) {
      map['source_kind'] = Variable<String>(sourceKind.value);
    }
    if (sourceKey.present) {
      map['source_key'] = Variable<String>(sourceKey.value);
    }
    if (locator.present) {
      map['locator'] = Variable<String>(locator.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (artist.present) {
      map['artist'] = Variable<String>(artist.value);
    }
    if (album.present) {
      map['album'] = Variable<String>(album.value);
    }
    if (durationMs.present) {
      map['duration_ms'] = Variable<int>(durationMs.value);
    }
    if (mimeType.present) {
      map['mime_type'] = Variable<String>(mimeType.value);
    }
    if (sizeBytes.present) {
      map['size_bytes'] = Variable<int>(sizeBytes.value);
    }
    if (modifiedAtMs.present) {
      map['modified_at_ms'] = Variable<int>(modifiedAtMs.value);
    }
    if (availability.present) {
      map['availability'] = Variable<String>(availability.value);
    }
    if (lastSeenAtMs.present) {
      map['last_seen_at_ms'] = Variable<int>(lastSeenAtMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TracksCompanion(')
          ..write('id: $id, ')
          ..write('sourceKind: $sourceKind, ')
          ..write('sourceKey: $sourceKey, ')
          ..write('locator: $locator, ')
          ..write('title: $title, ')
          ..write('artist: $artist, ')
          ..write('album: $album, ')
          ..write('durationMs: $durationMs, ')
          ..write('mimeType: $mimeType, ')
          ..write('sizeBytes: $sizeBytes, ')
          ..write('modifiedAtMs: $modifiedAtMs, ')
          ..write('availability: $availability, ')
          ..write('lastSeenAtMs: $lastSeenAtMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class Playlists extends Table with TableInfo<Playlists, PlaylistRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Playlists(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'PRIMARY KEY NOT NULL',
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (length(trim(name)) BETWEEN 1 AND 80)',
  );
  static const VerificationMeta _nameKeyMeta = const VerificationMeta(
    'nameKey',
  );
  late final GeneratedColumn<String> nameKey = GeneratedColumn<String>(
    'name_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL UNIQUE',
  );
  static const VerificationMeta _createdAtMsMeta = const VerificationMeta(
    'createdAtMs',
  );
  late final GeneratedColumn<int> createdAtMs = GeneratedColumn<int>(
    'created_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _updatedAtMsMeta = const VerificationMeta(
    'updatedAtMs',
  );
  late final GeneratedColumn<int> updatedAtMs = GeneratedColumn<int>(
    'updated_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    nameKey,
    createdAtMs,
    updatedAtMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'playlists';
  @override
  VerificationContext validateIntegrity(
    Insertable<PlaylistRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('name_key')) {
      context.handle(
        _nameKeyMeta,
        nameKey.isAcceptableOrUnknown(data['name_key']!, _nameKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_nameKeyMeta);
    }
    if (data.containsKey('created_at_ms')) {
      context.handle(
        _createdAtMsMeta,
        createdAtMs.isAcceptableOrUnknown(
          data['created_at_ms']!,
          _createdAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_createdAtMsMeta);
    }
    if (data.containsKey('updated_at_ms')) {
      context.handle(
        _updatedAtMsMeta,
        updatedAtMs.isAcceptableOrUnknown(
          data['updated_at_ms']!,
          _updatedAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PlaylistRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PlaylistRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      nameKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name_key'],
      )!,
      createdAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at_ms'],
      )!,
      updatedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at_ms'],
      )!,
    );
  }

  @override
  Playlists createAlias(String alias) {
    return Playlists(attachedDatabase, alias);
  }

  @override
  bool get dontWriteConstraints => true;
}

class PlaylistRow extends DataClass implements Insertable<PlaylistRow> {
  final String id;
  final String name;
  final String nameKey;
  final int createdAtMs;
  final int updatedAtMs;
  const PlaylistRow({
    required this.id,
    required this.name,
    required this.nameKey,
    required this.createdAtMs,
    required this.updatedAtMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['name_key'] = Variable<String>(nameKey);
    map['created_at_ms'] = Variable<int>(createdAtMs);
    map['updated_at_ms'] = Variable<int>(updatedAtMs);
    return map;
  }

  PlaylistsCompanion toCompanion(bool nullToAbsent) {
    return PlaylistsCompanion(
      id: Value(id),
      name: Value(name),
      nameKey: Value(nameKey),
      createdAtMs: Value(createdAtMs),
      updatedAtMs: Value(updatedAtMs),
    );
  }

  factory PlaylistRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PlaylistRow(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      nameKey: serializer.fromJson<String>(json['name_key']),
      createdAtMs: serializer.fromJson<int>(json['created_at_ms']),
      updatedAtMs: serializer.fromJson<int>(json['updated_at_ms']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'name_key': serializer.toJson<String>(nameKey),
      'created_at_ms': serializer.toJson<int>(createdAtMs),
      'updated_at_ms': serializer.toJson<int>(updatedAtMs),
    };
  }

  PlaylistRow copyWith({
    String? id,
    String? name,
    String? nameKey,
    int? createdAtMs,
    int? updatedAtMs,
  }) => PlaylistRow(
    id: id ?? this.id,
    name: name ?? this.name,
    nameKey: nameKey ?? this.nameKey,
    createdAtMs: createdAtMs ?? this.createdAtMs,
    updatedAtMs: updatedAtMs ?? this.updatedAtMs,
  );
  PlaylistRow copyWithCompanion(PlaylistsCompanion data) {
    return PlaylistRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      nameKey: data.nameKey.present ? data.nameKey.value : this.nameKey,
      createdAtMs: data.createdAtMs.present
          ? data.createdAtMs.value
          : this.createdAtMs,
      updatedAtMs: data.updatedAtMs.present
          ? data.updatedAtMs.value
          : this.updatedAtMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PlaylistRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('nameKey: $nameKey, ')
          ..write('createdAtMs: $createdAtMs, ')
          ..write('updatedAtMs: $updatedAtMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, nameKey, createdAtMs, updatedAtMs);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PlaylistRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.nameKey == this.nameKey &&
          other.createdAtMs == this.createdAtMs &&
          other.updatedAtMs == this.updatedAtMs);
}

class PlaylistsCompanion extends UpdateCompanion<PlaylistRow> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> nameKey;
  final Value<int> createdAtMs;
  final Value<int> updatedAtMs;
  final Value<int> rowid;
  const PlaylistsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.nameKey = const Value.absent(),
    this.createdAtMs = const Value.absent(),
    this.updatedAtMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PlaylistsCompanion.insert({
    required String id,
    required String name,
    required String nameKey,
    required int createdAtMs,
    required int updatedAtMs,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       nameKey = Value(nameKey),
       createdAtMs = Value(createdAtMs),
       updatedAtMs = Value(updatedAtMs);
  static Insertable<PlaylistRow> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? nameKey,
    Expression<int>? createdAtMs,
    Expression<int>? updatedAtMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (nameKey != null) 'name_key': nameKey,
      if (createdAtMs != null) 'created_at_ms': createdAtMs,
      if (updatedAtMs != null) 'updated_at_ms': updatedAtMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PlaylistsCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? nameKey,
    Value<int>? createdAtMs,
    Value<int>? updatedAtMs,
    Value<int>? rowid,
  }) {
    return PlaylistsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      nameKey: nameKey ?? this.nameKey,
      createdAtMs: createdAtMs ?? this.createdAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (nameKey.present) {
      map['name_key'] = Variable<String>(nameKey.value);
    }
    if (createdAtMs.present) {
      map['created_at_ms'] = Variable<int>(createdAtMs.value);
    }
    if (updatedAtMs.present) {
      map['updated_at_ms'] = Variable<int>(updatedAtMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PlaylistsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('nameKey: $nameKey, ')
          ..write('createdAtMs: $createdAtMs, ')
          ..write('updatedAtMs: $updatedAtMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class PlaylistTracks extends Table
    with TableInfo<PlaylistTracks, PlaylistTrackRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  PlaylistTracks(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _playlistIdMeta = const VerificationMeta(
    'playlistId',
  );
  late final GeneratedColumn<String> playlistId = GeneratedColumn<String>(
    'playlist_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL REFERENCES playlists(id)ON DELETE CASCADE',
  );
  static const VerificationMeta _trackIdMeta = const VerificationMeta(
    'trackId',
  );
  late final GeneratedColumn<String> trackId = GeneratedColumn<String>(
    'track_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL REFERENCES tracks(id)ON DELETE RESTRICT',
  );
  static const VerificationMeta _positionMeta = const VerificationMeta(
    'position',
  );
  late final GeneratedColumn<int> position = GeneratedColumn<int>(
    'position',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (position >= 0)',
  );
  static const VerificationMeta _addedAtMsMeta = const VerificationMeta(
    'addedAtMs',
  );
  late final GeneratedColumn<int> addedAtMs = GeneratedColumn<int>(
    'added_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  @override
  List<GeneratedColumn> get $columns => [
    playlistId,
    trackId,
    position,
    addedAtMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'playlist_tracks';
  @override
  VerificationContext validateIntegrity(
    Insertable<PlaylistTrackRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('playlist_id')) {
      context.handle(
        _playlistIdMeta,
        playlistId.isAcceptableOrUnknown(data['playlist_id']!, _playlistIdMeta),
      );
    } else if (isInserting) {
      context.missing(_playlistIdMeta);
    }
    if (data.containsKey('track_id')) {
      context.handle(
        _trackIdMeta,
        trackId.isAcceptableOrUnknown(data['track_id']!, _trackIdMeta),
      );
    } else if (isInserting) {
      context.missing(_trackIdMeta);
    }
    if (data.containsKey('position')) {
      context.handle(
        _positionMeta,
        position.isAcceptableOrUnknown(data['position']!, _positionMeta),
      );
    } else if (isInserting) {
      context.missing(_positionMeta);
    }
    if (data.containsKey('added_at_ms')) {
      context.handle(
        _addedAtMsMeta,
        addedAtMs.isAcceptableOrUnknown(data['added_at_ms']!, _addedAtMsMeta),
      );
    } else if (isInserting) {
      context.missing(_addedAtMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {playlistId, trackId};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {playlistId, position},
  ];
  @override
  PlaylistTrackRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PlaylistTrackRow(
      playlistId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}playlist_id'],
      )!,
      trackId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}track_id'],
      )!,
      position: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position'],
      )!,
      addedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}added_at_ms'],
      )!,
    );
  }

  @override
  PlaylistTracks createAlias(String alias) {
    return PlaylistTracks(attachedDatabase, alias);
  }

  @override
  List<String> get customConstraints => const [
    'PRIMARY KEY(playlist_id, track_id)',
    'UNIQUE(playlist_id, position)',
  ];
  @override
  bool get dontWriteConstraints => true;
}

class PlaylistTrackRow extends DataClass
    implements Insertable<PlaylistTrackRow> {
  final String playlistId;
  final String trackId;
  final int position;
  final int addedAtMs;
  const PlaylistTrackRow({
    required this.playlistId,
    required this.trackId,
    required this.position,
    required this.addedAtMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['playlist_id'] = Variable<String>(playlistId);
    map['track_id'] = Variable<String>(trackId);
    map['position'] = Variable<int>(position);
    map['added_at_ms'] = Variable<int>(addedAtMs);
    return map;
  }

  PlaylistTracksCompanion toCompanion(bool nullToAbsent) {
    return PlaylistTracksCompanion(
      playlistId: Value(playlistId),
      trackId: Value(trackId),
      position: Value(position),
      addedAtMs: Value(addedAtMs),
    );
  }

  factory PlaylistTrackRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PlaylistTrackRow(
      playlistId: serializer.fromJson<String>(json['playlist_id']),
      trackId: serializer.fromJson<String>(json['track_id']),
      position: serializer.fromJson<int>(json['position']),
      addedAtMs: serializer.fromJson<int>(json['added_at_ms']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'playlist_id': serializer.toJson<String>(playlistId),
      'track_id': serializer.toJson<String>(trackId),
      'position': serializer.toJson<int>(position),
      'added_at_ms': serializer.toJson<int>(addedAtMs),
    };
  }

  PlaylistTrackRow copyWith({
    String? playlistId,
    String? trackId,
    int? position,
    int? addedAtMs,
  }) => PlaylistTrackRow(
    playlistId: playlistId ?? this.playlistId,
    trackId: trackId ?? this.trackId,
    position: position ?? this.position,
    addedAtMs: addedAtMs ?? this.addedAtMs,
  );
  PlaylistTrackRow copyWithCompanion(PlaylistTracksCompanion data) {
    return PlaylistTrackRow(
      playlistId: data.playlistId.present
          ? data.playlistId.value
          : this.playlistId,
      trackId: data.trackId.present ? data.trackId.value : this.trackId,
      position: data.position.present ? data.position.value : this.position,
      addedAtMs: data.addedAtMs.present ? data.addedAtMs.value : this.addedAtMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PlaylistTrackRow(')
          ..write('playlistId: $playlistId, ')
          ..write('trackId: $trackId, ')
          ..write('position: $position, ')
          ..write('addedAtMs: $addedAtMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(playlistId, trackId, position, addedAtMs);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PlaylistTrackRow &&
          other.playlistId == this.playlistId &&
          other.trackId == this.trackId &&
          other.position == this.position &&
          other.addedAtMs == this.addedAtMs);
}

class PlaylistTracksCompanion extends UpdateCompanion<PlaylistTrackRow> {
  final Value<String> playlistId;
  final Value<String> trackId;
  final Value<int> position;
  final Value<int> addedAtMs;
  final Value<int> rowid;
  const PlaylistTracksCompanion({
    this.playlistId = const Value.absent(),
    this.trackId = const Value.absent(),
    this.position = const Value.absent(),
    this.addedAtMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PlaylistTracksCompanion.insert({
    required String playlistId,
    required String trackId,
    required int position,
    required int addedAtMs,
    this.rowid = const Value.absent(),
  }) : playlistId = Value(playlistId),
       trackId = Value(trackId),
       position = Value(position),
       addedAtMs = Value(addedAtMs);
  static Insertable<PlaylistTrackRow> custom({
    Expression<String>? playlistId,
    Expression<String>? trackId,
    Expression<int>? position,
    Expression<int>? addedAtMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (playlistId != null) 'playlist_id': playlistId,
      if (trackId != null) 'track_id': trackId,
      if (position != null) 'position': position,
      if (addedAtMs != null) 'added_at_ms': addedAtMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PlaylistTracksCompanion copyWith({
    Value<String>? playlistId,
    Value<String>? trackId,
    Value<int>? position,
    Value<int>? addedAtMs,
    Value<int>? rowid,
  }) {
    return PlaylistTracksCompanion(
      playlistId: playlistId ?? this.playlistId,
      trackId: trackId ?? this.trackId,
      position: position ?? this.position,
      addedAtMs: addedAtMs ?? this.addedAtMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (playlistId.present) {
      map['playlist_id'] = Variable<String>(playlistId.value);
    }
    if (trackId.present) {
      map['track_id'] = Variable<String>(trackId.value);
    }
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    if (addedAtMs.present) {
      map['added_at_ms'] = Variable<int>(addedAtMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PlaylistTracksCompanion(')
          ..write('playlistId: $playlistId, ')
          ..write('trackId: $trackId, ')
          ..write('position: $position, ')
          ..write('addedAtMs: $addedAtMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class Settings extends Table with TableInfo<Settings, SettingsRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Settings(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'PRIMARY KEY CHECK (id = 1)',
  );
  static const VerificationMeta _themeIdMeta = const VerificationMeta(
    'themeId',
  );
  late final GeneratedColumn<String> themeId = GeneratedColumn<String>(
    'theme_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT \'light\'',
    defaultValue: const CustomExpression('\'light\''),
  );
  static const VerificationMeta _presetIdMeta = const VerificationMeta(
    'presetId',
  );
  late final GeneratedColumn<String> presetId = GeneratedColumn<String>(
    'preset_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT \'classic\' CHECK (preset_id IN (\'classic\', \'deep\', \'custom\'))',
    defaultValue: const CustomExpression('\'classic\''),
  );
  static const VerificationMeta _focusSecondsMeta = const VerificationMeta(
    'focusSeconds',
  );
  late final GeneratedColumn<int> focusSeconds = GeneratedColumn<int>(
    'focus_seconds',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 1500 CHECK (focus_seconds BETWEEN 60 AND 10800 AND focus_seconds % 60 = 0)',
    defaultValue: const CustomExpression('1500'),
  );
  static const VerificationMeta _breakSecondsMeta = const VerificationMeta(
    'breakSeconds',
  );
  late final GeneratedColumn<int> breakSeconds = GeneratedColumn<int>(
    'break_seconds',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 300 CHECK (break_seconds BETWEEN 60 AND 3600 AND break_seconds % 60 = 0)',
    defaultValue: const CustomExpression('300'),
  );
  static const VerificationMeta _cyclesMeta = const VerificationMeta('cycles');
  late final GeneratedColumn<int> cycles = GeneratedColumn<int>(
    'cycles',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 4 CHECK (cycles BETWEEN 1 AND 20)',
    defaultValue: const CustomExpression('4'),
  );
  static const VerificationMeta _focusPlaylistIdMeta = const VerificationMeta(
    'focusPlaylistId',
  );
  late final GeneratedColumn<String> focusPlaylistId = GeneratedColumn<String>(
    'focus_playlist_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'REFERENCES playlists(id)ON DELETE SET NULL',
  );
  static const VerificationMeta _musicGainMeta = const VerificationMeta(
    'musicGain',
  );
  late final GeneratedColumn<double> musicGain = GeneratedColumn<double>(
    'music_gain',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    $customConstraints:
        'NOT NULL DEFAULT 0.8 CHECK (music_gain BETWEEN 0 AND 1)',
    defaultValue: const CustomExpression('0.8'),
  );
  static const VerificationMeta _cueGainMeta = const VerificationMeta(
    'cueGain',
  );
  late final GeneratedColumn<double> cueGain = GeneratedColumn<double>(
    'cue_gain',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 1 CHECK (cue_gain BETWEEN 0 AND 1)',
    defaultValue: const CustomExpression('1'),
  );
  static const VerificationMeta _cueEnabledMeta = const VerificationMeta(
    'cueEnabled',
  );
  late final GeneratedColumn<int> cueEnabled = GeneratedColumn<int>(
    'cue_enabled',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 1 CHECK (cue_enabled IN (0, 1))',
    defaultValue: const CustomExpression('1'),
  );
  static const VerificationMeta _hapticEnabledMeta = const VerificationMeta(
    'hapticEnabled',
  );
  late final GeneratedColumn<int> hapticEnabled = GeneratedColumn<int>(
    'haptic_enabled',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0 CHECK (haptic_enabled IN (0, 1))',
    defaultValue: const CustomExpression('0'),
  );
  static const VerificationMeta _dndEnabledMeta = const VerificationMeta(
    'dndEnabled',
  );
  late final GeneratedColumn<int> dndEnabled = GeneratedColumn<int>(
    'dnd_enabled',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0 CHECK (dnd_enabled IN (0, 1))',
    defaultValue: const CustomExpression('0'),
  );
  static const VerificationMeta _keepAwakeMeta = const VerificationMeta(
    'keepAwake',
  );
  late final GeneratedColumn<int> keepAwake = GeneratedColumn<int>(
    'keep_awake',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 1 CHECK (keep_awake IN (0, 1))',
    defaultValue: const CustomExpression('1'),
  );
  static const VerificationMeta _focusShuffleMeta = const VerificationMeta(
    'focusShuffle',
  );
  late final GeneratedColumn<int> focusShuffle = GeneratedColumn<int>(
    'focus_shuffle',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0 CHECK (focus_shuffle IN (0, 1))',
    defaultValue: const CustomExpression('0'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    themeId,
    presetId,
    focusSeconds,
    breakSeconds,
    cycles,
    focusPlaylistId,
    musicGain,
    cueGain,
    cueEnabled,
    hapticEnabled,
    dndEnabled,
    keepAwake,
    focusShuffle,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'settings';
  @override
  VerificationContext validateIntegrity(
    Insertable<SettingsRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('theme_id')) {
      context.handle(
        _themeIdMeta,
        themeId.isAcceptableOrUnknown(data['theme_id']!, _themeIdMeta),
      );
    }
    if (data.containsKey('preset_id')) {
      context.handle(
        _presetIdMeta,
        presetId.isAcceptableOrUnknown(data['preset_id']!, _presetIdMeta),
      );
    }
    if (data.containsKey('focus_seconds')) {
      context.handle(
        _focusSecondsMeta,
        focusSeconds.isAcceptableOrUnknown(
          data['focus_seconds']!,
          _focusSecondsMeta,
        ),
      );
    }
    if (data.containsKey('break_seconds')) {
      context.handle(
        _breakSecondsMeta,
        breakSeconds.isAcceptableOrUnknown(
          data['break_seconds']!,
          _breakSecondsMeta,
        ),
      );
    }
    if (data.containsKey('cycles')) {
      context.handle(
        _cyclesMeta,
        cycles.isAcceptableOrUnknown(data['cycles']!, _cyclesMeta),
      );
    }
    if (data.containsKey('focus_playlist_id')) {
      context.handle(
        _focusPlaylistIdMeta,
        focusPlaylistId.isAcceptableOrUnknown(
          data['focus_playlist_id']!,
          _focusPlaylistIdMeta,
        ),
      );
    }
    if (data.containsKey('music_gain')) {
      context.handle(
        _musicGainMeta,
        musicGain.isAcceptableOrUnknown(data['music_gain']!, _musicGainMeta),
      );
    }
    if (data.containsKey('cue_gain')) {
      context.handle(
        _cueGainMeta,
        cueGain.isAcceptableOrUnknown(data['cue_gain']!, _cueGainMeta),
      );
    }
    if (data.containsKey('cue_enabled')) {
      context.handle(
        _cueEnabledMeta,
        cueEnabled.isAcceptableOrUnknown(data['cue_enabled']!, _cueEnabledMeta),
      );
    }
    if (data.containsKey('haptic_enabled')) {
      context.handle(
        _hapticEnabledMeta,
        hapticEnabled.isAcceptableOrUnknown(
          data['haptic_enabled']!,
          _hapticEnabledMeta,
        ),
      );
    }
    if (data.containsKey('dnd_enabled')) {
      context.handle(
        _dndEnabledMeta,
        dndEnabled.isAcceptableOrUnknown(data['dnd_enabled']!, _dndEnabledMeta),
      );
    }
    if (data.containsKey('keep_awake')) {
      context.handle(
        _keepAwakeMeta,
        keepAwake.isAcceptableOrUnknown(data['keep_awake']!, _keepAwakeMeta),
      );
    }
    if (data.containsKey('focus_shuffle')) {
      context.handle(
        _focusShuffleMeta,
        focusShuffle.isAcceptableOrUnknown(
          data['focus_shuffle']!,
          _focusShuffleMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  SettingsRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SettingsRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      themeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}theme_id'],
      )!,
      presetId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}preset_id'],
      )!,
      focusSeconds: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}focus_seconds'],
      )!,
      breakSeconds: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}break_seconds'],
      )!,
      cycles: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cycles'],
      )!,
      focusPlaylistId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}focus_playlist_id'],
      ),
      musicGain: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}music_gain'],
      )!,
      cueGain: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}cue_gain'],
      )!,
      cueEnabled: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cue_enabled'],
      )!,
      hapticEnabled: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}haptic_enabled'],
      )!,
      dndEnabled: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}dnd_enabled'],
      )!,
      keepAwake: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}keep_awake'],
      )!,
      focusShuffle: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}focus_shuffle'],
      )!,
    );
  }

  @override
  Settings createAlias(String alias) {
    return Settings(attachedDatabase, alias);
  }

  @override
  bool get dontWriteConstraints => true;
}

class SettingsRow extends DataClass implements Insertable<SettingsRow> {
  final int id;
  final String themeId;
  final String presetId;
  final int focusSeconds;
  final int breakSeconds;
  final int cycles;
  final String? focusPlaylistId;
  final double musicGain;
  final double cueGain;
  final int cueEnabled;
  final int hapticEnabled;
  final int dndEnabled;
  final int keepAwake;
  final int focusShuffle;
  const SettingsRow({
    required this.id,
    required this.themeId,
    required this.presetId,
    required this.focusSeconds,
    required this.breakSeconds,
    required this.cycles,
    this.focusPlaylistId,
    required this.musicGain,
    required this.cueGain,
    required this.cueEnabled,
    required this.hapticEnabled,
    required this.dndEnabled,
    required this.keepAwake,
    required this.focusShuffle,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['theme_id'] = Variable<String>(themeId);
    map['preset_id'] = Variable<String>(presetId);
    map['focus_seconds'] = Variable<int>(focusSeconds);
    map['break_seconds'] = Variable<int>(breakSeconds);
    map['cycles'] = Variable<int>(cycles);
    if (!nullToAbsent || focusPlaylistId != null) {
      map['focus_playlist_id'] = Variable<String>(focusPlaylistId);
    }
    map['music_gain'] = Variable<double>(musicGain);
    map['cue_gain'] = Variable<double>(cueGain);
    map['cue_enabled'] = Variable<int>(cueEnabled);
    map['haptic_enabled'] = Variable<int>(hapticEnabled);
    map['dnd_enabled'] = Variable<int>(dndEnabled);
    map['keep_awake'] = Variable<int>(keepAwake);
    map['focus_shuffle'] = Variable<int>(focusShuffle);
    return map;
  }

  SettingsCompanion toCompanion(bool nullToAbsent) {
    return SettingsCompanion(
      id: Value(id),
      themeId: Value(themeId),
      presetId: Value(presetId),
      focusSeconds: Value(focusSeconds),
      breakSeconds: Value(breakSeconds),
      cycles: Value(cycles),
      focusPlaylistId: focusPlaylistId == null && nullToAbsent
          ? const Value.absent()
          : Value(focusPlaylistId),
      musicGain: Value(musicGain),
      cueGain: Value(cueGain),
      cueEnabled: Value(cueEnabled),
      hapticEnabled: Value(hapticEnabled),
      dndEnabled: Value(dndEnabled),
      keepAwake: Value(keepAwake),
      focusShuffle: Value(focusShuffle),
    );
  }

  factory SettingsRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SettingsRow(
      id: serializer.fromJson<int>(json['id']),
      themeId: serializer.fromJson<String>(json['theme_id']),
      presetId: serializer.fromJson<String>(json['preset_id']),
      focusSeconds: serializer.fromJson<int>(json['focus_seconds']),
      breakSeconds: serializer.fromJson<int>(json['break_seconds']),
      cycles: serializer.fromJson<int>(json['cycles']),
      focusPlaylistId: serializer.fromJson<String?>(json['focus_playlist_id']),
      musicGain: serializer.fromJson<double>(json['music_gain']),
      cueGain: serializer.fromJson<double>(json['cue_gain']),
      cueEnabled: serializer.fromJson<int>(json['cue_enabled']),
      hapticEnabled: serializer.fromJson<int>(json['haptic_enabled']),
      dndEnabled: serializer.fromJson<int>(json['dnd_enabled']),
      keepAwake: serializer.fromJson<int>(json['keep_awake']),
      focusShuffle: serializer.fromJson<int>(json['focus_shuffle']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'theme_id': serializer.toJson<String>(themeId),
      'preset_id': serializer.toJson<String>(presetId),
      'focus_seconds': serializer.toJson<int>(focusSeconds),
      'break_seconds': serializer.toJson<int>(breakSeconds),
      'cycles': serializer.toJson<int>(cycles),
      'focus_playlist_id': serializer.toJson<String?>(focusPlaylistId),
      'music_gain': serializer.toJson<double>(musicGain),
      'cue_gain': serializer.toJson<double>(cueGain),
      'cue_enabled': serializer.toJson<int>(cueEnabled),
      'haptic_enabled': serializer.toJson<int>(hapticEnabled),
      'dnd_enabled': serializer.toJson<int>(dndEnabled),
      'keep_awake': serializer.toJson<int>(keepAwake),
      'focus_shuffle': serializer.toJson<int>(focusShuffle),
    };
  }

  SettingsRow copyWith({
    int? id,
    String? themeId,
    String? presetId,
    int? focusSeconds,
    int? breakSeconds,
    int? cycles,
    Value<String?> focusPlaylistId = const Value.absent(),
    double? musicGain,
    double? cueGain,
    int? cueEnabled,
    int? hapticEnabled,
    int? dndEnabled,
    int? keepAwake,
    int? focusShuffle,
  }) => SettingsRow(
    id: id ?? this.id,
    themeId: themeId ?? this.themeId,
    presetId: presetId ?? this.presetId,
    focusSeconds: focusSeconds ?? this.focusSeconds,
    breakSeconds: breakSeconds ?? this.breakSeconds,
    cycles: cycles ?? this.cycles,
    focusPlaylistId: focusPlaylistId.present
        ? focusPlaylistId.value
        : this.focusPlaylistId,
    musicGain: musicGain ?? this.musicGain,
    cueGain: cueGain ?? this.cueGain,
    cueEnabled: cueEnabled ?? this.cueEnabled,
    hapticEnabled: hapticEnabled ?? this.hapticEnabled,
    dndEnabled: dndEnabled ?? this.dndEnabled,
    keepAwake: keepAwake ?? this.keepAwake,
    focusShuffle: focusShuffle ?? this.focusShuffle,
  );
  SettingsRow copyWithCompanion(SettingsCompanion data) {
    return SettingsRow(
      id: data.id.present ? data.id.value : this.id,
      themeId: data.themeId.present ? data.themeId.value : this.themeId,
      presetId: data.presetId.present ? data.presetId.value : this.presetId,
      focusSeconds: data.focusSeconds.present
          ? data.focusSeconds.value
          : this.focusSeconds,
      breakSeconds: data.breakSeconds.present
          ? data.breakSeconds.value
          : this.breakSeconds,
      cycles: data.cycles.present ? data.cycles.value : this.cycles,
      focusPlaylistId: data.focusPlaylistId.present
          ? data.focusPlaylistId.value
          : this.focusPlaylistId,
      musicGain: data.musicGain.present ? data.musicGain.value : this.musicGain,
      cueGain: data.cueGain.present ? data.cueGain.value : this.cueGain,
      cueEnabled: data.cueEnabled.present
          ? data.cueEnabled.value
          : this.cueEnabled,
      hapticEnabled: data.hapticEnabled.present
          ? data.hapticEnabled.value
          : this.hapticEnabled,
      dndEnabled: data.dndEnabled.present
          ? data.dndEnabled.value
          : this.dndEnabled,
      keepAwake: data.keepAwake.present ? data.keepAwake.value : this.keepAwake,
      focusShuffle: data.focusShuffle.present
          ? data.focusShuffle.value
          : this.focusShuffle,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SettingsRow(')
          ..write('id: $id, ')
          ..write('themeId: $themeId, ')
          ..write('presetId: $presetId, ')
          ..write('focusSeconds: $focusSeconds, ')
          ..write('breakSeconds: $breakSeconds, ')
          ..write('cycles: $cycles, ')
          ..write('focusPlaylistId: $focusPlaylistId, ')
          ..write('musicGain: $musicGain, ')
          ..write('cueGain: $cueGain, ')
          ..write('cueEnabled: $cueEnabled, ')
          ..write('hapticEnabled: $hapticEnabled, ')
          ..write('dndEnabled: $dndEnabled, ')
          ..write('keepAwake: $keepAwake, ')
          ..write('focusShuffle: $focusShuffle')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    themeId,
    presetId,
    focusSeconds,
    breakSeconds,
    cycles,
    focusPlaylistId,
    musicGain,
    cueGain,
    cueEnabled,
    hapticEnabled,
    dndEnabled,
    keepAwake,
    focusShuffle,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SettingsRow &&
          other.id == this.id &&
          other.themeId == this.themeId &&
          other.presetId == this.presetId &&
          other.focusSeconds == this.focusSeconds &&
          other.breakSeconds == this.breakSeconds &&
          other.cycles == this.cycles &&
          other.focusPlaylistId == this.focusPlaylistId &&
          other.musicGain == this.musicGain &&
          other.cueGain == this.cueGain &&
          other.cueEnabled == this.cueEnabled &&
          other.hapticEnabled == this.hapticEnabled &&
          other.dndEnabled == this.dndEnabled &&
          other.keepAwake == this.keepAwake &&
          other.focusShuffle == this.focusShuffle);
}

class SettingsCompanion extends UpdateCompanion<SettingsRow> {
  final Value<int> id;
  final Value<String> themeId;
  final Value<String> presetId;
  final Value<int> focusSeconds;
  final Value<int> breakSeconds;
  final Value<int> cycles;
  final Value<String?> focusPlaylistId;
  final Value<double> musicGain;
  final Value<double> cueGain;
  final Value<int> cueEnabled;
  final Value<int> hapticEnabled;
  final Value<int> dndEnabled;
  final Value<int> keepAwake;
  final Value<int> focusShuffle;
  const SettingsCompanion({
    this.id = const Value.absent(),
    this.themeId = const Value.absent(),
    this.presetId = const Value.absent(),
    this.focusSeconds = const Value.absent(),
    this.breakSeconds = const Value.absent(),
    this.cycles = const Value.absent(),
    this.focusPlaylistId = const Value.absent(),
    this.musicGain = const Value.absent(),
    this.cueGain = const Value.absent(),
    this.cueEnabled = const Value.absent(),
    this.hapticEnabled = const Value.absent(),
    this.dndEnabled = const Value.absent(),
    this.keepAwake = const Value.absent(),
    this.focusShuffle = const Value.absent(),
  });
  SettingsCompanion.insert({
    this.id = const Value.absent(),
    this.themeId = const Value.absent(),
    this.presetId = const Value.absent(),
    this.focusSeconds = const Value.absent(),
    this.breakSeconds = const Value.absent(),
    this.cycles = const Value.absent(),
    this.focusPlaylistId = const Value.absent(),
    this.musicGain = const Value.absent(),
    this.cueGain = const Value.absent(),
    this.cueEnabled = const Value.absent(),
    this.hapticEnabled = const Value.absent(),
    this.dndEnabled = const Value.absent(),
    this.keepAwake = const Value.absent(),
    this.focusShuffle = const Value.absent(),
  });
  static Insertable<SettingsRow> custom({
    Expression<int>? id,
    Expression<String>? themeId,
    Expression<String>? presetId,
    Expression<int>? focusSeconds,
    Expression<int>? breakSeconds,
    Expression<int>? cycles,
    Expression<String>? focusPlaylistId,
    Expression<double>? musicGain,
    Expression<double>? cueGain,
    Expression<int>? cueEnabled,
    Expression<int>? hapticEnabled,
    Expression<int>? dndEnabled,
    Expression<int>? keepAwake,
    Expression<int>? focusShuffle,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (themeId != null) 'theme_id': themeId,
      if (presetId != null) 'preset_id': presetId,
      if (focusSeconds != null) 'focus_seconds': focusSeconds,
      if (breakSeconds != null) 'break_seconds': breakSeconds,
      if (cycles != null) 'cycles': cycles,
      if (focusPlaylistId != null) 'focus_playlist_id': focusPlaylistId,
      if (musicGain != null) 'music_gain': musicGain,
      if (cueGain != null) 'cue_gain': cueGain,
      if (cueEnabled != null) 'cue_enabled': cueEnabled,
      if (hapticEnabled != null) 'haptic_enabled': hapticEnabled,
      if (dndEnabled != null) 'dnd_enabled': dndEnabled,
      if (keepAwake != null) 'keep_awake': keepAwake,
      if (focusShuffle != null) 'focus_shuffle': focusShuffle,
    });
  }

  SettingsCompanion copyWith({
    Value<int>? id,
    Value<String>? themeId,
    Value<String>? presetId,
    Value<int>? focusSeconds,
    Value<int>? breakSeconds,
    Value<int>? cycles,
    Value<String?>? focusPlaylistId,
    Value<double>? musicGain,
    Value<double>? cueGain,
    Value<int>? cueEnabled,
    Value<int>? hapticEnabled,
    Value<int>? dndEnabled,
    Value<int>? keepAwake,
    Value<int>? focusShuffle,
  }) {
    return SettingsCompanion(
      id: id ?? this.id,
      themeId: themeId ?? this.themeId,
      presetId: presetId ?? this.presetId,
      focusSeconds: focusSeconds ?? this.focusSeconds,
      breakSeconds: breakSeconds ?? this.breakSeconds,
      cycles: cycles ?? this.cycles,
      focusPlaylistId: focusPlaylistId ?? this.focusPlaylistId,
      musicGain: musicGain ?? this.musicGain,
      cueGain: cueGain ?? this.cueGain,
      cueEnabled: cueEnabled ?? this.cueEnabled,
      hapticEnabled: hapticEnabled ?? this.hapticEnabled,
      dndEnabled: dndEnabled ?? this.dndEnabled,
      keepAwake: keepAwake ?? this.keepAwake,
      focusShuffle: focusShuffle ?? this.focusShuffle,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (themeId.present) {
      map['theme_id'] = Variable<String>(themeId.value);
    }
    if (presetId.present) {
      map['preset_id'] = Variable<String>(presetId.value);
    }
    if (focusSeconds.present) {
      map['focus_seconds'] = Variable<int>(focusSeconds.value);
    }
    if (breakSeconds.present) {
      map['break_seconds'] = Variable<int>(breakSeconds.value);
    }
    if (cycles.present) {
      map['cycles'] = Variable<int>(cycles.value);
    }
    if (focusPlaylistId.present) {
      map['focus_playlist_id'] = Variable<String>(focusPlaylistId.value);
    }
    if (musicGain.present) {
      map['music_gain'] = Variable<double>(musicGain.value);
    }
    if (cueGain.present) {
      map['cue_gain'] = Variable<double>(cueGain.value);
    }
    if (cueEnabled.present) {
      map['cue_enabled'] = Variable<int>(cueEnabled.value);
    }
    if (hapticEnabled.present) {
      map['haptic_enabled'] = Variable<int>(hapticEnabled.value);
    }
    if (dndEnabled.present) {
      map['dnd_enabled'] = Variable<int>(dndEnabled.value);
    }
    if (keepAwake.present) {
      map['keep_awake'] = Variable<int>(keepAwake.value);
    }
    if (focusShuffle.present) {
      map['focus_shuffle'] = Variable<int>(focusShuffle.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SettingsCompanion(')
          ..write('id: $id, ')
          ..write('themeId: $themeId, ')
          ..write('presetId: $presetId, ')
          ..write('focusSeconds: $focusSeconds, ')
          ..write('breakSeconds: $breakSeconds, ')
          ..write('cycles: $cycles, ')
          ..write('focusPlaylistId: $focusPlaylistId, ')
          ..write('musicGain: $musicGain, ')
          ..write('cueGain: $cueGain, ')
          ..write('cueEnabled: $cueEnabled, ')
          ..write('hapticEnabled: $hapticEnabled, ')
          ..write('dndEnabled: $dndEnabled, ')
          ..write('keepAwake: $keepAwake, ')
          ..write('focusShuffle: $focusShuffle')
          ..write(')'))
        .toString();
  }
}

class ActiveSession extends Table
    with TableInfo<ActiveSession, ActiveSessionRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  ActiveSession(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _singletonIdMeta = const VerificationMeta(
    'singletonId',
  );
  late final GeneratedColumn<int> singletonId = GeneratedColumn<int>(
    'singleton_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'PRIMARY KEY CHECK (singleton_id = 1)',
  );
  static const VerificationMeta _sessionIdMeta = const VerificationMeta(
    'sessionId',
  );
  late final GeneratedColumn<String> sessionId = GeneratedColumn<String>(
    'session_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL UNIQUE',
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (status IN (\'running\', \'paused\', \'completed\', \'cancelled\'))',
  );
  static const VerificationMeta _configJsonMeta = const VerificationMeta(
    'configJson',
  );
  late final GeneratedColumn<String> configJson = GeneratedColumn<String>(
    'config_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _configVersionMeta = const VerificationMeta(
    'configVersion',
  );
  late final GeneratedColumn<int> configVersion = GeneratedColumn<int>(
    'config_version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 1',
    defaultValue: const CustomExpression('1'),
  );
  static const VerificationMeta _phaseOrdinalMeta = const VerificationMeta(
    'phaseOrdinal',
  );
  late final GeneratedColumn<int> phaseOrdinal = GeneratedColumn<int>(
    'phase_ordinal',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (phase_ordinal >= 0)',
  );
  static const VerificationMeta _deadlineUtcMsMeta = const VerificationMeta(
    'deadlineUtcMs',
  );
  late final GeneratedColumn<int> deadlineUtcMs = GeneratedColumn<int>(
    'deadline_utc_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _deadlineMonotonicMsMeta =
      const VerificationMeta('deadlineMonotonicMs');
  late final GeneratedColumn<int> deadlineMonotonicMs = GeneratedColumn<int>(
    'deadline_monotonic_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _bootTokenMeta = const VerificationMeta(
    'bootToken',
  );
  late final GeneratedColumn<String> bootToken = GeneratedColumn<String>(
    'boot_token',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _pausedRemainingMsMeta = const VerificationMeta(
    'pausedRemainingMs',
  );
  late final GeneratedColumn<int> pausedRemainingMs = GeneratedColumn<int>(
    'paused_remaining_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (paused_remaining_ms >= 0)',
  );
  static const VerificationMeta _lastCueSecondMeta = const VerificationMeta(
    'lastCueSecond',
  );
  late final GeneratedColumn<int> lastCueSecond = GeneratedColumn<int>(
    'last_cue_second',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (last_cue_second BETWEEN 1 AND 5)',
  );
  static const VerificationMeta _revisionMeta = const VerificationMeta(
    'revision',
  );
  late final GeneratedColumn<int> revision = GeneratedColumn<int>(
    'revision',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (revision >= 0)',
  );
  static const VerificationMeta _startedAtMsMeta = const VerificationMeta(
    'startedAtMs',
  );
  late final GeneratedColumn<int> startedAtMs = GeneratedColumn<int>(
    'started_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _updatedAtMsMeta = const VerificationMeta(
    'updatedAtMs',
  );
  late final GeneratedColumn<int> updatedAtMs = GeneratedColumn<int>(
    'updated_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  @override
  List<GeneratedColumn> get $columns => [
    singletonId,
    sessionId,
    status,
    configJson,
    configVersion,
    phaseOrdinal,
    deadlineUtcMs,
    deadlineMonotonicMs,
    bootToken,
    pausedRemainingMs,
    lastCueSecond,
    revision,
    startedAtMs,
    updatedAtMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'active_session';
  @override
  VerificationContext validateIntegrity(
    Insertable<ActiveSessionRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('singleton_id')) {
      context.handle(
        _singletonIdMeta,
        singletonId.isAcceptableOrUnknown(
          data['singleton_id']!,
          _singletonIdMeta,
        ),
      );
    }
    if (data.containsKey('session_id')) {
      context.handle(
        _sessionIdMeta,
        sessionId.isAcceptableOrUnknown(data['session_id']!, _sessionIdMeta),
      );
    } else if (isInserting) {
      context.missing(_sessionIdMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    if (data.containsKey('config_json')) {
      context.handle(
        _configJsonMeta,
        configJson.isAcceptableOrUnknown(data['config_json']!, _configJsonMeta),
      );
    } else if (isInserting) {
      context.missing(_configJsonMeta);
    }
    if (data.containsKey('config_version')) {
      context.handle(
        _configVersionMeta,
        configVersion.isAcceptableOrUnknown(
          data['config_version']!,
          _configVersionMeta,
        ),
      );
    }
    if (data.containsKey('phase_ordinal')) {
      context.handle(
        _phaseOrdinalMeta,
        phaseOrdinal.isAcceptableOrUnknown(
          data['phase_ordinal']!,
          _phaseOrdinalMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_phaseOrdinalMeta);
    }
    if (data.containsKey('deadline_utc_ms')) {
      context.handle(
        _deadlineUtcMsMeta,
        deadlineUtcMs.isAcceptableOrUnknown(
          data['deadline_utc_ms']!,
          _deadlineUtcMsMeta,
        ),
      );
    }
    if (data.containsKey('deadline_monotonic_ms')) {
      context.handle(
        _deadlineMonotonicMsMeta,
        deadlineMonotonicMs.isAcceptableOrUnknown(
          data['deadline_monotonic_ms']!,
          _deadlineMonotonicMsMeta,
        ),
      );
    }
    if (data.containsKey('boot_token')) {
      context.handle(
        _bootTokenMeta,
        bootToken.isAcceptableOrUnknown(data['boot_token']!, _bootTokenMeta),
      );
    }
    if (data.containsKey('paused_remaining_ms')) {
      context.handle(
        _pausedRemainingMsMeta,
        pausedRemainingMs.isAcceptableOrUnknown(
          data['paused_remaining_ms']!,
          _pausedRemainingMsMeta,
        ),
      );
    }
    if (data.containsKey('last_cue_second')) {
      context.handle(
        _lastCueSecondMeta,
        lastCueSecond.isAcceptableOrUnknown(
          data['last_cue_second']!,
          _lastCueSecondMeta,
        ),
      );
    }
    if (data.containsKey('revision')) {
      context.handle(
        _revisionMeta,
        revision.isAcceptableOrUnknown(data['revision']!, _revisionMeta),
      );
    } else if (isInserting) {
      context.missing(_revisionMeta);
    }
    if (data.containsKey('started_at_ms')) {
      context.handle(
        _startedAtMsMeta,
        startedAtMs.isAcceptableOrUnknown(
          data['started_at_ms']!,
          _startedAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_startedAtMsMeta);
    }
    if (data.containsKey('updated_at_ms')) {
      context.handle(
        _updatedAtMsMeta,
        updatedAtMs.isAcceptableOrUnknown(
          data['updated_at_ms']!,
          _updatedAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {singletonId};
  @override
  ActiveSessionRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ActiveSessionRow(
      singletonId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}singleton_id'],
      )!,
      sessionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}session_id'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      configJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}config_json'],
      )!,
      configVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}config_version'],
      )!,
      phaseOrdinal: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}phase_ordinal'],
      )!,
      deadlineUtcMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deadline_utc_ms'],
      ),
      deadlineMonotonicMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deadline_monotonic_ms'],
      ),
      bootToken: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}boot_token'],
      ),
      pausedRemainingMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}paused_remaining_ms'],
      ),
      lastCueSecond: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_cue_second'],
      ),
      revision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}revision'],
      )!,
      startedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}started_at_ms'],
      )!,
      updatedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at_ms'],
      )!,
    );
  }

  @override
  ActiveSession createAlias(String alias) {
    return ActiveSession(attachedDatabase, alias);
  }

  @override
  List<String> get customConstraints => const [
    'CHECK(status != \'running\' OR deadline_utc_ms IS NOT NULL)',
    'CHECK(status != \'paused\' OR paused_remaining_ms IS NOT NULL)',
  ];
  @override
  bool get dontWriteConstraints => true;
}

class ActiveSessionRow extends DataClass
    implements Insertable<ActiveSessionRow> {
  final int singletonId;
  final String sessionId;
  final String status;
  final String configJson;
  final int configVersion;
  final int phaseOrdinal;
  final int? deadlineUtcMs;
  final int? deadlineMonotonicMs;
  final String? bootToken;
  final int? pausedRemainingMs;
  final int? lastCueSecond;
  final int revision;
  final int startedAtMs;
  final int updatedAtMs;
  const ActiveSessionRow({
    required this.singletonId,
    required this.sessionId,
    required this.status,
    required this.configJson,
    required this.configVersion,
    required this.phaseOrdinal,
    this.deadlineUtcMs,
    this.deadlineMonotonicMs,
    this.bootToken,
    this.pausedRemainingMs,
    this.lastCueSecond,
    required this.revision,
    required this.startedAtMs,
    required this.updatedAtMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['singleton_id'] = Variable<int>(singletonId);
    map['session_id'] = Variable<String>(sessionId);
    map['status'] = Variable<String>(status);
    map['config_json'] = Variable<String>(configJson);
    map['config_version'] = Variable<int>(configVersion);
    map['phase_ordinal'] = Variable<int>(phaseOrdinal);
    if (!nullToAbsent || deadlineUtcMs != null) {
      map['deadline_utc_ms'] = Variable<int>(deadlineUtcMs);
    }
    if (!nullToAbsent || deadlineMonotonicMs != null) {
      map['deadline_monotonic_ms'] = Variable<int>(deadlineMonotonicMs);
    }
    if (!nullToAbsent || bootToken != null) {
      map['boot_token'] = Variable<String>(bootToken);
    }
    if (!nullToAbsent || pausedRemainingMs != null) {
      map['paused_remaining_ms'] = Variable<int>(pausedRemainingMs);
    }
    if (!nullToAbsent || lastCueSecond != null) {
      map['last_cue_second'] = Variable<int>(lastCueSecond);
    }
    map['revision'] = Variable<int>(revision);
    map['started_at_ms'] = Variable<int>(startedAtMs);
    map['updated_at_ms'] = Variable<int>(updatedAtMs);
    return map;
  }

  ActiveSessionCompanion toCompanion(bool nullToAbsent) {
    return ActiveSessionCompanion(
      singletonId: Value(singletonId),
      sessionId: Value(sessionId),
      status: Value(status),
      configJson: Value(configJson),
      configVersion: Value(configVersion),
      phaseOrdinal: Value(phaseOrdinal),
      deadlineUtcMs: deadlineUtcMs == null && nullToAbsent
          ? const Value.absent()
          : Value(deadlineUtcMs),
      deadlineMonotonicMs: deadlineMonotonicMs == null && nullToAbsent
          ? const Value.absent()
          : Value(deadlineMonotonicMs),
      bootToken: bootToken == null && nullToAbsent
          ? const Value.absent()
          : Value(bootToken),
      pausedRemainingMs: pausedRemainingMs == null && nullToAbsent
          ? const Value.absent()
          : Value(pausedRemainingMs),
      lastCueSecond: lastCueSecond == null && nullToAbsent
          ? const Value.absent()
          : Value(lastCueSecond),
      revision: Value(revision),
      startedAtMs: Value(startedAtMs),
      updatedAtMs: Value(updatedAtMs),
    );
  }

  factory ActiveSessionRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ActiveSessionRow(
      singletonId: serializer.fromJson<int>(json['singleton_id']),
      sessionId: serializer.fromJson<String>(json['session_id']),
      status: serializer.fromJson<String>(json['status']),
      configJson: serializer.fromJson<String>(json['config_json']),
      configVersion: serializer.fromJson<int>(json['config_version']),
      phaseOrdinal: serializer.fromJson<int>(json['phase_ordinal']),
      deadlineUtcMs: serializer.fromJson<int?>(json['deadline_utc_ms']),
      deadlineMonotonicMs: serializer.fromJson<int?>(
        json['deadline_monotonic_ms'],
      ),
      bootToken: serializer.fromJson<String?>(json['boot_token']),
      pausedRemainingMs: serializer.fromJson<int?>(json['paused_remaining_ms']),
      lastCueSecond: serializer.fromJson<int?>(json['last_cue_second']),
      revision: serializer.fromJson<int>(json['revision']),
      startedAtMs: serializer.fromJson<int>(json['started_at_ms']),
      updatedAtMs: serializer.fromJson<int>(json['updated_at_ms']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'singleton_id': serializer.toJson<int>(singletonId),
      'session_id': serializer.toJson<String>(sessionId),
      'status': serializer.toJson<String>(status),
      'config_json': serializer.toJson<String>(configJson),
      'config_version': serializer.toJson<int>(configVersion),
      'phase_ordinal': serializer.toJson<int>(phaseOrdinal),
      'deadline_utc_ms': serializer.toJson<int?>(deadlineUtcMs),
      'deadline_monotonic_ms': serializer.toJson<int?>(deadlineMonotonicMs),
      'boot_token': serializer.toJson<String?>(bootToken),
      'paused_remaining_ms': serializer.toJson<int?>(pausedRemainingMs),
      'last_cue_second': serializer.toJson<int?>(lastCueSecond),
      'revision': serializer.toJson<int>(revision),
      'started_at_ms': serializer.toJson<int>(startedAtMs),
      'updated_at_ms': serializer.toJson<int>(updatedAtMs),
    };
  }

  ActiveSessionRow copyWith({
    int? singletonId,
    String? sessionId,
    String? status,
    String? configJson,
    int? configVersion,
    int? phaseOrdinal,
    Value<int?> deadlineUtcMs = const Value.absent(),
    Value<int?> deadlineMonotonicMs = const Value.absent(),
    Value<String?> bootToken = const Value.absent(),
    Value<int?> pausedRemainingMs = const Value.absent(),
    Value<int?> lastCueSecond = const Value.absent(),
    int? revision,
    int? startedAtMs,
    int? updatedAtMs,
  }) => ActiveSessionRow(
    singletonId: singletonId ?? this.singletonId,
    sessionId: sessionId ?? this.sessionId,
    status: status ?? this.status,
    configJson: configJson ?? this.configJson,
    configVersion: configVersion ?? this.configVersion,
    phaseOrdinal: phaseOrdinal ?? this.phaseOrdinal,
    deadlineUtcMs: deadlineUtcMs.present
        ? deadlineUtcMs.value
        : this.deadlineUtcMs,
    deadlineMonotonicMs: deadlineMonotonicMs.present
        ? deadlineMonotonicMs.value
        : this.deadlineMonotonicMs,
    bootToken: bootToken.present ? bootToken.value : this.bootToken,
    pausedRemainingMs: pausedRemainingMs.present
        ? pausedRemainingMs.value
        : this.pausedRemainingMs,
    lastCueSecond: lastCueSecond.present
        ? lastCueSecond.value
        : this.lastCueSecond,
    revision: revision ?? this.revision,
    startedAtMs: startedAtMs ?? this.startedAtMs,
    updatedAtMs: updatedAtMs ?? this.updatedAtMs,
  );
  ActiveSessionRow copyWithCompanion(ActiveSessionCompanion data) {
    return ActiveSessionRow(
      singletonId: data.singletonId.present
          ? data.singletonId.value
          : this.singletonId,
      sessionId: data.sessionId.present ? data.sessionId.value : this.sessionId,
      status: data.status.present ? data.status.value : this.status,
      configJson: data.configJson.present
          ? data.configJson.value
          : this.configJson,
      configVersion: data.configVersion.present
          ? data.configVersion.value
          : this.configVersion,
      phaseOrdinal: data.phaseOrdinal.present
          ? data.phaseOrdinal.value
          : this.phaseOrdinal,
      deadlineUtcMs: data.deadlineUtcMs.present
          ? data.deadlineUtcMs.value
          : this.deadlineUtcMs,
      deadlineMonotonicMs: data.deadlineMonotonicMs.present
          ? data.deadlineMonotonicMs.value
          : this.deadlineMonotonicMs,
      bootToken: data.bootToken.present ? data.bootToken.value : this.bootToken,
      pausedRemainingMs: data.pausedRemainingMs.present
          ? data.pausedRemainingMs.value
          : this.pausedRemainingMs,
      lastCueSecond: data.lastCueSecond.present
          ? data.lastCueSecond.value
          : this.lastCueSecond,
      revision: data.revision.present ? data.revision.value : this.revision,
      startedAtMs: data.startedAtMs.present
          ? data.startedAtMs.value
          : this.startedAtMs,
      updatedAtMs: data.updatedAtMs.present
          ? data.updatedAtMs.value
          : this.updatedAtMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ActiveSessionRow(')
          ..write('singletonId: $singletonId, ')
          ..write('sessionId: $sessionId, ')
          ..write('status: $status, ')
          ..write('configJson: $configJson, ')
          ..write('configVersion: $configVersion, ')
          ..write('phaseOrdinal: $phaseOrdinal, ')
          ..write('deadlineUtcMs: $deadlineUtcMs, ')
          ..write('deadlineMonotonicMs: $deadlineMonotonicMs, ')
          ..write('bootToken: $bootToken, ')
          ..write('pausedRemainingMs: $pausedRemainingMs, ')
          ..write('lastCueSecond: $lastCueSecond, ')
          ..write('revision: $revision, ')
          ..write('startedAtMs: $startedAtMs, ')
          ..write('updatedAtMs: $updatedAtMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    singletonId,
    sessionId,
    status,
    configJson,
    configVersion,
    phaseOrdinal,
    deadlineUtcMs,
    deadlineMonotonicMs,
    bootToken,
    pausedRemainingMs,
    lastCueSecond,
    revision,
    startedAtMs,
    updatedAtMs,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ActiveSessionRow &&
          other.singletonId == this.singletonId &&
          other.sessionId == this.sessionId &&
          other.status == this.status &&
          other.configJson == this.configJson &&
          other.configVersion == this.configVersion &&
          other.phaseOrdinal == this.phaseOrdinal &&
          other.deadlineUtcMs == this.deadlineUtcMs &&
          other.deadlineMonotonicMs == this.deadlineMonotonicMs &&
          other.bootToken == this.bootToken &&
          other.pausedRemainingMs == this.pausedRemainingMs &&
          other.lastCueSecond == this.lastCueSecond &&
          other.revision == this.revision &&
          other.startedAtMs == this.startedAtMs &&
          other.updatedAtMs == this.updatedAtMs);
}

class ActiveSessionCompanion extends UpdateCompanion<ActiveSessionRow> {
  final Value<int> singletonId;
  final Value<String> sessionId;
  final Value<String> status;
  final Value<String> configJson;
  final Value<int> configVersion;
  final Value<int> phaseOrdinal;
  final Value<int?> deadlineUtcMs;
  final Value<int?> deadlineMonotonicMs;
  final Value<String?> bootToken;
  final Value<int?> pausedRemainingMs;
  final Value<int?> lastCueSecond;
  final Value<int> revision;
  final Value<int> startedAtMs;
  final Value<int> updatedAtMs;
  const ActiveSessionCompanion({
    this.singletonId = const Value.absent(),
    this.sessionId = const Value.absent(),
    this.status = const Value.absent(),
    this.configJson = const Value.absent(),
    this.configVersion = const Value.absent(),
    this.phaseOrdinal = const Value.absent(),
    this.deadlineUtcMs = const Value.absent(),
    this.deadlineMonotonicMs = const Value.absent(),
    this.bootToken = const Value.absent(),
    this.pausedRemainingMs = const Value.absent(),
    this.lastCueSecond = const Value.absent(),
    this.revision = const Value.absent(),
    this.startedAtMs = const Value.absent(),
    this.updatedAtMs = const Value.absent(),
  });
  ActiveSessionCompanion.insert({
    this.singletonId = const Value.absent(),
    required String sessionId,
    required String status,
    required String configJson,
    this.configVersion = const Value.absent(),
    required int phaseOrdinal,
    this.deadlineUtcMs = const Value.absent(),
    this.deadlineMonotonicMs = const Value.absent(),
    this.bootToken = const Value.absent(),
    this.pausedRemainingMs = const Value.absent(),
    this.lastCueSecond = const Value.absent(),
    required int revision,
    required int startedAtMs,
    required int updatedAtMs,
  }) : sessionId = Value(sessionId),
       status = Value(status),
       configJson = Value(configJson),
       phaseOrdinal = Value(phaseOrdinal),
       revision = Value(revision),
       startedAtMs = Value(startedAtMs),
       updatedAtMs = Value(updatedAtMs);
  static Insertable<ActiveSessionRow> custom({
    Expression<int>? singletonId,
    Expression<String>? sessionId,
    Expression<String>? status,
    Expression<String>? configJson,
    Expression<int>? configVersion,
    Expression<int>? phaseOrdinal,
    Expression<int>? deadlineUtcMs,
    Expression<int>? deadlineMonotonicMs,
    Expression<String>? bootToken,
    Expression<int>? pausedRemainingMs,
    Expression<int>? lastCueSecond,
    Expression<int>? revision,
    Expression<int>? startedAtMs,
    Expression<int>? updatedAtMs,
  }) {
    return RawValuesInsertable({
      if (singletonId != null) 'singleton_id': singletonId,
      if (sessionId != null) 'session_id': sessionId,
      if (status != null) 'status': status,
      if (configJson != null) 'config_json': configJson,
      if (configVersion != null) 'config_version': configVersion,
      if (phaseOrdinal != null) 'phase_ordinal': phaseOrdinal,
      if (deadlineUtcMs != null) 'deadline_utc_ms': deadlineUtcMs,
      if (deadlineMonotonicMs != null)
        'deadline_monotonic_ms': deadlineMonotonicMs,
      if (bootToken != null) 'boot_token': bootToken,
      if (pausedRemainingMs != null) 'paused_remaining_ms': pausedRemainingMs,
      if (lastCueSecond != null) 'last_cue_second': lastCueSecond,
      if (revision != null) 'revision': revision,
      if (startedAtMs != null) 'started_at_ms': startedAtMs,
      if (updatedAtMs != null) 'updated_at_ms': updatedAtMs,
    });
  }

  ActiveSessionCompanion copyWith({
    Value<int>? singletonId,
    Value<String>? sessionId,
    Value<String>? status,
    Value<String>? configJson,
    Value<int>? configVersion,
    Value<int>? phaseOrdinal,
    Value<int?>? deadlineUtcMs,
    Value<int?>? deadlineMonotonicMs,
    Value<String?>? bootToken,
    Value<int?>? pausedRemainingMs,
    Value<int?>? lastCueSecond,
    Value<int>? revision,
    Value<int>? startedAtMs,
    Value<int>? updatedAtMs,
  }) {
    return ActiveSessionCompanion(
      singletonId: singletonId ?? this.singletonId,
      sessionId: sessionId ?? this.sessionId,
      status: status ?? this.status,
      configJson: configJson ?? this.configJson,
      configVersion: configVersion ?? this.configVersion,
      phaseOrdinal: phaseOrdinal ?? this.phaseOrdinal,
      deadlineUtcMs: deadlineUtcMs ?? this.deadlineUtcMs,
      deadlineMonotonicMs: deadlineMonotonicMs ?? this.deadlineMonotonicMs,
      bootToken: bootToken ?? this.bootToken,
      pausedRemainingMs: pausedRemainingMs ?? this.pausedRemainingMs,
      lastCueSecond: lastCueSecond ?? this.lastCueSecond,
      revision: revision ?? this.revision,
      startedAtMs: startedAtMs ?? this.startedAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (singletonId.present) {
      map['singleton_id'] = Variable<int>(singletonId.value);
    }
    if (sessionId.present) {
      map['session_id'] = Variable<String>(sessionId.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (configJson.present) {
      map['config_json'] = Variable<String>(configJson.value);
    }
    if (configVersion.present) {
      map['config_version'] = Variable<int>(configVersion.value);
    }
    if (phaseOrdinal.present) {
      map['phase_ordinal'] = Variable<int>(phaseOrdinal.value);
    }
    if (deadlineUtcMs.present) {
      map['deadline_utc_ms'] = Variable<int>(deadlineUtcMs.value);
    }
    if (deadlineMonotonicMs.present) {
      map['deadline_monotonic_ms'] = Variable<int>(deadlineMonotonicMs.value);
    }
    if (bootToken.present) {
      map['boot_token'] = Variable<String>(bootToken.value);
    }
    if (pausedRemainingMs.present) {
      map['paused_remaining_ms'] = Variable<int>(pausedRemainingMs.value);
    }
    if (lastCueSecond.present) {
      map['last_cue_second'] = Variable<int>(lastCueSecond.value);
    }
    if (revision.present) {
      map['revision'] = Variable<int>(revision.value);
    }
    if (startedAtMs.present) {
      map['started_at_ms'] = Variable<int>(startedAtMs.value);
    }
    if (updatedAtMs.present) {
      map['updated_at_ms'] = Variable<int>(updatedAtMs.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ActiveSessionCompanion(')
          ..write('singletonId: $singletonId, ')
          ..write('sessionId: $sessionId, ')
          ..write('status: $status, ')
          ..write('configJson: $configJson, ')
          ..write('configVersion: $configVersion, ')
          ..write('phaseOrdinal: $phaseOrdinal, ')
          ..write('deadlineUtcMs: $deadlineUtcMs, ')
          ..write('deadlineMonotonicMs: $deadlineMonotonicMs, ')
          ..write('bootToken: $bootToken, ')
          ..write('pausedRemainingMs: $pausedRemainingMs, ')
          ..write('lastCueSecond: $lastCueSecond, ')
          ..write('revision: $revision, ')
          ..write('startedAtMs: $startedAtMs, ')
          ..write('updatedAtMs: $updatedAtMs')
          ..write(')'))
        .toString();
  }
}

class SessionEffects extends Table
    with TableInfo<SessionEffects, SessionEffectRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  SessionEffects(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _sessionIdMeta = const VerificationMeta(
    'sessionId',
  );
  late final GeneratedColumn<String> sessionId = GeneratedColumn<String>(
    'session_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints:
        'PRIMARY KEY REFERENCES active_session(session_id)ON DELETE RESTRICT',
  );
  static const VerificationMeta _dndRuleIdMeta = const VerificationMeta(
    'dndRuleId',
  );
  late final GeneratedColumn<String> dndRuleId = GeneratedColumn<String>(
    'dnd_rule_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _dndCleanupPendingMeta = const VerificationMeta(
    'dndCleanupPending',
  );
  late final GeneratedColumn<int> dndCleanupPending = GeneratedColumn<int>(
    'dnd_cleanup_pending',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints:
        'NOT NULL DEFAULT 0 CHECK (dnd_cleanup_pending IN (0, 1))',
    defaultValue: const CustomExpression('0'),
  );
  static const VerificationMeta _reminderCleanupPendingMeta =
      const VerificationMeta('reminderCleanupPending');
  late final GeneratedColumn<int> reminderCleanupPending = GeneratedColumn<int>(
    'reminder_cleanup_pending',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints:
        'NOT NULL DEFAULT 0 CHECK (reminder_cleanup_pending IN (0, 1))',
    defaultValue: const CustomExpression('0'),
  );
  static const VerificationMeta _playbackSnapshotJsonMeta =
      const VerificationMeta('playbackSnapshotJson');
  late final GeneratedColumn<String> playbackSnapshotJson =
      GeneratedColumn<String>(
        'playback_snapshot_json',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        $customConstraints: '',
      );
  static const VerificationMeta _updatedAtMsMeta = const VerificationMeta(
    'updatedAtMs',
  );
  late final GeneratedColumn<int> updatedAtMs = GeneratedColumn<int>(
    'updated_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  @override
  List<GeneratedColumn> get $columns => [
    sessionId,
    dndRuleId,
    dndCleanupPending,
    reminderCleanupPending,
    playbackSnapshotJson,
    updatedAtMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'session_effects';
  @override
  VerificationContext validateIntegrity(
    Insertable<SessionEffectRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('session_id')) {
      context.handle(
        _sessionIdMeta,
        sessionId.isAcceptableOrUnknown(data['session_id']!, _sessionIdMeta),
      );
    }
    if (data.containsKey('dnd_rule_id')) {
      context.handle(
        _dndRuleIdMeta,
        dndRuleId.isAcceptableOrUnknown(data['dnd_rule_id']!, _dndRuleIdMeta),
      );
    }
    if (data.containsKey('dnd_cleanup_pending')) {
      context.handle(
        _dndCleanupPendingMeta,
        dndCleanupPending.isAcceptableOrUnknown(
          data['dnd_cleanup_pending']!,
          _dndCleanupPendingMeta,
        ),
      );
    }
    if (data.containsKey('reminder_cleanup_pending')) {
      context.handle(
        _reminderCleanupPendingMeta,
        reminderCleanupPending.isAcceptableOrUnknown(
          data['reminder_cleanup_pending']!,
          _reminderCleanupPendingMeta,
        ),
      );
    }
    if (data.containsKey('playback_snapshot_json')) {
      context.handle(
        _playbackSnapshotJsonMeta,
        playbackSnapshotJson.isAcceptableOrUnknown(
          data['playback_snapshot_json']!,
          _playbackSnapshotJsonMeta,
        ),
      );
    }
    if (data.containsKey('updated_at_ms')) {
      context.handle(
        _updatedAtMsMeta,
        updatedAtMs.isAcceptableOrUnknown(
          data['updated_at_ms']!,
          _updatedAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {sessionId};
  @override
  SessionEffectRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SessionEffectRow(
      sessionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}session_id'],
      ),
      dndRuleId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}dnd_rule_id'],
      ),
      dndCleanupPending: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}dnd_cleanup_pending'],
      )!,
      reminderCleanupPending: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}reminder_cleanup_pending'],
      )!,
      playbackSnapshotJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}playback_snapshot_json'],
      ),
      updatedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at_ms'],
      )!,
    );
  }

  @override
  SessionEffects createAlias(String alias) {
    return SessionEffects(attachedDatabase, alias);
  }

  @override
  bool get dontWriteConstraints => true;
}

class SessionEffectRow extends DataClass
    implements Insertable<SessionEffectRow> {
  final String? sessionId;
  final String? dndRuleId;
  final int dndCleanupPending;
  final int reminderCleanupPending;
  final String? playbackSnapshotJson;
  final int updatedAtMs;
  const SessionEffectRow({
    this.sessionId,
    this.dndRuleId,
    required this.dndCleanupPending,
    required this.reminderCleanupPending,
    this.playbackSnapshotJson,
    required this.updatedAtMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (!nullToAbsent || sessionId != null) {
      map['session_id'] = Variable<String>(sessionId);
    }
    if (!nullToAbsent || dndRuleId != null) {
      map['dnd_rule_id'] = Variable<String>(dndRuleId);
    }
    map['dnd_cleanup_pending'] = Variable<int>(dndCleanupPending);
    map['reminder_cleanup_pending'] = Variable<int>(reminderCleanupPending);
    if (!nullToAbsent || playbackSnapshotJson != null) {
      map['playback_snapshot_json'] = Variable<String>(playbackSnapshotJson);
    }
    map['updated_at_ms'] = Variable<int>(updatedAtMs);
    return map;
  }

  SessionEffectsCompanion toCompanion(bool nullToAbsent) {
    return SessionEffectsCompanion(
      sessionId: sessionId == null && nullToAbsent
          ? const Value.absent()
          : Value(sessionId),
      dndRuleId: dndRuleId == null && nullToAbsent
          ? const Value.absent()
          : Value(dndRuleId),
      dndCleanupPending: Value(dndCleanupPending),
      reminderCleanupPending: Value(reminderCleanupPending),
      playbackSnapshotJson: playbackSnapshotJson == null && nullToAbsent
          ? const Value.absent()
          : Value(playbackSnapshotJson),
      updatedAtMs: Value(updatedAtMs),
    );
  }

  factory SessionEffectRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SessionEffectRow(
      sessionId: serializer.fromJson<String?>(json['session_id']),
      dndRuleId: serializer.fromJson<String?>(json['dnd_rule_id']),
      dndCleanupPending: serializer.fromJson<int>(json['dnd_cleanup_pending']),
      reminderCleanupPending: serializer.fromJson<int>(
        json['reminder_cleanup_pending'],
      ),
      playbackSnapshotJson: serializer.fromJson<String?>(
        json['playback_snapshot_json'],
      ),
      updatedAtMs: serializer.fromJson<int>(json['updated_at_ms']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'session_id': serializer.toJson<String?>(sessionId),
      'dnd_rule_id': serializer.toJson<String?>(dndRuleId),
      'dnd_cleanup_pending': serializer.toJson<int>(dndCleanupPending),
      'reminder_cleanup_pending': serializer.toJson<int>(
        reminderCleanupPending,
      ),
      'playback_snapshot_json': serializer.toJson<String?>(
        playbackSnapshotJson,
      ),
      'updated_at_ms': serializer.toJson<int>(updatedAtMs),
    };
  }

  SessionEffectRow copyWith({
    Value<String?> sessionId = const Value.absent(),
    Value<String?> dndRuleId = const Value.absent(),
    int? dndCleanupPending,
    int? reminderCleanupPending,
    Value<String?> playbackSnapshotJson = const Value.absent(),
    int? updatedAtMs,
  }) => SessionEffectRow(
    sessionId: sessionId.present ? sessionId.value : this.sessionId,
    dndRuleId: dndRuleId.present ? dndRuleId.value : this.dndRuleId,
    dndCleanupPending: dndCleanupPending ?? this.dndCleanupPending,
    reminderCleanupPending:
        reminderCleanupPending ?? this.reminderCleanupPending,
    playbackSnapshotJson: playbackSnapshotJson.present
        ? playbackSnapshotJson.value
        : this.playbackSnapshotJson,
    updatedAtMs: updatedAtMs ?? this.updatedAtMs,
  );
  SessionEffectRow copyWithCompanion(SessionEffectsCompanion data) {
    return SessionEffectRow(
      sessionId: data.sessionId.present ? data.sessionId.value : this.sessionId,
      dndRuleId: data.dndRuleId.present ? data.dndRuleId.value : this.dndRuleId,
      dndCleanupPending: data.dndCleanupPending.present
          ? data.dndCleanupPending.value
          : this.dndCleanupPending,
      reminderCleanupPending: data.reminderCleanupPending.present
          ? data.reminderCleanupPending.value
          : this.reminderCleanupPending,
      playbackSnapshotJson: data.playbackSnapshotJson.present
          ? data.playbackSnapshotJson.value
          : this.playbackSnapshotJson,
      updatedAtMs: data.updatedAtMs.present
          ? data.updatedAtMs.value
          : this.updatedAtMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SessionEffectRow(')
          ..write('sessionId: $sessionId, ')
          ..write('dndRuleId: $dndRuleId, ')
          ..write('dndCleanupPending: $dndCleanupPending, ')
          ..write('reminderCleanupPending: $reminderCleanupPending, ')
          ..write('playbackSnapshotJson: $playbackSnapshotJson, ')
          ..write('updatedAtMs: $updatedAtMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    sessionId,
    dndRuleId,
    dndCleanupPending,
    reminderCleanupPending,
    playbackSnapshotJson,
    updatedAtMs,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SessionEffectRow &&
          other.sessionId == this.sessionId &&
          other.dndRuleId == this.dndRuleId &&
          other.dndCleanupPending == this.dndCleanupPending &&
          other.reminderCleanupPending == this.reminderCleanupPending &&
          other.playbackSnapshotJson == this.playbackSnapshotJson &&
          other.updatedAtMs == this.updatedAtMs);
}

class SessionEffectsCompanion extends UpdateCompanion<SessionEffectRow> {
  final Value<String?> sessionId;
  final Value<String?> dndRuleId;
  final Value<int> dndCleanupPending;
  final Value<int> reminderCleanupPending;
  final Value<String?> playbackSnapshotJson;
  final Value<int> updatedAtMs;
  final Value<int> rowid;
  const SessionEffectsCompanion({
    this.sessionId = const Value.absent(),
    this.dndRuleId = const Value.absent(),
    this.dndCleanupPending = const Value.absent(),
    this.reminderCleanupPending = const Value.absent(),
    this.playbackSnapshotJson = const Value.absent(),
    this.updatedAtMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SessionEffectsCompanion.insert({
    this.sessionId = const Value.absent(),
    this.dndRuleId = const Value.absent(),
    this.dndCleanupPending = const Value.absent(),
    this.reminderCleanupPending = const Value.absent(),
    this.playbackSnapshotJson = const Value.absent(),
    required int updatedAtMs,
    this.rowid = const Value.absent(),
  }) : updatedAtMs = Value(updatedAtMs);
  static Insertable<SessionEffectRow> custom({
    Expression<String>? sessionId,
    Expression<String>? dndRuleId,
    Expression<int>? dndCleanupPending,
    Expression<int>? reminderCleanupPending,
    Expression<String>? playbackSnapshotJson,
    Expression<int>? updatedAtMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (sessionId != null) 'session_id': sessionId,
      if (dndRuleId != null) 'dnd_rule_id': dndRuleId,
      if (dndCleanupPending != null) 'dnd_cleanup_pending': dndCleanupPending,
      if (reminderCleanupPending != null)
        'reminder_cleanup_pending': reminderCleanupPending,
      if (playbackSnapshotJson != null)
        'playback_snapshot_json': playbackSnapshotJson,
      if (updatedAtMs != null) 'updated_at_ms': updatedAtMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SessionEffectsCompanion copyWith({
    Value<String?>? sessionId,
    Value<String?>? dndRuleId,
    Value<int>? dndCleanupPending,
    Value<int>? reminderCleanupPending,
    Value<String?>? playbackSnapshotJson,
    Value<int>? updatedAtMs,
    Value<int>? rowid,
  }) {
    return SessionEffectsCompanion(
      sessionId: sessionId ?? this.sessionId,
      dndRuleId: dndRuleId ?? this.dndRuleId,
      dndCleanupPending: dndCleanupPending ?? this.dndCleanupPending,
      reminderCleanupPending:
          reminderCleanupPending ?? this.reminderCleanupPending,
      playbackSnapshotJson: playbackSnapshotJson ?? this.playbackSnapshotJson,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (sessionId.present) {
      map['session_id'] = Variable<String>(sessionId.value);
    }
    if (dndRuleId.present) {
      map['dnd_rule_id'] = Variable<String>(dndRuleId.value);
    }
    if (dndCleanupPending.present) {
      map['dnd_cleanup_pending'] = Variable<int>(dndCleanupPending.value);
    }
    if (reminderCleanupPending.present) {
      map['reminder_cleanup_pending'] = Variable<int>(
        reminderCleanupPending.value,
      );
    }
    if (playbackSnapshotJson.present) {
      map['playback_snapshot_json'] = Variable<String>(
        playbackSnapshotJson.value,
      );
    }
    if (updatedAtMs.present) {
      map['updated_at_ms'] = Variable<int>(updatedAtMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SessionEffectsCompanion(')
          ..write('sessionId: $sessionId, ')
          ..write('dndRuleId: $dndRuleId, ')
          ..write('dndCleanupPending: $dndCleanupPending, ')
          ..write('reminderCleanupPending: $reminderCleanupPending, ')
          ..write('playbackSnapshotJson: $playbackSnapshotJson, ')
          ..write('updatedAtMs: $updatedAtMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final Tracks tracks = Tracks(this);
  late final Index tracksTitleIdx = Index(
    'tracks_title_idx',
    'CREATE INDEX tracks_title_idx ON tracks (title COLLATE NOCASE, id)',
  );
  late final Index tracksAvailabilityIdx = Index(
    'tracks_availability_idx',
    'CREATE INDEX tracks_availability_idx ON tracks (availability)',
  );
  late final Playlists playlists = Playlists(this);
  late final PlaylistTracks playlistTracks = PlaylistTracks(this);
  late final Index playlistTracksTrackIdx = Index(
    'playlist_tracks_track_idx',
    'CREATE INDEX playlist_tracks_track_idx ON playlist_tracks (track_id)',
  );
  late final Settings settings = Settings(this);
  late final ActiveSession activeSession = ActiveSession(this);
  late final SessionEffects sessionEffects = SessionEffects(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    tracks,
    tracksTitleIdx,
    tracksAvailabilityIdx,
    playlists,
    playlistTracks,
    playlistTracksTrackIdx,
    settings,
    activeSession,
    sessionEffects,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'playlists',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('playlist_tracks', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'playlists',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('settings', kind: UpdateKind.update)],
    ),
  ]);
}

typedef $TracksCreateCompanionBuilder = TracksCompanion Function({
  required String id,
  required String sourceKind,
  required String sourceKey,
  required String locator,
  required String title,
  Value<String?> artist,
  Value<String?> album,
  Value<int?> durationMs,
  Value<String?> mimeType,
  Value<int?> sizeBytes,
  Value<int?> modifiedAtMs,
  Value<String> availability,
  required int lastSeenAtMs,
  Value<int> rowid,
});
typedef $TracksUpdateCompanionBuilder = TracksCompanion Function({
  Value<String> id,
  Value<String> sourceKind,
  Value<String> sourceKey,
  Value<String> locator,
  Value<String> title,
  Value<String?> artist,
  Value<String?> album,
  Value<int?> durationMs,
  Value<String?> mimeType,
  Value<int?> sizeBytes,
  Value<int?> modifiedAtMs,
  Value<String> availability,
  Value<int> lastSeenAtMs,
  Value<int> rowid,
});

final class $TracksReferences
    extends BaseReferences<_$AppDatabase, Tracks, TrackRow> {
  $TracksReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<PlaylistTracks, List<PlaylistTrackRow>>
  _playlistTracksRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.playlistTracks,
    aliasName: 'tracks__id__playlist_tracks__track_id',
  );

  $PlaylistTracksProcessedTableManager get playlistTracksRefs {
    final manager = $PlaylistTracksTableManager(
      $_db,
      $_db.playlistTracks,
    ).filter((f) => f.trackId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_playlistTracksRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $TracksFilterComposer extends Composer<_$AppDatabase, Tracks> {
  $TracksFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceKind => $composableBuilder(
    column: $table.sourceKind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceKey => $composableBuilder(
    column: $table.sourceKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get locator => $composableBuilder(
    column: $table.locator,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get artist => $composableBuilder(
    column: $table.artist,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get album => $composableBuilder(
    column: $table.album,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mimeType => $composableBuilder(
    column: $table.mimeType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sizeBytes => $composableBuilder(
    column: $table.sizeBytes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get modifiedAtMs => $composableBuilder(
    column: $table.modifiedAtMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get availability => $composableBuilder(
    column: $table.availability,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastSeenAtMs => $composableBuilder(
    column: $table.lastSeenAtMs,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> playlistTracksRefs(
    Expression<bool> Function($PlaylistTracksFilterComposer f) f,
  ) {
    final $PlaylistTracksFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.playlistTracks,
      getReferencedColumn: (t) => t.trackId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $PlaylistTracksFilterComposer(
            $db: $db,
            $table: $db.playlistTracks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $TracksOrderingComposer extends Composer<_$AppDatabase, Tracks> {
  $TracksOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceKind => $composableBuilder(
    column: $table.sourceKind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceKey => $composableBuilder(
    column: $table.sourceKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get locator => $composableBuilder(
    column: $table.locator,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get artist => $composableBuilder(
    column: $table.artist,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get album => $composableBuilder(
    column: $table.album,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mimeType => $composableBuilder(
    column: $table.mimeType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sizeBytes => $composableBuilder(
    column: $table.sizeBytes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get modifiedAtMs => $composableBuilder(
    column: $table.modifiedAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get availability => $composableBuilder(
    column: $table.availability,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastSeenAtMs => $composableBuilder(
    column: $table.lastSeenAtMs,
    builder: (column) => ColumnOrderings(column),
  );
}

class $TracksAnnotationComposer extends Composer<_$AppDatabase, Tracks> {
  $TracksAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get sourceKind => $composableBuilder(
    column: $table.sourceKind,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sourceKey =>
      $composableBuilder(column: $table.sourceKey, builder: (column) => column);

  GeneratedColumn<String> get locator =>
      $composableBuilder(column: $table.locator, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get artist =>
      $composableBuilder(column: $table.artist, builder: (column) => column);

  GeneratedColumn<String> get album =>
      $composableBuilder(column: $table.album, builder: (column) => column);

  GeneratedColumn<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => column,
  );

  GeneratedColumn<String> get mimeType =>
      $composableBuilder(column: $table.mimeType, builder: (column) => column);

  GeneratedColumn<int> get sizeBytes =>
      $composableBuilder(column: $table.sizeBytes, builder: (column) => column);

  GeneratedColumn<int> get modifiedAtMs => $composableBuilder(
    column: $table.modifiedAtMs,
    builder: (column) => column,
  );

  GeneratedColumn<String> get availability => $composableBuilder(
    column: $table.availability,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastSeenAtMs => $composableBuilder(
    column: $table.lastSeenAtMs,
    builder: (column) => column,
  );

  Expression<T> playlistTracksRefs<T extends Object>(
    Expression<T> Function($PlaylistTracksAnnotationComposer a) f,
  ) {
    final $PlaylistTracksAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.playlistTracks,
      getReferencedColumn: (t) => t.trackId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $PlaylistTracksAnnotationComposer(
            $db: $db,
            $table: $db.playlistTracks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $TracksTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          Tracks,
          TrackRow,
          $TracksFilterComposer,
          $TracksOrderingComposer,
          $TracksAnnotationComposer,
          $TracksCreateCompanionBuilder,
          $TracksUpdateCompanionBuilder,
          (TrackRow, $TracksReferences),
          TrackRow,
          PrefetchHooks Function({bool playlistTracksRefs})
        > {
  $TracksTableManager(_$AppDatabase db, Tracks table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $TracksFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $TracksOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $TracksAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> sourceKind = const Value.absent(),
                Value<String> sourceKey = const Value.absent(),
                Value<String> locator = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String?> artist = const Value.absent(),
                Value<String?> album = const Value.absent(),
                Value<int?> durationMs = const Value.absent(),
                Value<String?> mimeType = const Value.absent(),
                Value<int?> sizeBytes = const Value.absent(),
                Value<int?> modifiedAtMs = const Value.absent(),
                Value<String> availability = const Value.absent(),
                Value<int> lastSeenAtMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TracksCompanion(
                id: id,
                sourceKind: sourceKind,
                sourceKey: sourceKey,
                locator: locator,
                title: title,
                artist: artist,
                album: album,
                durationMs: durationMs,
                mimeType: mimeType,
                sizeBytes: sizeBytes,
                modifiedAtMs: modifiedAtMs,
                availability: availability,
                lastSeenAtMs: lastSeenAtMs,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String sourceKind,
                required String sourceKey,
                required String locator,
                required String title,
                Value<String?> artist = const Value.absent(),
                Value<String?> album = const Value.absent(),
                Value<int?> durationMs = const Value.absent(),
                Value<String?> mimeType = const Value.absent(),
                Value<int?> sizeBytes = const Value.absent(),
                Value<int?> modifiedAtMs = const Value.absent(),
                Value<String> availability = const Value.absent(),
                required int lastSeenAtMs,
                Value<int> rowid = const Value.absent(),
              }) => TracksCompanion.insert(
                id: id,
                sourceKind: sourceKind,
                sourceKey: sourceKey,
                locator: locator,
                title: title,
                artist: artist,
                album: album,
                durationMs: durationMs,
                mimeType: mimeType,
                sizeBytes: sizeBytes,
                modifiedAtMs: modifiedAtMs,
                availability: availability,
                lastSeenAtMs: lastSeenAtMs,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<Tracks, TrackRow>(table),
                  $TracksReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({playlistTracksRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (playlistTracksRefs) db.playlistTracks,
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (playlistTracksRefs)
                    await $_getPrefetchedDataByColumns<
                      TrackRow,
                      Tracks,
                      PlaylistTrackRow,
                      PlaylistTracks
                    >(
                      currentTable: table,
                      referencedTable: $TracksReferences
                          ._playlistTracksRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $TracksReferences(db, table, p0).playlistTracksRefs,
                      currentColumn: 'id',
                      referencedColumn: 'track_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $TracksProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      Tracks,
      TrackRow,
      $TracksFilterComposer,
      $TracksOrderingComposer,
      $TracksAnnotationComposer,
      $TracksCreateCompanionBuilder,
      $TracksUpdateCompanionBuilder,
      (TrackRow, $TracksReferences),
      TrackRow,
      PrefetchHooks Function({bool playlistTracksRefs})
    >;
typedef $PlaylistsCreateCompanionBuilder = PlaylistsCompanion Function({
  required String id,
  required String name,
  required String nameKey,
  required int createdAtMs,
  required int updatedAtMs,
  Value<int> rowid,
});
typedef $PlaylistsUpdateCompanionBuilder = PlaylistsCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<String> nameKey,
  Value<int> createdAtMs,
  Value<int> updatedAtMs,
  Value<int> rowid,
});

final class $PlaylistsReferences
    extends BaseReferences<_$AppDatabase, Playlists, PlaylistRow> {
  $PlaylistsReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<PlaylistTracks, List<PlaylistTrackRow>>
  _playlistTracksRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.playlistTracks,
    aliasName: 'playlists__id__playlist_tracks__playlist_id',
  );

  $PlaylistTracksProcessedTableManager get playlistTracksRefs {
    final manager = $PlaylistTracksTableManager(
      $_db,
      $_db.playlistTracks,
    ).filter((f) => f.playlistId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_playlistTracksRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<Settings, List<SettingsRow>> _settingsRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.settings,
    aliasName: 'playlists__id__settings__focus_playlist_id',
  );

  $SettingsProcessedTableManager get settingsRefs {
    final manager = $SettingsTableManager($_db, $_db.settings).filter(
      (f) => f.focusPlaylistId.id.sqlEquals($_itemColumn<String>('id')!),
    );

    final cache = $_typedResult.readTableOrNull(_settingsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $PlaylistsFilterComposer extends Composer<_$AppDatabase, Playlists> {
  $PlaylistsFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get nameKey => $composableBuilder(
    column: $table.nameKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> playlistTracksRefs(
    Expression<bool> Function($PlaylistTracksFilterComposer f) f,
  ) {
    final $PlaylistTracksFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.playlistTracks,
      getReferencedColumn: (t) => t.playlistId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $PlaylistTracksFilterComposer(
            $db: $db,
            $table: $db.playlistTracks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> settingsRefs(
    Expression<bool> Function($SettingsFilterComposer f) f,
  ) {
    final $SettingsFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.settings,
      getReferencedColumn: (t) => t.focusPlaylistId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $SettingsFilterComposer(
            $db: $db,
            $table: $db.settings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $PlaylistsOrderingComposer extends Composer<_$AppDatabase, Playlists> {
  $PlaylistsOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get nameKey => $composableBuilder(
    column: $table.nameKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => ColumnOrderings(column),
  );
}

class $PlaylistsAnnotationComposer extends Composer<_$AppDatabase, Playlists> {
  $PlaylistsAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get nameKey =>
      $composableBuilder(column: $table.nameKey, builder: (column) => column);

  GeneratedColumn<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => column,
  );

  Expression<T> playlistTracksRefs<T extends Object>(
    Expression<T> Function($PlaylistTracksAnnotationComposer a) f,
  ) {
    final $PlaylistTracksAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.playlistTracks,
      getReferencedColumn: (t) => t.playlistId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $PlaylistTracksAnnotationComposer(
            $db: $db,
            $table: $db.playlistTracks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> settingsRefs<T extends Object>(
    Expression<T> Function($SettingsAnnotationComposer a) f,
  ) {
    final $SettingsAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.settings,
      getReferencedColumn: (t) => t.focusPlaylistId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $SettingsAnnotationComposer(
            $db: $db,
            $table: $db.settings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $PlaylistsTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          Playlists,
          PlaylistRow,
          $PlaylistsFilterComposer,
          $PlaylistsOrderingComposer,
          $PlaylistsAnnotationComposer,
          $PlaylistsCreateCompanionBuilder,
          $PlaylistsUpdateCompanionBuilder,
          (PlaylistRow, $PlaylistsReferences),
          PlaylistRow,
          PrefetchHooks Function({bool playlistTracksRefs, bool settingsRefs})
        > {
  $PlaylistsTableManager(_$AppDatabase db, Playlists table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $PlaylistsFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $PlaylistsOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $PlaylistsAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> nameKey = const Value.absent(),
                Value<int> createdAtMs = const Value.absent(),
                Value<int> updatedAtMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PlaylistsCompanion(
                id: id,
                name: name,
                nameKey: nameKey,
                createdAtMs: createdAtMs,
                updatedAtMs: updatedAtMs,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                required String nameKey,
                required int createdAtMs,
                required int updatedAtMs,
                Value<int> rowid = const Value.absent(),
              }) => PlaylistsCompanion.insert(
                id: id,
                name: name,
                nameKey: nameKey,
                createdAtMs: createdAtMs,
                updatedAtMs: updatedAtMs,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<Playlists, PlaylistRow>(table),
                  $PlaylistsReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({playlistTracksRefs = false, settingsRefs = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (playlistTracksRefs) db.playlistTracks,
                    if (settingsRefs) db.settings,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (playlistTracksRefs)
                        await $_getPrefetchedDataByColumns<
                          PlaylistRow,
                          Playlists,
                          PlaylistTrackRow,
                          PlaylistTracks
                        >(
                          currentTable: table,
                          referencedTable: $PlaylistsReferences
                              ._playlistTracksRefsTable(db),
                          managerFromTypedResult: (p0) => $PlaylistsReferences(
                            db,
                            table,
                            p0,
                          ).playlistTracksRefs,
                          currentColumn: 'id',
                          referencedColumn: 'playlist_id',
                          typedResults: items,
                        ),
                      if (settingsRefs)
                        await $_getPrefetchedDataByColumns<
                          PlaylistRow,
                          Playlists,
                          SettingsRow,
                          Settings
                        >(
                          currentTable: table,
                          referencedTable: $PlaylistsReferences
                              ._settingsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $PlaylistsReferences(db, table, p0).settingsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'focus_playlist_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $PlaylistsProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      Playlists,
      PlaylistRow,
      $PlaylistsFilterComposer,
      $PlaylistsOrderingComposer,
      $PlaylistsAnnotationComposer,
      $PlaylistsCreateCompanionBuilder,
      $PlaylistsUpdateCompanionBuilder,
      (PlaylistRow, $PlaylistsReferences),
      PlaylistRow,
      PrefetchHooks Function({bool playlistTracksRefs, bool settingsRefs})
    >;
typedef $PlaylistTracksCreateCompanionBuilder =
    PlaylistTracksCompanion Function({
      required String playlistId,
      required String trackId,
      required int position,
      required int addedAtMs,
      Value<int> rowid,
    });
typedef $PlaylistTracksUpdateCompanionBuilder =
    PlaylistTracksCompanion Function({
      Value<String> playlistId,
      Value<String> trackId,
      Value<int> position,
      Value<int> addedAtMs,
      Value<int> rowid,
    });

final class $PlaylistTracksReferences
    extends BaseReferences<_$AppDatabase, PlaylistTracks, PlaylistTrackRow> {
  $PlaylistTracksReferences(super.$_db, super.$_table, super.$_typedResult);

  static Playlists _playlistIdTable(_$AppDatabase db) =>
      db.playlists.createAlias('playlist_tracks__playlist_id__playlists__id');

  $PlaylistsProcessedTableManager get playlistId {
    final $_column = $_itemColumn<String>('playlist_id')!;

    final manager = $PlaylistsTableManager(
      $_db,
      $_db.playlists,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_playlistIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static Tracks _trackIdTable(_$AppDatabase db) =>
      db.tracks.createAlias('playlist_tracks__track_id__tracks__id');

  $TracksProcessedTableManager get trackId {
    final $_column = $_itemColumn<String>('track_id')!;

    final manager = $TracksTableManager(
      $_db,
      $_db.tracks,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_trackIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $PlaylistTracksFilterComposer
    extends Composer<_$AppDatabase, PlaylistTracks> {
  $PlaylistTracksFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get addedAtMs => $composableBuilder(
    column: $table.addedAtMs,
    builder: (column) => ColumnFilters(column),
  );

  $PlaylistsFilterComposer get playlistId {
    final $PlaylistsFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.playlistId,
      referencedTable: $db.playlists,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $PlaylistsFilterComposer(
            $db: $db,
            $table: $db.playlists,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $TracksFilterComposer get trackId {
    final $TracksFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.trackId,
      referencedTable: $db.tracks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TracksFilterComposer(
            $db: $db,
            $table: $db.tracks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $PlaylistTracksOrderingComposer
    extends Composer<_$AppDatabase, PlaylistTracks> {
  $PlaylistTracksOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get addedAtMs => $composableBuilder(
    column: $table.addedAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  $PlaylistsOrderingComposer get playlistId {
    final $PlaylistsOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.playlistId,
      referencedTable: $db.playlists,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $PlaylistsOrderingComposer(
            $db: $db,
            $table: $db.playlists,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $TracksOrderingComposer get trackId {
    final $TracksOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.trackId,
      referencedTable: $db.tracks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TracksOrderingComposer(
            $db: $db,
            $table: $db.tracks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $PlaylistTracksAnnotationComposer
    extends Composer<_$AppDatabase, PlaylistTracks> {
  $PlaylistTracksAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get position =>
      $composableBuilder(column: $table.position, builder: (column) => column);

  GeneratedColumn<int> get addedAtMs =>
      $composableBuilder(column: $table.addedAtMs, builder: (column) => column);

  $PlaylistsAnnotationComposer get playlistId {
    final $PlaylistsAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.playlistId,
      referencedTable: $db.playlists,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $PlaylistsAnnotationComposer(
            $db: $db,
            $table: $db.playlists,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $TracksAnnotationComposer get trackId {
    final $TracksAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.trackId,
      referencedTable: $db.tracks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TracksAnnotationComposer(
            $db: $db,
            $table: $db.tracks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $PlaylistTracksTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          PlaylistTracks,
          PlaylistTrackRow,
          $PlaylistTracksFilterComposer,
          $PlaylistTracksOrderingComposer,
          $PlaylistTracksAnnotationComposer,
          $PlaylistTracksCreateCompanionBuilder,
          $PlaylistTracksUpdateCompanionBuilder,
          (PlaylistTrackRow, $PlaylistTracksReferences),
          PlaylistTrackRow,
          PrefetchHooks Function({bool playlistId, bool trackId})
        > {
  $PlaylistTracksTableManager(_$AppDatabase db, PlaylistTracks table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $PlaylistTracksFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $PlaylistTracksOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $PlaylistTracksAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> playlistId = const Value.absent(),
                Value<String> trackId = const Value.absent(),
                Value<int> position = const Value.absent(),
                Value<int> addedAtMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PlaylistTracksCompanion(
                playlistId: playlistId,
                trackId: trackId,
                position: position,
                addedAtMs: addedAtMs,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String playlistId,
                required String trackId,
                required int position,
                required int addedAtMs,
                Value<int> rowid = const Value.absent(),
              }) => PlaylistTracksCompanion.insert(
                playlistId: playlistId,
                trackId: trackId,
                position: position,
                addedAtMs: addedAtMs,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<PlaylistTracks, PlaylistTrackRow>(table),
                  $PlaylistTracksReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({playlistId = false, trackId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (playlistId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.playlistId,
                        referencedTable: $PlaylistTracksReferences
                            ._playlistIdTable(db),
                        referencedColumn: $PlaylistTracksReferences
                            ._playlistIdTable(db)
                            .id,
                      ) as T;
                    }
                    if (trackId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.trackId,
                        referencedTable: $PlaylistTracksReferences
                            ._trackIdTable(db),
                        referencedColumn: $PlaylistTracksReferences
                            ._trackIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $PlaylistTracksProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      PlaylistTracks,
      PlaylistTrackRow,
      $PlaylistTracksFilterComposer,
      $PlaylistTracksOrderingComposer,
      $PlaylistTracksAnnotationComposer,
      $PlaylistTracksCreateCompanionBuilder,
      $PlaylistTracksUpdateCompanionBuilder,
      (PlaylistTrackRow, $PlaylistTracksReferences),
      PlaylistTrackRow,
      PrefetchHooks Function({bool playlistId, bool trackId})
    >;
typedef $SettingsCreateCompanionBuilder = SettingsCompanion Function({
  Value<int> id,
  Value<String> themeId,
  Value<String> presetId,
  Value<int> focusSeconds,
  Value<int> breakSeconds,
  Value<int> cycles,
  Value<String?> focusPlaylistId,
  Value<double> musicGain,
  Value<double> cueGain,
  Value<int> cueEnabled,
  Value<int> hapticEnabled,
  Value<int> dndEnabled,
  Value<int> keepAwake,
  Value<int> focusShuffle,
});
typedef $SettingsUpdateCompanionBuilder = SettingsCompanion Function({
  Value<int> id,
  Value<String> themeId,
  Value<String> presetId,
  Value<int> focusSeconds,
  Value<int> breakSeconds,
  Value<int> cycles,
  Value<String?> focusPlaylistId,
  Value<double> musicGain,
  Value<double> cueGain,
  Value<int> cueEnabled,
  Value<int> hapticEnabled,
  Value<int> dndEnabled,
  Value<int> keepAwake,
  Value<int> focusShuffle,
});

final class $SettingsReferences
    extends BaseReferences<_$AppDatabase, Settings, SettingsRow> {
  $SettingsReferences(super.$_db, super.$_table, super.$_typedResult);

  static Playlists _focusPlaylistIdTable(_$AppDatabase db) =>
      db.playlists.createAlias('settings__focus_playlist_id__playlists__id');

  $PlaylistsProcessedTableManager? get focusPlaylistId {
    final $_column = $_itemColumn<String>('focus_playlist_id');
    if ($_column == null) return null;
    final manager = $PlaylistsTableManager(
      $_db,
      $_db.playlists,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_focusPlaylistIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $SettingsFilterComposer extends Composer<_$AppDatabase, Settings> {
  $SettingsFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get themeId => $composableBuilder(
    column: $table.themeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get presetId => $composableBuilder(
    column: $table.presetId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get focusSeconds => $composableBuilder(
    column: $table.focusSeconds,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get breakSeconds => $composableBuilder(
    column: $table.breakSeconds,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get cycles => $composableBuilder(
    column: $table.cycles,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get musicGain => $composableBuilder(
    column: $table.musicGain,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get cueGain => $composableBuilder(
    column: $table.cueGain,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get cueEnabled => $composableBuilder(
    column: $table.cueEnabled,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get hapticEnabled => $composableBuilder(
    column: $table.hapticEnabled,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get dndEnabled => $composableBuilder(
    column: $table.dndEnabled,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get keepAwake => $composableBuilder(
    column: $table.keepAwake,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get focusShuffle => $composableBuilder(
    column: $table.focusShuffle,
    builder: (column) => ColumnFilters(column),
  );

  $PlaylistsFilterComposer get focusPlaylistId {
    final $PlaylistsFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.focusPlaylistId,
      referencedTable: $db.playlists,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $PlaylistsFilterComposer(
            $db: $db,
            $table: $db.playlists,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $SettingsOrderingComposer extends Composer<_$AppDatabase, Settings> {
  $SettingsOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get themeId => $composableBuilder(
    column: $table.themeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get presetId => $composableBuilder(
    column: $table.presetId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get focusSeconds => $composableBuilder(
    column: $table.focusSeconds,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get breakSeconds => $composableBuilder(
    column: $table.breakSeconds,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get cycles => $composableBuilder(
    column: $table.cycles,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get musicGain => $composableBuilder(
    column: $table.musicGain,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get cueGain => $composableBuilder(
    column: $table.cueGain,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get cueEnabled => $composableBuilder(
    column: $table.cueEnabled,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get hapticEnabled => $composableBuilder(
    column: $table.hapticEnabled,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get dndEnabled => $composableBuilder(
    column: $table.dndEnabled,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get keepAwake => $composableBuilder(
    column: $table.keepAwake,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get focusShuffle => $composableBuilder(
    column: $table.focusShuffle,
    builder: (column) => ColumnOrderings(column),
  );

  $PlaylistsOrderingComposer get focusPlaylistId {
    final $PlaylistsOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.focusPlaylistId,
      referencedTable: $db.playlists,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $PlaylistsOrderingComposer(
            $db: $db,
            $table: $db.playlists,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $SettingsAnnotationComposer extends Composer<_$AppDatabase, Settings> {
  $SettingsAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get themeId =>
      $composableBuilder(column: $table.themeId, builder: (column) => column);

  GeneratedColumn<String> get presetId =>
      $composableBuilder(column: $table.presetId, builder: (column) => column);

  GeneratedColumn<int> get focusSeconds => $composableBuilder(
    column: $table.focusSeconds,
    builder: (column) => column,
  );

  GeneratedColumn<int> get breakSeconds => $composableBuilder(
    column: $table.breakSeconds,
    builder: (column) => column,
  );

  GeneratedColumn<int> get cycles =>
      $composableBuilder(column: $table.cycles, builder: (column) => column);

  GeneratedColumn<double> get musicGain =>
      $composableBuilder(column: $table.musicGain, builder: (column) => column);

  GeneratedColumn<double> get cueGain =>
      $composableBuilder(column: $table.cueGain, builder: (column) => column);

  GeneratedColumn<int> get cueEnabled => $composableBuilder(
    column: $table.cueEnabled,
    builder: (column) => column,
  );

  GeneratedColumn<int> get hapticEnabled => $composableBuilder(
    column: $table.hapticEnabled,
    builder: (column) => column,
  );

  GeneratedColumn<int> get dndEnabled => $composableBuilder(
    column: $table.dndEnabled,
    builder: (column) => column,
  );

  GeneratedColumn<int> get keepAwake =>
      $composableBuilder(column: $table.keepAwake, builder: (column) => column);

  GeneratedColumn<int> get focusShuffle => $composableBuilder(
    column: $table.focusShuffle,
    builder: (column) => column,
  );

  $PlaylistsAnnotationComposer get focusPlaylistId {
    final $PlaylistsAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.focusPlaylistId,
      referencedTable: $db.playlists,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $PlaylistsAnnotationComposer(
            $db: $db,
            $table: $db.playlists,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $SettingsTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          Settings,
          SettingsRow,
          $SettingsFilterComposer,
          $SettingsOrderingComposer,
          $SettingsAnnotationComposer,
          $SettingsCreateCompanionBuilder,
          $SettingsUpdateCompanionBuilder,
          (SettingsRow, $SettingsReferences),
          SettingsRow,
          PrefetchHooks Function({bool focusPlaylistId})
        > {
  $SettingsTableManager(_$AppDatabase db, Settings table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $SettingsFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $SettingsOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $SettingsAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> themeId = const Value.absent(),
                Value<String> presetId = const Value.absent(),
                Value<int> focusSeconds = const Value.absent(),
                Value<int> breakSeconds = const Value.absent(),
                Value<int> cycles = const Value.absent(),
                Value<String?> focusPlaylistId = const Value.absent(),
                Value<double> musicGain = const Value.absent(),
                Value<double> cueGain = const Value.absent(),
                Value<int> cueEnabled = const Value.absent(),
                Value<int> hapticEnabled = const Value.absent(),
                Value<int> dndEnabled = const Value.absent(),
                Value<int> keepAwake = const Value.absent(),
                Value<int> focusShuffle = const Value.absent(),
              }) => SettingsCompanion(
                id: id,
                themeId: themeId,
                presetId: presetId,
                focusSeconds: focusSeconds,
                breakSeconds: breakSeconds,
                cycles: cycles,
                focusPlaylistId: focusPlaylistId,
                musicGain: musicGain,
                cueGain: cueGain,
                cueEnabled: cueEnabled,
                hapticEnabled: hapticEnabled,
                dndEnabled: dndEnabled,
                keepAwake: keepAwake,
                focusShuffle: focusShuffle,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> themeId = const Value.absent(),
                Value<String> presetId = const Value.absent(),
                Value<int> focusSeconds = const Value.absent(),
                Value<int> breakSeconds = const Value.absent(),
                Value<int> cycles = const Value.absent(),
                Value<String?> focusPlaylistId = const Value.absent(),
                Value<double> musicGain = const Value.absent(),
                Value<double> cueGain = const Value.absent(),
                Value<int> cueEnabled = const Value.absent(),
                Value<int> hapticEnabled = const Value.absent(),
                Value<int> dndEnabled = const Value.absent(),
                Value<int> keepAwake = const Value.absent(),
                Value<int> focusShuffle = const Value.absent(),
              }) => SettingsCompanion.insert(
                id: id,
                themeId: themeId,
                presetId: presetId,
                focusSeconds: focusSeconds,
                breakSeconds: breakSeconds,
                cycles: cycles,
                focusPlaylistId: focusPlaylistId,
                musicGain: musicGain,
                cueGain: cueGain,
                cueEnabled: cueEnabled,
                hapticEnabled: hapticEnabled,
                dndEnabled: dndEnabled,
                keepAwake: keepAwake,
                focusShuffle: focusShuffle,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<Settings, SettingsRow>(table),
                  $SettingsReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({focusPlaylistId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (focusPlaylistId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.focusPlaylistId,
                        referencedTable: $SettingsReferences
                            ._focusPlaylistIdTable(db),
                        referencedColumn: $SettingsReferences
                            ._focusPlaylistIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $SettingsProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      Settings,
      SettingsRow,
      $SettingsFilterComposer,
      $SettingsOrderingComposer,
      $SettingsAnnotationComposer,
      $SettingsCreateCompanionBuilder,
      $SettingsUpdateCompanionBuilder,
      (SettingsRow, $SettingsReferences),
      SettingsRow,
      PrefetchHooks Function({bool focusPlaylistId})
    >;
typedef $ActiveSessionCreateCompanionBuilder = ActiveSessionCompanion Function({
  Value<int> singletonId,
  required String sessionId,
  required String status,
  required String configJson,
  Value<int> configVersion,
  required int phaseOrdinal,
  Value<int?> deadlineUtcMs,
  Value<int?> deadlineMonotonicMs,
  Value<String?> bootToken,
  Value<int?> pausedRemainingMs,
  Value<int?> lastCueSecond,
  required int revision,
  required int startedAtMs,
  required int updatedAtMs,
});
typedef $ActiveSessionUpdateCompanionBuilder = ActiveSessionCompanion Function({
  Value<int> singletonId,
  Value<String> sessionId,
  Value<String> status,
  Value<String> configJson,
  Value<int> configVersion,
  Value<int> phaseOrdinal,
  Value<int?> deadlineUtcMs,
  Value<int?> deadlineMonotonicMs,
  Value<String?> bootToken,
  Value<int?> pausedRemainingMs,
  Value<int?> lastCueSecond,
  Value<int> revision,
  Value<int> startedAtMs,
  Value<int> updatedAtMs,
});

final class $ActiveSessionReferences
    extends BaseReferences<_$AppDatabase, ActiveSession, ActiveSessionRow> {
  $ActiveSessionReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<SessionEffects, List<SessionEffectRow>>
  _sessionEffectsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.sessionEffects,
    aliasName: 'active_session__session_id__session_effects__session_id',
  );

  $SessionEffectsProcessedTableManager get sessionEffectsRefs {
    final manager = $SessionEffectsTableManager($_db, $_db.sessionEffects)
        .filter(
          (f) => f.sessionId.sessionId.sqlEquals(
            $_itemColumn<String>('session_id')!,
          ),
        );

    final cache = $_typedResult.readTableOrNull(_sessionEffectsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $ActiveSessionFilterComposer
    extends Composer<_$AppDatabase, ActiveSession> {
  $ActiveSessionFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get singletonId => $composableBuilder(
    column: $table.singletonId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sessionId => $composableBuilder(
    column: $table.sessionId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get configJson => $composableBuilder(
    column: $table.configJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get configVersion => $composableBuilder(
    column: $table.configVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get phaseOrdinal => $composableBuilder(
    column: $table.phaseOrdinal,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deadlineUtcMs => $composableBuilder(
    column: $table.deadlineUtcMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deadlineMonotonicMs => $composableBuilder(
    column: $table.deadlineMonotonicMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bootToken => $composableBuilder(
    column: $table.bootToken,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get pausedRemainingMs => $composableBuilder(
    column: $table.pausedRemainingMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastCueSecond => $composableBuilder(
    column: $table.lastCueSecond,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get startedAtMs => $composableBuilder(
    column: $table.startedAtMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> sessionEffectsRefs(
    Expression<bool> Function($SessionEffectsFilterComposer f) f,
  ) {
    final $SessionEffectsFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.sessionId,
      referencedTable: $db.sessionEffects,
      getReferencedColumn: (t) => t.sessionId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $SessionEffectsFilterComposer(
            $db: $db,
            $table: $db.sessionEffects,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $ActiveSessionOrderingComposer
    extends Composer<_$AppDatabase, ActiveSession> {
  $ActiveSessionOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get singletonId => $composableBuilder(
    column: $table.singletonId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sessionId => $composableBuilder(
    column: $table.sessionId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get configJson => $composableBuilder(
    column: $table.configJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get configVersion => $composableBuilder(
    column: $table.configVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get phaseOrdinal => $composableBuilder(
    column: $table.phaseOrdinal,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deadlineUtcMs => $composableBuilder(
    column: $table.deadlineUtcMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deadlineMonotonicMs => $composableBuilder(
    column: $table.deadlineMonotonicMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bootToken => $composableBuilder(
    column: $table.bootToken,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get pausedRemainingMs => $composableBuilder(
    column: $table.pausedRemainingMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastCueSecond => $composableBuilder(
    column: $table.lastCueSecond,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get startedAtMs => $composableBuilder(
    column: $table.startedAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => ColumnOrderings(column),
  );
}

class $ActiveSessionAnnotationComposer
    extends Composer<_$AppDatabase, ActiveSession> {
  $ActiveSessionAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get singletonId => $composableBuilder(
    column: $table.singletonId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sessionId =>
      $composableBuilder(column: $table.sessionId, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get configJson => $composableBuilder(
    column: $table.configJson,
    builder: (column) => column,
  );

  GeneratedColumn<int> get configVersion => $composableBuilder(
    column: $table.configVersion,
    builder: (column) => column,
  );

  GeneratedColumn<int> get phaseOrdinal => $composableBuilder(
    column: $table.phaseOrdinal,
    builder: (column) => column,
  );

  GeneratedColumn<int> get deadlineUtcMs => $composableBuilder(
    column: $table.deadlineUtcMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get deadlineMonotonicMs => $composableBuilder(
    column: $table.deadlineMonotonicMs,
    builder: (column) => column,
  );

  GeneratedColumn<String> get bootToken =>
      $composableBuilder(column: $table.bootToken, builder: (column) => column);

  GeneratedColumn<int> get pausedRemainingMs => $composableBuilder(
    column: $table.pausedRemainingMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastCueSecond => $composableBuilder(
    column: $table.lastCueSecond,
    builder: (column) => column,
  );

  GeneratedColumn<int> get revision =>
      $composableBuilder(column: $table.revision, builder: (column) => column);

  GeneratedColumn<int> get startedAtMs => $composableBuilder(
    column: $table.startedAtMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => column,
  );

  Expression<T> sessionEffectsRefs<T extends Object>(
    Expression<T> Function($SessionEffectsAnnotationComposer a) f,
  ) {
    final $SessionEffectsAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.sessionId,
      referencedTable: $db.sessionEffects,
      getReferencedColumn: (t) => t.sessionId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $SessionEffectsAnnotationComposer(
            $db: $db,
            $table: $db.sessionEffects,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $ActiveSessionTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          ActiveSession,
          ActiveSessionRow,
          $ActiveSessionFilterComposer,
          $ActiveSessionOrderingComposer,
          $ActiveSessionAnnotationComposer,
          $ActiveSessionCreateCompanionBuilder,
          $ActiveSessionUpdateCompanionBuilder,
          (ActiveSessionRow, $ActiveSessionReferences),
          ActiveSessionRow,
          PrefetchHooks Function({bool sessionEffectsRefs})
        > {
  $ActiveSessionTableManager(_$AppDatabase db, ActiveSession table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $ActiveSessionFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $ActiveSessionOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $ActiveSessionAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> singletonId = const Value.absent(),
                Value<String> sessionId = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String> configJson = const Value.absent(),
                Value<int> configVersion = const Value.absent(),
                Value<int> phaseOrdinal = const Value.absent(),
                Value<int?> deadlineUtcMs = const Value.absent(),
                Value<int?> deadlineMonotonicMs = const Value.absent(),
                Value<String?> bootToken = const Value.absent(),
                Value<int?> pausedRemainingMs = const Value.absent(),
                Value<int?> lastCueSecond = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<int> startedAtMs = const Value.absent(),
                Value<int> updatedAtMs = const Value.absent(),
              }) => ActiveSessionCompanion(
                singletonId: singletonId,
                sessionId: sessionId,
                status: status,
                configJson: configJson,
                configVersion: configVersion,
                phaseOrdinal: phaseOrdinal,
                deadlineUtcMs: deadlineUtcMs,
                deadlineMonotonicMs: deadlineMonotonicMs,
                bootToken: bootToken,
                pausedRemainingMs: pausedRemainingMs,
                lastCueSecond: lastCueSecond,
                revision: revision,
                startedAtMs: startedAtMs,
                updatedAtMs: updatedAtMs,
              ),
          createCompanionCallback:
              ({
                Value<int> singletonId = const Value.absent(),
                required String sessionId,
                required String status,
                required String configJson,
                Value<int> configVersion = const Value.absent(),
                required int phaseOrdinal,
                Value<int?> deadlineUtcMs = const Value.absent(),
                Value<int?> deadlineMonotonicMs = const Value.absent(),
                Value<String?> bootToken = const Value.absent(),
                Value<int?> pausedRemainingMs = const Value.absent(),
                Value<int?> lastCueSecond = const Value.absent(),
                required int revision,
                required int startedAtMs,
                required int updatedAtMs,
              }) => ActiveSessionCompanion.insert(
                singletonId: singletonId,
                sessionId: sessionId,
                status: status,
                configJson: configJson,
                configVersion: configVersion,
                phaseOrdinal: phaseOrdinal,
                deadlineUtcMs: deadlineUtcMs,
                deadlineMonotonicMs: deadlineMonotonicMs,
                bootToken: bootToken,
                pausedRemainingMs: pausedRemainingMs,
                lastCueSecond: lastCueSecond,
                revision: revision,
                startedAtMs: startedAtMs,
                updatedAtMs: updatedAtMs,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<ActiveSession, ActiveSessionRow>(table),
                  $ActiveSessionReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({sessionEffectsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (sessionEffectsRefs) db.sessionEffects,
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (sessionEffectsRefs)
                    await $_getPrefetchedDataByColumns<
                      ActiveSessionRow,
                      ActiveSession,
                      SessionEffectRow,
                      SessionEffects
                    >(
                      currentTable: table,
                      referencedTable: $ActiveSessionReferences
                          ._sessionEffectsRefsTable(db),
                      managerFromTypedResult: (p0) => $ActiveSessionReferences(
                        db,
                        table,
                        p0,
                      ).sessionEffectsRefs,
                      currentColumn: 'session_id',
                      referencedColumn: 'session_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $ActiveSessionProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      ActiveSession,
      ActiveSessionRow,
      $ActiveSessionFilterComposer,
      $ActiveSessionOrderingComposer,
      $ActiveSessionAnnotationComposer,
      $ActiveSessionCreateCompanionBuilder,
      $ActiveSessionUpdateCompanionBuilder,
      (ActiveSessionRow, $ActiveSessionReferences),
      ActiveSessionRow,
      PrefetchHooks Function({bool sessionEffectsRefs})
    >;
typedef $SessionEffectsCreateCompanionBuilder =
    SessionEffectsCompanion Function({
      Value<String?> sessionId,
      Value<String?> dndRuleId,
      Value<int> dndCleanupPending,
      Value<int> reminderCleanupPending,
      Value<String?> playbackSnapshotJson,
      required int updatedAtMs,
      Value<int> rowid,
    });
typedef $SessionEffectsUpdateCompanionBuilder =
    SessionEffectsCompanion Function({
      Value<String?> sessionId,
      Value<String?> dndRuleId,
      Value<int> dndCleanupPending,
      Value<int> reminderCleanupPending,
      Value<String?> playbackSnapshotJson,
      Value<int> updatedAtMs,
      Value<int> rowid,
    });

final class $SessionEffectsReferences
    extends BaseReferences<_$AppDatabase, SessionEffects, SessionEffectRow> {
  $SessionEffectsReferences(super.$_db, super.$_table, super.$_typedResult);

  static ActiveSession _sessionIdTable(_$AppDatabase db) => db.activeSession
      .createAlias('session_effects__session_id__active_session__session_id');

  $ActiveSessionProcessedTableManager? get sessionId {
    final $_column = $_itemColumn<String>('session_id');
    if ($_column == null) return null;
    final manager = $ActiveSessionTableManager(
      $_db,
      $_db.activeSession,
    ).filter((f) => f.sessionId.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_sessionIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $SessionEffectsFilterComposer
    extends Composer<_$AppDatabase, SessionEffects> {
  $SessionEffectsFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get dndRuleId => $composableBuilder(
    column: $table.dndRuleId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get dndCleanupPending => $composableBuilder(
    column: $table.dndCleanupPending,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get reminderCleanupPending => $composableBuilder(
    column: $table.reminderCleanupPending,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get playbackSnapshotJson => $composableBuilder(
    column: $table.playbackSnapshotJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => ColumnFilters(column),
  );

  $ActiveSessionFilterComposer get sessionId {
    final $ActiveSessionFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.sessionId,
      referencedTable: $db.activeSession,
      getReferencedColumn: (t) => t.sessionId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $ActiveSessionFilterComposer(
            $db: $db,
            $table: $db.activeSession,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $SessionEffectsOrderingComposer
    extends Composer<_$AppDatabase, SessionEffects> {
  $SessionEffectsOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get dndRuleId => $composableBuilder(
    column: $table.dndRuleId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get dndCleanupPending => $composableBuilder(
    column: $table.dndCleanupPending,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get reminderCleanupPending => $composableBuilder(
    column: $table.reminderCleanupPending,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get playbackSnapshotJson => $composableBuilder(
    column: $table.playbackSnapshotJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  $ActiveSessionOrderingComposer get sessionId {
    final $ActiveSessionOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.sessionId,
      referencedTable: $db.activeSession,
      getReferencedColumn: (t) => t.sessionId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $ActiveSessionOrderingComposer(
            $db: $db,
            $table: $db.activeSession,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $SessionEffectsAnnotationComposer
    extends Composer<_$AppDatabase, SessionEffects> {
  $SessionEffectsAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get dndRuleId =>
      $composableBuilder(column: $table.dndRuleId, builder: (column) => column);

  GeneratedColumn<int> get dndCleanupPending => $composableBuilder(
    column: $table.dndCleanupPending,
    builder: (column) => column,
  );

  GeneratedColumn<int> get reminderCleanupPending => $composableBuilder(
    column: $table.reminderCleanupPending,
    builder: (column) => column,
  );

  GeneratedColumn<String> get playbackSnapshotJson => $composableBuilder(
    column: $table.playbackSnapshotJson,
    builder: (column) => column,
  );

  GeneratedColumn<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => column,
  );

  $ActiveSessionAnnotationComposer get sessionId {
    final $ActiveSessionAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.sessionId,
      referencedTable: $db.activeSession,
      getReferencedColumn: (t) => t.sessionId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $ActiveSessionAnnotationComposer(
            $db: $db,
            $table: $db.activeSession,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $SessionEffectsTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          SessionEffects,
          SessionEffectRow,
          $SessionEffectsFilterComposer,
          $SessionEffectsOrderingComposer,
          $SessionEffectsAnnotationComposer,
          $SessionEffectsCreateCompanionBuilder,
          $SessionEffectsUpdateCompanionBuilder,
          (SessionEffectRow, $SessionEffectsReferences),
          SessionEffectRow,
          PrefetchHooks Function({bool sessionId})
        > {
  $SessionEffectsTableManager(_$AppDatabase db, SessionEffects table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $SessionEffectsFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $SessionEffectsOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $SessionEffectsAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String?> sessionId = const Value.absent(),
                Value<String?> dndRuleId = const Value.absent(),
                Value<int> dndCleanupPending = const Value.absent(),
                Value<int> reminderCleanupPending = const Value.absent(),
                Value<String?> playbackSnapshotJson = const Value.absent(),
                Value<int> updatedAtMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SessionEffectsCompanion(
                sessionId: sessionId,
                dndRuleId: dndRuleId,
                dndCleanupPending: dndCleanupPending,
                reminderCleanupPending: reminderCleanupPending,
                playbackSnapshotJson: playbackSnapshotJson,
                updatedAtMs: updatedAtMs,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                Value<String?> sessionId = const Value.absent(),
                Value<String?> dndRuleId = const Value.absent(),
                Value<int> dndCleanupPending = const Value.absent(),
                Value<int> reminderCleanupPending = const Value.absent(),
                Value<String?> playbackSnapshotJson = const Value.absent(),
                required int updatedAtMs,
                Value<int> rowid = const Value.absent(),
              }) => SessionEffectsCompanion.insert(
                sessionId: sessionId,
                dndRuleId: dndRuleId,
                dndCleanupPending: dndCleanupPending,
                reminderCleanupPending: reminderCleanupPending,
                playbackSnapshotJson: playbackSnapshotJson,
                updatedAtMs: updatedAtMs,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<SessionEffects, SessionEffectRow>(table),
                  $SessionEffectsReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({sessionId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (sessionId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.sessionId,
                        referencedTable: $SessionEffectsReferences
                            ._sessionIdTable(db),
                        referencedColumn: $SessionEffectsReferences
                            ._sessionIdTable(db)
                            .sessionId,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $SessionEffectsProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      SessionEffects,
      SessionEffectRow,
      $SessionEffectsFilterComposer,
      $SessionEffectsOrderingComposer,
      $SessionEffectsAnnotationComposer,
      $SessionEffectsCreateCompanionBuilder,
      $SessionEffectsUpdateCompanionBuilder,
      (SessionEffectRow, $SessionEffectsReferences),
      SessionEffectRow,
      PrefetchHooks Function({bool sessionId})
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $TracksTableManager get tracks => $TracksTableManager(_db, _db.tracks);
  $PlaylistsTableManager get playlists =>
      $PlaylistsTableManager(_db, _db.playlists);
  $PlaylistTracksTableManager get playlistTracks =>
      $PlaylistTracksTableManager(_db, _db.playlistTracks);
  $SettingsTableManager get settings =>
      $SettingsTableManager(_db, _db.settings);
  $ActiveSessionTableManager get activeSession =>
      $ActiveSessionTableManager(_db, _db.activeSession);
  $SessionEffectsTableManager get sessionEffects =>
      $SessionEffectsTableManager(_db, _db.sessionEffects);
}
