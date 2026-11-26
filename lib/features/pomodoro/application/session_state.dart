import '../domain/session_recovery.dart';
import '../domain/session_snapshot.dart';
import '../domain/timer_engine.dart';

enum SessionViewKind {
  /// Startup restore not finished yet.
  loading,

  /// No session record: setup.
  idle,

  /// A live session owned by this process (running or paused).
  active,

  /// Cold start found a session: waiting for Resume / End. No effects.
  recovery,

  /// Finished; waiting for the user to acknowledge the summary.
  completed,
}

enum SessionIssueKind {
  /// Start could not be saved; nothing started.
  startFailed,

  /// A checkpoint (phase change / cue marker) could not be saved. The timer
  /// keeps projecting from the last saved state; cues are suppressed.
  saveFailed,

  /// Pause / Resume / End could not be saved; state unchanged.
  commandFailed,

  /// The stored session could not be read.
  loadFailed,
}

class SessionIssue {
  const SessionIssue(this.kind, this.message);
  final SessionIssueKind kind;

  /// Safe, actionable text for the UI.
  final String message;
}

/// Immutable view state of the app-scoped session. Emitted only when
/// something visible changes (at most once per displayed second while
/// running), so widgets can select narrow slices of it.
class SessionState {
  const SessionState({
    required this.kind,
    this.snapshot,
    this.remainingMs = 0,
    this.recovery,
    this.summary,
    this.issue,
    this.starting = false,
    this.cleanupBlocked = false,
    this.unsaved = false,
  });

  static const loading = SessionState(kind: SessionViewKind.loading);
  static const idle = SessionState(kind: SessionViewKind.idle);

  final SessionViewKind kind;

  /// Current projected snapshot (may be ahead of the last saved one).
  final SessionSnapshot? snapshot;

  /// Remaining time of the current phase when this state was emitted.
  final int remainingMs;
  final RecoveryAssessment? recovery;
  final CompletionSummary? summary;
  final SessionIssue? issue;

  /// A Start is being committed (Start button shows progress).
  final bool starting;

  /// A previous session still carries cleanup obligations; a new session
  /// cannot start until they are resolved (never silently dropped).
  final bool cleanupBlocked;

  /// The latest checkpoint is not durable yet (see [SessionIssueKind]).
  final bool unsaved;

  int get displaySeconds => TimerEngine.displaySeconds(remainingMs);
  PhaseInfo? get phase => snapshot?.phase;
  bool get isPaused => snapshot?.status == SessionStatus.paused;
  bool get isRunning => snapshot?.status == SessionStatus.running;

  /// Derived warning state (`0 < remaining <= 5 s`), visual even when cues
  /// are disabled.
  bool get isWarning =>
      kind == SessionViewKind.active &&
      isRunning &&
      TimerEngine.isWarningSecond(displaySeconds);

  /// Whether the session route must be shown (route guard).
  bool get hasSession =>
      kind == SessionViewKind.active ||
      kind == SessionViewKind.recovery ||
      kind == SessionViewKind.completed;

  SessionState copyWith({
    SessionViewKind? kind,
    SessionSnapshot? Function()? snapshot,
    int? remainingMs,
    RecoveryAssessment? Function()? recovery,
    CompletionSummary? Function()? summary,
    SessionIssue? Function()? issue,
    bool? starting,
    bool? cleanupBlocked,
    bool? unsaved,
  }) => SessionState(
    kind: kind ?? this.kind,
    snapshot: snapshot != null ? snapshot() : this.snapshot,
    remainingMs: remainingMs ?? this.remainingMs,
    recovery: recovery != null ? recovery() : this.recovery,
    summary: summary != null ? summary() : this.summary,
    issue: issue != null ? issue() : this.issue,
    starting: starting ?? this.starting,
    cleanupBlocked: cleanupBlocked ?? this.cleanupBlocked,
    unsaved: unsaved ?? this.unsaved,
  );
}
