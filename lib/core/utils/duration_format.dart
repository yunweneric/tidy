/// How long until something happens, in the fewest units that stay accurate.
///
/// `6d 1h 4m`, `1h 4m`, `4m`, `now`. Leading units are dropped when they are
/// zero, trailing ones are kept: `2d 0h 5m` reads as a mistake, while `2d 5m`
/// reads as a fact. Seconds are never shown — every caller is counting down a
/// window measured in hours, and a ticking seconds digit in a menu bar popover
/// is movement that means nothing.
String formatCountdown(Duration left) {
  if (left <= Duration.zero) return 'now';

  final days = left.inDays;
  final hours = left.inHours % 24;
  final minutes = left.inMinutes % 60;

  return [
    if (days > 0) '${days}d',
    if (days > 0 || hours > 0) '${hours}h',
    '${minutes}m',
  ].join(' ');
}

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// The wall-clock moment something happens, as short as stays unambiguous.
///
/// `3:40 PM` for later today, `Tomorrow 3:40 PM`, `Mon 3:40 PM` inside the next
/// six days, and `Mon 21 Dec, 3:40 PM` past that. A countdown says how long to
/// wait; this says *when*, which is what someone planning around a limit
/// actually needs — "2d 4h" makes them do the sum.
String formatResetTime(DateTime at, {DateTime? now}) {
  final from = now ?? DateTime.now();
  final local = at.toLocal();
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  final clock = '$hour:$minute ${local.hour < 12 ? 'AM' : 'PM'}';

  final today = DateTime(from.year, from.month, from.day);
  final day = DateTime(local.year, local.month, local.day);
  final days = day.difference(today).inDays;

  if (days <= 0) return clock;
  if (days == 1) return 'Tomorrow $clock';
  final weekday = _weekdays[local.weekday - 1];
  if (days < 7) return '$weekday $clock';
  return '$weekday ${local.day} ${_months[local.month - 1]}, $clock';
}
