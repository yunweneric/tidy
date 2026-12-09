import 'package:equatable/equatable.dart';

/// Where a long-running action has got to, for the UI to show while it runs.
///
/// Deliberately generic — restoring from the Trash, deleting forever, removing
/// launch items and clearing history all report the same four things: what is
/// happening, how many of how many, what it is on now, and (when it is about
/// disk space) how many bytes so far.
class TaskStatus extends Equatable {
  const TaskStatus({
    required this.title,
    this.completed = 0,
    this.total,
    this.current,
    this.bytes,
  });

  /// "Deleting forever", "Putting back"…
  final String title;

  final int completed;

  /// Null when the work cannot know its own size.
  final int? total;

  /// The item being worked on now.
  final String? current;

  /// Running byte figure, when there is one.
  final int? bytes;

  double? get fraction {
    final t = total;
    if (t == null || t <= 0) return null;
    return (completed / t).clamp(0.0, 1.0);
  }

  TaskStatus advance({required int completed, String? current, int? bytes}) =>
      TaskStatus(
        title: title,
        completed: completed,
        total: total,
        current: current ?? this.current,
        bytes: bytes ?? this.bytes,
      );

  @override
  List<Object?> get props => [title, completed, total, current, bytes];
}

/// Splits [items] into at most [batches] runs, so a long list can report
/// progress after each one without becoming one call per item.
Iterable<List<T>> inBatches<T>(List<T> items, {int batches = 40}) sync* {
  if (items.isEmpty) return;
  final size = (items.length / batches).ceil().clamp(1, items.length);
  for (var start = 0; start < items.length; start += size) {
    yield items.sublist(start, (start + size).clamp(0, items.length));
  }
}
