const defaults = {
  'start': 540,
  'end': 1080,
  'interval': 45,
  'week': 31,
  'lunch': 1,
  'lunchStart': 720,
  'lunchEnd': 780,
  'sound': 1,
  'pause': 0,
  'pet': 1,
  'top': 1,
  'countdown': 1,
  'interactive': 1,
  'size': 180,
  'due': 0,
  'session': 0,
};
String clock(int min) =>
    '${(min ~/ 60).toString().padLeft(2, "0")}:${(min % 60).toString().padLeft(2, "0")}';

class Schedule {
  final Map<String, int> p;
  Schedule(this.p);
  int get interval => p['interval']!;
  String status(DateTime now) {
    if (p['pause'] == 1) return '已暂停';
    return _workStatus(now);
  }

  String _workStatus(DateTime now) {
    if (p['week']! & (1 << (now.weekday - 1)) == 0) return '休息日';
    final m = now.hour * 60 + now.minute;
    if (m < p['start']!) return '${clock(p['start']!)} 开始';
    if (m >= p['end']!) return '已下班';
    if (p['lunch'] == 1 && m >= p['lunchStart']! && m < p['lunchEnd']!)
      return '午休中';
    return '';
  }

  bool sync(DateTime now, {int? delay}) {
    if (status(now).isNotEmpty) return false;
    final start =
        p['lunch'] == 1 &&
            now.hour * 60 + now.minute >= p['lunchEnd']! &&
            p['start']! < p['lunchEnd']!
        ? p['lunchEnd']!
        : p['start']!;
    final session = DateTime(
      now.year,
      now.month,
      now.day,
      0,
      start,
    ).millisecondsSinceEpoch;
    if (delay == null && session == p['session']) return false;
    p['session'] = session;
    p['due'] = now
        .add(Duration(minutes: delay ?? interval))
        .millisecondsSinceEpoch;
    return true;
  }

  // Only acknowledge the reminder that actually played, never a snooze,
  // another work session or a manual drink entered during the animation.
  bool finishReminder(DateTime now, int token, {DateTime? started}) {
    if (token <= 0 ||
        token != p['due'] ||
        status(now).isNotEmpty ||
        secondsLeft(now) > 0)
      return false;
    // Publish only after the final frame. Skip missed cycles after system sleep.
    final start = started?.millisecondsSinceEpoch ?? token;
    final period = Duration(minutes: interval).inMilliseconds;
    final elapsed = now.millisecondsSinceEpoch - start;
    if (elapsed < 0) return false;
    p['due'] = start + (elapsed ~/ period + 1) * period;
    return true;
  }

  int secondsLeft(DateTime now) =>
      ((p['due']! - now.millisecondsSinceEpoch) / 1000).ceil().clamp(
        0,
        interval * 60,
      );
  int counter(DateTime now) => switch (_workStatus(now)) {
    '' => p['pause'] == 1 ? -1 : secondsLeft(now),
    '午休中' => -2,
    '休息日' => -3,
    '已下班' => -4,
    _ => -5,
  };
  String remaining(DateTime now) {
    final seconds = secondsLeft(now);
    return '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  int left(DateTime now) => ((p['due']! - now.millisecondsSinceEpoch) / 60000)
      .ceil()
      .clamp(0, interval);
}
