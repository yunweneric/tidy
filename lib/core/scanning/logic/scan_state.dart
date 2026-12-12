import 'package:equatable/equatable.dart';
import 'package:tidy/core/platform/system_bridge.dart';
import 'package:tidy/core/scanning/domain/scan_node.dart';
import 'package:tidy/core/scanning/domain/scan_selection.dart';

/// Where a module is in the scan → review → clean loop.
enum ScanPhase {
  /// Never run, or reset. Shows the hero and a single Scan button.
  idle,

  /// Running. Partial results stream in underneath.
  scanning,

  /// Finished with findings. Shows the tile grid.
  results,

  /// Finished with nothing to do.
  clean,

  /// Removal in flight.
  cleaning,

  /// Removal finished. Shows what was freed.
  finished,

  failed,
}

/// What a completed removal actually did.
class CleanOutcome extends Equatable {
  const CleanOutcome({
    required this.requestedBytes,
    required this.removedCount,
    required this.failures,
    required this.movedToTrash,
  });

  /// What the user was shown before confirming. Pro-rated when only some paths
  /// went, so the report never claims more than it delivered.
  final int requestedBytes;

  final int removedCount;
  final List<RemovalFailure> failures;

  /// Trashing frees nothing until the Trash is emptied, and the summary has to
  /// say so rather than reporting phantom free space.
  final bool movedToTrash;

  bool get hasFailures => failures.isNotEmpty;

  @override
  List<Object?> get props => [
    requestedBytes,
    removedCount,
    failures.length,
    movedToTrash,
  ];
}

/// A removal in flight, step by step.
///
/// Reported after every batch, so the cleaning screen can show a real count,
/// a real running total and the names of what just went — not a spinner that
/// says the same thing for twenty seconds.
class ScanRemoval extends Equatable {
  const ScanRemoval({
    required this.completed,
    required this.total,
    required this.bytesTotal,
    this.bytesDone = 0,
    this.current,
    this.recent = const [],
    this.toTrash = true,
  });

  /// Paths dealt with so far, and in all.
  final int completed;
  final int total;

  /// Bytes of what has actually gone, against what was selected.
  final int bytesDone;
  final int bytesTotal;

  /// The path being worked on now.
  final String? current;

  /// Names of what just went, newest first.
  final List<String> recent;

  final bool toTrash;

  static const int recentLimit = 6;

  double get fraction => total == 0 ? 0 : (completed / total).clamp(0.0, 1.0);

  ScanRemoval copyWith({
    int? completed,
    int? bytesDone,
    String? current,
    List<String>? recent,
    bool clearCurrent = false,
  }) {
    return ScanRemoval(
      completed: completed ?? this.completed,
      total: total,
      bytesTotal: bytesTotal,
      bytesDone: bytesDone ?? this.bytesDone,
      current: clearCurrent ? null : (current ?? this.current),
      recent: recent ?? this.recent,
      toTrash: toTrash,
    );
  }

  @override
  List<Object?> get props => [
    completed,
    total,
    bytesDone,
    bytesTotal,
    current,
    recent,
    toTrash,
  ];
}

class ScanState extends Equatable {
  const ScanState({
    this.phase = ScanPhase.idle,
    this.roots = const [],
    this.selection = const ScanSelection.empty(),
    this.fraction,
    this.currentPath,
    this.recentPaths = const [],
    this.visitedCount = 0,
    this.permissionLimited = false,
    this.interrupted = false,
    this.outcome,
    this.error,
    this.focusedNodeId,
    this.removal,
  });

  /// Set while [ScanPhase.cleaning]; null otherwise.
  final ScanRemoval? removal;

  final ScanPhase phase;

  /// Top-level categories. Each becomes a result tile.
  final List<ScanNode> roots;

  final ScanSelection selection;

  /// 0–1, or null when the scanner cannot know the total yet.
  final double? fraction;

  /// The path being examined right now, for the rolling status line.
  final String? currentPath;

