/// Lightweight failure model shared across features.
///
/// `kind` drives the user-facing message; `debugDetail` keeps technical
/// context for logs only. Never put file paths, URIs or media metadata in
/// either field (Security.md).
enum FailureKind {
  validation,
  database,
  storage,
  permission,
  unsupported,
  unexpected,
}

class AppFailure implements Exception {
  const AppFailure(this.kind, {this.debugDetail, this.cause});

  final FailureKind kind;
  final String? debugDetail;
  final Object? cause;

  /// Safe, actionable text for the UI (no stack traces, no internals).
  String get userMessage => switch (kind) {
    FailureKind.validation => 'Some values are not valid. Check and try again.',
    FailureKind.database => 'FocusFlow could not open its local data. Your music files are not affected.',
    FailureKind.storage => 'Storage is not available right now.',
    FailureKind.permission => 'Permission was not granted.',
    FailureKind.unsupported => 'This feature is not available on this device.',
    FailureKind.unexpected => 'Something went wrong. Please try again.',
  };

  /// Wraps any thrown object, preserving an existing [AppFailure].
  static AppFailure from(
    Object error, {
    FailureKind fallback = FailureKind.unexpected,
  }) {
    if (error is AppFailure) return error;
    return AppFailure(
      fallback,
      debugDetail: error.runtimeType.toString(),
      cause: error,
    );
  }

  @override
  String toString() =>
      'AppFailure(${kind.name}${debugDetail == null ? '' : ': $debugDetail'})';
}
