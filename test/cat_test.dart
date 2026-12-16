import 'package:flutter_test/flutter_test.dart';
import 'package:drink_water_cat/main.dart';
import 'package:drink_water_cat/schedule.dart';
import 'package:drink_water_cat/store.dart';
import 'package:flutter/material.dart';

void main() {
  test('bowl switches at work and lunch boundaries, even while paused', () {
    final p = {...defaults, 'lunchStart': 715, 'lunchEnd': 785};
    final s = Schedule(p);
    int at(int hour, int minute) {
      final t = DateTime(2026, 12, 16, hour, minute);
      s.sync(t);
      return s.counter(t);
    }

    expect(at(8, 59), -5);
    expect(at(9, 0), 2700);
    expect(at(11, 55), -2);
    expect(at(13, 4), -2);
    expect(at(13, 5), 2700);
    expect(at(18, 0), -4);
    expect(s.counter(DateTime(2026, 12, 19, 10)), -3);
    p['pause'] = 1;
    expect(at(10, 0), -1);
    expect(at(12, 0), -2);
    expect(at(18, 0), -4);
  });
  test('five minutes from actual start, reveal after return', () {
    final p = {...defaults, 'interval': 5};
    final s = Schedule(p);
    s.sync(DateTime(2026, 12, 16, 10));
    final start = DateTime(2026, 12, 16, 10, 5, 1, 250);
    final end = start.add(const Duration(milliseconds: 22600));
    expect(s.counter(end), 0);
    expect(s.finishReminder(end, p['due']!, started: start), true);
    expect(s.remaining(end), '04:38');
    expect(p['due'], start.add(const Duration(minutes: 5)).millisecondsSinceEpoch);
  });
  test('animation consumes part of the interval, even off the minute', () {
    final p = {...defaults, 'interval': 7};
    final s = Schedule(p);
    s.sync(DateTime(2026, 12, 16, 10, 1, 17, 265));
    final token = p['due']!;
    final end = DateTime(2026, 12, 16, 10, 8, 36, 931);
    expect(s.counter(end), 0);
    expect(s.finishReminder(end, token), true);
    expect(
      p['due'],
      DateTime(2026, 12, 16, 10, 15, 17, 265).millisecondsSinceEpoch,
    );
    expect(s.counter(end.add(const Duration(seconds: 1))), 400);
  });
  test(
    'finish a real alert once, preserving snooze, manual drink, breaks and previews',
    () {
      final p = {...defaults};
      final s = Schedule(p);
      final t = DateTime(2026, 12, 16, 9);
      s.sync(t);
      final id = p['due']!;
      final end = t.add(const Duration(minutes: 45, seconds: 20));
      expect(s.counter(end), 0);
      expect(s.finishReminder(end, 0), false);
      expect(s.finishReminder(end, id), true);
      expect(s.counter(end), 2680);
      expect(s.finishReminder(end, id), false);
      final id2 = p['due']!;
      s.sync(end, delay: 5);
      expect(s.finishReminder(end, id2), false);
      expect(s.counter(end), 300);
      final snooze = p['due']!;
      s.sync(end, delay: 45);
      expect(s.finishReminder(end, snooze), false);
      expect(s.finishReminder(DateTime(2026, 12, 16, 12), p['due']!), false);
    },
  );
  test('seconds, extended intervals, snooze and breaks', () {
    final p = {...defaults, 'interval': 180};
    final s = Schedule(p);
    final start = DateTime(2026, 12, 16, 9);
    s.sync(start);
    expect(s.remaining(start), '180:00');
    expect(s.counter(start.add(const Duration(seconds: 1))), 10799);
    s.sync(start, delay: 5);
    expect(s.remaining(start.add(const Duration(seconds: 1))), '04:59');
    expect(s.counter(start.add(const Duration(minutes: 5))), 0);
    expect(s.counter(DateTime(2026, 12, 16, 12)), -2);
    p['pause'] = 1;
    expect(s.counter(start), -1);
  });
  test('custom lunch boundaries and restart', () {
    final p = {...defaults, 'lunchStart': 695, 'lunchEnd': 805};
    final s = Schedule(p);
    DateTime at(int h, int m) => DateTime(2026, 12, 16, h, m);
    expect(s.sync(at(10, 0)), true);
    expect(s.status(at(11, 34)), '');
    expect(s.status(at(11, 35)), '午休中');
    expect(s.status(at(13, 24)), '午休中');
    expect(s.sync(at(13, 25)), true);
    expect(Schedule(p).sync(at(13, 26)), false);
    expect(s.left(at(13, 26)), 44);
    p['lunch'] = 0;
    expect(s.status(at(12, 0)), '');
  });
  test('work sessions, restart, lunch, snooze, weekend and pause', () {
    final p = {...defaults};
    final s = Schedule(p);
    DateTime t(int h, [int m = 0]) => DateTime(2026, 12, 16, h, m);
    expect(s.sync(t(8)), false);
    expect(s.sync(t(9)), true);
    expect(Schedule(p).sync(t(9, 30)), false);
    expect(s.left(t(9, 30)), 15);
    expect(s.left(t(9, 45)), 0);
    s.sync(t(9, 45), delay: 5);
    expect(s.left(t(9, 46)), 4);
    expect(s.status(t(12)), '午休中');
    expect(s.sync(t(13)), true);
    expect(s.left(t(13)), 45);
    expect(s.status(t(18)), '已下班');
    expect(s.status(DateTime(2026, 12, 19, 10)), '休息日');
    p['pause'] = 1;
    expect(s.status(t(10)), '已暂停');
  });
  test('sqlite persistence and local day boundaries', () {
    final db = Store(':memory:');
    final t = DateTime(2026, 12, 16, 23, 59);
    db.save(defaults, drink: t.millisecondsSinceEpoch);
    expect(db.count(t), 1);
    expect(db.count(t.add(const Duration(minutes: 1))), 0);
    expect(db.read(), defaults);
    db.close();
  });
  testWidgets('compact panel, settings and drink', (tester) async {
    final db = Store(':memory:');
    db.save({...defaults, 'pause': 1});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(174, 64);
    await tester.pumpWidget(MaterialApp(home: CatApp(db)));
    await tester.tap(find.text('已暂停'));
    tester.view.physicalSize = const Size(332, 238);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('提醒设置'));
    tester.view.physicalSize = const Size(332, 478);
    await tester.pumpAndSettle();
    Future<void> select(String key) async {
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }

    Future<void> confirm() async {
      await tester.tap(find.text('确定').last);
      await tester.pumpAndSettle();
    }

    await select('pick-开始时间');
    await select('hour-8');
    await select('minute-37');
    await confirm();
    expect(find.text('08:37'), findsOneWidget);
    await select('pick-结束时间');
    await select('hour-24');
    await confirm();
    expect(find.text('24:00'), findsOneWidget);
    await select('pick-每隔');
    await select('interval-45');
    await confirm();
    await tester.tap(find.byTooltip('增加每隔'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('12:00 – 13:00'));
    await tester.pumpAndSettle();
    await select('pick-午休开始');
    await select('hour-11');
    await select('minute-55');
    await confirm();
    await tester.tap(find.byTooltip('推迟午休结束'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(find.text('11:55 – 13:05'), findsOneWidget);
    await tester.tap(find.text('桌面猫咪'));
    await tester.pumpAndSettle();
    expect(find.text('显示桌面猫咪'), findsOneWidget);
    expect(find.text('常驻倒计时'), findsOneWidget);
    await tester.tap(find.byType(Switch).at(3));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存设置'));
    tester.view.physicalSize = const Size(174, 64);
    await tester.pumpAndSettle();
    expect(db.read()['start'], 517);
    expect(db.read()['end'], 1440);
    expect(db.read()['interval'], 50);
    expect(db.read()['pet'], 0);
    expect(db.read()['countdown'], 0);
    expect(db.read()['lunchStart'], 715);
    expect(db.read()['lunchEnd'], 785);
    await tester.tap(find.text('已暂停'));
    tester.view.physicalSize = const Size(332, 238);
    await tester.pumpAndSettle();
    await tester.tap(find.text('喝了一杯'));
    await tester.pumpAndSettle();
    expect(db.count(DateTime.now()), 1);
    db.close();
  });
}