  /// The last handful of places the scanner looked, newest first.
  ///
  /// A single current path tells you the app is alive but not that it is
  /// getting anywhere — the line changes too fast to read. A short history
  /// does: you can see it walking through Caches, then Logs, then Containers.
  final List<String> recentPaths;

  /// How many distinct places have been looked at this run.
  ///
  /// The honest progress number for a filesystem walk. Most scans cannot know
  /// their total until they have already finished walking everything, so a
  /// percentage would be a guess; a count that keeps climbing is true, and
  /// still answers "is this stuck?".
  final int visitedCount;

  /// How many entries [recentPaths] keeps.
  static const int recentPathLimit = 6;

  /// At least one root was unreadable — almost always Full Disk Access.
  final bool permissionLimited;

  /// The user pressed Stop, so these results are whatever the sweep had
  /// reached — not everything there is.
  ///
  /// Worth its own flag rather than being inferred from [fraction]: a module
  /// that cannot know its total never reports one, so a partial run and a
  /// finished one look identical from the outside. Without this, Stop hands
  /// back a screen that claims to be a complete answer.
  final bool interrupted;

  final CleanOutcome? outcome;
  final String? error;

  /// The tile the user drilled into. Null means the tile grid is showing.
  final String? focusedNodeId;

  bool get isBusy => phase == ScanPhase.scanning || phase == ScanPhase.cleaning;

  int get totalBytes =>
      roots.fold<int>(0, (sum, node) => sum + node.totalBytes);

  /// What one click on Clean would remove right now, before anyone changes a
  /// tick: exactly the leaves [ScanSelection.defaultFor] starts with.
  ///
  /// This, and not [totalBytes], is what the sidebar quotes. One sweep covers
  /// caches, build output *and* applications you have not opened in months —
  /// and the last of those is never pre-ticked, so a rail promising the total
  /// would be quoting a figure that needs a decision the user has not made.
  int get preselectedBytes {
    var bytes = 0;
    for (final root in roots) {
      for (final leaf in root.leaves) {
        if (leaf.safety.preselected &&
            leaf.isRemovable &&
            !leaf.sharesStorage) {
          bytes += leaf.sizeBytes;
        }
      }
    }
    return bytes;
  }

  int get selectedBytes => selection.selectedBytes(roots);

  int get selectedCount => selection.ids.length;

  /// The node currently under review, if any.
  ScanNode? get focusedNode {
    if (focusedNodeId == null) return null;
    for (final root in roots) {
      if (root.id == focusedNodeId) return root;
    }
    return null;
  }

  ScanState copyWith({
    ScanPhase? phase,
    List<ScanNode>? roots,
    ScanSelection? selection,
    double? fraction,
    String? currentPath,
    List<String>? recentPaths,
    int? visitedCount,
    bool? permissionLimited,
    bool? interrupted,
    CleanOutcome? outcome,
    String? error,
    String? focusedNodeId,
    ScanRemoval? removal,
    bool clearRemoval = false,
    bool clearOutcome = false,
    bool clearFocus = false,
    bool clearError = false,
  }) {
    return ScanState(
      phase: phase ?? this.phase,
      roots: roots ?? this.roots,
      selection: selection ?? this.selection,
      fraction: fraction ?? this.fraction,
      currentPath: currentPath ?? this.currentPath,
      recentPaths: recentPaths ?? this.recentPaths,
      visitedCount: visitedCount ?? this.visitedCount,
      permissionLimited: permissionLimited ?? this.permissionLimited,
      interrupted: interrupted ?? this.interrupted,
      outcome: clearOutcome ? null : (outcome ?? this.outcome),
      error: clearError ? null : (error ?? this.error),
      focusedNodeId: clearFocus ? null : (focusedNodeId ?? this.focusedNodeId),
      removal: clearRemoval ? null : (removal ?? this.removal),
    );
  }

  @override
  List<Object?> get props => [
    phase,
    roots,
    selection.ids,
    fraction,
    currentPath,
    recentPaths,
    visitedCount,
    permissionLimited,
    interrupted,
    outcome,
    error,
    focusedNodeId,
    removal,
  ];
}
