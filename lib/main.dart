import 'dart:async';
import 'dart:ffi' hide Size;
import 'dart:io';
import 'package:ffi/ffi.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'store.dart';
import 'schedule.dart';

const ink = Color(0xff193e39),
    green = Color(0xff087961),
    mint = Color(0xffdaf3e8),
    paper = Color(0xfff9faf5),
    orange = Color(0xffac461b);
final post = DynamicLibrary.open('user32.dll')
    .lookupFunction<
      Int32 Function(IntPtr, Uint32, IntPtr, IntPtr),
      int Function(int, int, int, int)
    >('PostMessageW');
const macChannel = MethodChannel('drink_water_cat/desktop');
bool macDesktop = false;
(int, int) macFinished = (0, 0);
void host(int action, [int a = 0, int b = 0]) {
  if (macDesktop) {
    unawaited(macChannel.invokeMethod<void>('host', [action, a, b]));
    return;
  }
  final id = Platform.environment['CAT_WINDOW'];
  if (id != null) post(int.parse(id), 0x8100 + action, a, b);
}

final _endKey = 'DrinkWaterCat.EndTime'.toNativeUtf16();
final _finishedKey = 'DrinkWaterCat.Finished'.toNativeUtf16();
final _takeFinished = DynamicLibrary.open('user32.dll')
    .lookupFunction<
      IntPtr Function(IntPtr, Pointer<Utf16>),
      int Function(int, Pointer<Utf16>)
    >('RemovePropW');
(int, int) completedReminder() {
  if (macDesktop) {
    final result = macFinished;
    macFinished = (0, 0);
    return result;
  }
  final h = Platform.environment['CAT_WINDOW'];
  if (h == null) return (0, 0);
  final id = int.parse(h);
  final token = _takeFinished(id, _finishedKey);
  return (token, token == 0 ? 0 : _takeFinished(id, _endKey));
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  macDesktop = Platform.isMacOS;
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        fontFamily: 'Noto Sans SC',
        fontFamilyFallback: const ['Microsoft YaHei UI', 'Microsoft YaHei'],
        colorScheme: ColorScheme.fromSeed(seedColor: green),
        scaffoldBackgroundColor: paper,
      ),
      home: CatApp(Store()),
    ),
  );
}

class CatApp extends StatefulWidget {
  final Store db;
  const CatApp(this.db, {super.key});
  @override
  State<CatApp> createState() => _CatState();
}

class _CatState extends State<CatApp> {
  late final p = {...defaults, ...widget.db.read()};
  late final schedule = Schedule(p);
  late final Timer timer;
  DateTime now = DateTime.now();
  int page = 0, count = 0;
  bool petsTab = false;
  bool get pet => p['pet'] == 1;
  void configure() {
    if (!macDesktop && Platform.environment['CAT_WINDOW'] == null) return;
    page = pet ? 1 : 0;
    host(
      4,
      p['pet']! + 2 * p['interactive']! + 8 * p['top']! + 16 * p['countdown']!,
      p['size']!,
    );
    notifyTime();
  }

  void notifyTime() => host(6, schedule.counter(now), schedule.interval * 60);
  late Map<String, int> draft;
  bool get due => schedule.status(now).isEmpty && schedule.left(now) == 0;
  @override
  void initState() {
    super.initState();
    if (macDesktop) {
      macChannel.setMethodCallHandler((call) async {
        if (call.method == 'open') show(1);
        if (call.method == 'finished') {
          macFinished = (
            call.arguments as int,
            DateTime.now().millisecondsSinceEpoch,
          );
          tick(false);
        }
      });
    }
    count = widget.db.count(now);
    configure();
    tick(true);
    timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (pending != 0 ||
          DateTime.now().difference(now).inMilliseconds.abs() >= 950)
        tick(false);
    });
  }

  @override
  void dispose() {
    if (macDesktop) macChannel.setMethodCallHandler(null);
    timer.cancel();
    super.dispose();
  }

  int pending = 0;
  late DateTime reminderStarted;

  void tick(bool initial) {
    final t = DateTime.now();
    final before = due;
    final old = schedule.status(now);
    final left = schedule.counter(now);
    final day = now.day != t.day || now.month != t.month || now.year != t.year;
    now = t;
    if (day) count = widget.db.count(t);
    if (schedule.sync(t)) widget.db.save(p);
    final (token, endedAt) = completedReminder();
    if (pending != 0) {
      if (!due || p['due'] != pending) {
        pending = 0;
      } else if (token == pending) {
        final end = endedAt > 0
            ? DateTime.fromMillisecondsSinceEpoch(endedAt)
            : t;
        if (schedule.finishReminder(end, pending, started: reminderStarted))
          widget.db.save(p);
        pending = 0;
      }
    }
    final repeat = due && now.millisecondsSinceEpoch >= (p['nextAlert'] ?? 0);
    if (pending == 0 && due && (initial || !before || repeat)) {
      p['nextAlert'] = pet
          ? 0
          : now
                .add(Duration(minutes: schedule.interval))
                .millisecondsSinceEpoch;
      widget.db.save(p);
      if (p['sound'] == 1) host(2);
      if (pet) {
        pending = p['due']!;

        reminderStarted = DateTime.now();
        host(5, pending);
      } else if (page != 2) {
        show(1);
      }
    }
    if (initial || left != schedule.counter(t) || old != schedule.status(t))
      notifyTime();
    if (!initial &&
        (day ||
            (left != schedule.counter(t) && page != 2) ||
            old != schedule.status(t) ||
            due != before))
      setState(() {});
  }

  void show(int value) {
    if (value == 0 &&
        pet &&
        (macDesktop || Platform.environment['CAT_WINDOW'] != null)) {
      setState(() => page = 1);
      host(0);
      return;
    }
    if (value == 2) {
      draft = {...p};
      petsTab = false;
    }
    setState(() => page = value);
    host(0, value == 0 ? 174 : 332, [64, 238, 478][value]);
  }

  void reset({bool drank = false, int? delay}) {
    now = DateTime.now();
    p['session'] = 0;
    schedule.sync(now, delay: delay);
    widget.db.save(p, drink: drank ? now.millisecondsSinceEpoch : null);
    count = widget.db.count(now);
    notifyTime();
    show(0);
  }

  Widget label(
    String s, [
    double size = 14,
    Color c = ink,
    FontWeight w = FontWeight.w500,
  ]) => Text(
    s,
    style: TextStyle(
      fontFamily: 'Noto Sans SC',
      fontFamilyFallback: const ['Microsoft YaHei UI', 'Microsoft YaHei'],
      fontSize: size,
      color: c,
      fontWeight: w,
      height: 1.3,
    ),
  );
  Widget icon(IconData i, String tip, VoidCallback fn) => IconButton(
    tooltip: tip,
    icon: Icon(i, size: 19, color: ink),
    onPressed: fn,
    visualDensity: VisualDensity.compact,
  );
  Widget drag(Widget child) => MouseRegion(
    cursor: SystemMouseCursors.move,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (_) => host(1),
      onTap: page == 0 ? () => show(1) : null,
      child: child,
    ),
  );
  Widget cat(double size) => Platform.environment['CAT_WINDOW'] != null
      ? SizedBox(
          width: size,
          height: size,
          child: ClipRect(
            child: Align(
              alignment: Alignment.centerLeft,
              child: OverflowBox(
                alignment: Alignment.centerLeft,
                maxWidth: size * 1.37,
                child: Image.file(
                  File(
                    '${File(Platform.resolvedExecutable).parent.path}/data/bowl.png',
                  ),
                  width: size * 1.37,
                ),
              ),
            ),
          ),
        )
      : CustomPaint(
          size: Size.square(size),
          painter: Kitty(due, schedule.status(now).isNotEmpty),
        );
  String get title {
    final status = schedule.status(now);
    if (status.isNotEmpty) return status;
    return due ? '该喝水啦' : schedule.remaining(now);
  }

  Widget compact() => drag(
    Container(
      color: due ? const Color(0xffffe5cb) : paper,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          cat(46),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                label(
                  due
                      ? '喝水猫'
                      : schedule.status(now).isEmpty
                      ? '下次喝水'
                      : '今日 $count 杯',
                  11,
                  green,
                ),
                label(title, 16, due ? orange : ink, FontWeight.bold),
              ],
            ),
          ),
          const Icon(Icons.expand_more, size: 16, color: green),
        ],
      ),
    ),
  );
  Widget header(String s) => Row(
    children: [
      Expanded(
        child: drag(
          Row(
            children: [
              const Icon(Icons.drag_indicator, size: 18, color: green),
              const SizedBox(width: 6),
              label(s, 16),
            ],
          ),
        ),
      ),
      if (page == 1 && pet)
        icon(Icons.play_circle_outline, '预览喝水动画', () {
          show(0);
          host(5);
        }),
      if (page == 1) icon(Icons.settings_outlined, '提醒设置', () => show(2)),
      icon(Icons.close, '收起', () => show(0)),
    ],
  );
  Widget button(String text, VoidCallback fn, {bool primary = false}) =>
      Expanded(
        child: SizedBox(
          height: 43,
          child: FilledButton(
            style: FilledButton.styleFrom(
              padding: EdgeInsets.zero,
              backgroundColor: primary ? green : mint,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: fn,
            child: label(text, 14, primary ? Colors.white : green),
          ),
        ),
      );
  Widget panel() => Column(
    children: [
      header('喝水猫'),
      Expanded(
        child: Row(
          children: [
            cat(76),
            const SizedBox(width: 18),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                label(
                  due
                      ? '喝口水，歇一歇'
                      : schedule.status(now).isEmpty
                      ? '下次喝水还有'
                      : '提醒状态',
                  13,
                  green,
                ),
                label(title, 26, due ? orange : ink, FontWeight.bold),
                label('今日已喝 $count 杯', 13, ink, FontWeight.normal),
              ],
            ),
          ],
        ),
      ),
      Row(
        children: [
          if (due)
            button('5 分钟后', () => reset(delay: 5))
          else
            button(p['pause'] == 1 ? '恢复提醒' : '暂停提醒', () {
              p['pause'] = 1 - p['pause']!;
              reset();
            }),
          const SizedBox(width: 10),
          button('喝了一杯', () => reset(drank: true), primary: true),
        ],
      ),
    ],
  );
  // Keep the picker inside the narrow desktop panel. All minute values fit at once.
  Future<int?> pickValue(
    String name,
    int initial,
    int min,
    int max, {
    bool interval = false,
  }) {
    int value = initial;
    bool minutes = false;
    int section = (initial - 1) ~/ 60;
    return showDialog<int>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, update) {
          Widget tab(String text, bool active, VoidCallback select) => Expanded(
            child: Material(
              color: active ? green : mint,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                onTap: select,
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  height: 38,
                  child: Center(
                    child: label(
                      text,
                      interval ? 12 : 16,
                      active ? Colors.white : green,
                    ),
                  ),
                ),
              ),
            ),
          );
          String two(int n) => n.toString().padLeft(2, '0');
          final columns = minutes || interval ? 6 : 5;
          return Dialog(
            insetPadding: const EdgeInsets.all(10),
            backgroundColor: paper,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(child: label(interval ? '提醒间隔' : name, 16)),
                      label(interval ? '$value 分钟' : clock(value), 16, green),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: interval
                        ? [
                            for (int i = 0; i < 3; i++) ...[
                              if (i > 0) const SizedBox(width: 4),
                              tab(
                                '${i == 0 ? 5 : i * 60 + 1}–${(i + 1) * 60}',
                                section == i,
                                () => update(() => section = i),
                              ),
                            ],
                          ]
                        : [
                            tab(
                              '${two(value ~/ 60)} 时',
                              !minutes,
                              () => update(() => minutes = false),
                            ),
                            const SizedBox(width: 6),
                            tab(
                              '${two(value % 60)} 分',
                              minutes,
                              () => update(() => minutes = true),
                            ),
                          ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 268,
                    child: GridView.count(
                      padding: EdgeInsets.zero,
                      physics: const NeverScrollableScrollPhysics(),
                      crossAxisCount: columns,
                      mainAxisExtent: minutes || interval ? 26.7 : 51,
                      children: List.generate(interval || minutes ? 60 : 25, (
                        i,
                      ) {
                        final n = interval ? section * 60 + 1 + i : i;
                        final v = interval
                            ? n
                            : minutes
                            ? (value ~/ 60) * 60 + n
                            : n * 60 + value % 60;
                        final enabled = interval || minutes
                            ? v >= min && v <= max
                            : n * 60 <= max && n * 60 + 59 >= min;
                        final selected = interval
                            ? v == value
                            : minutes
                            ? n == value % 60
                            : n == value ~/ 60;
                        return Padding(
                          padding: const EdgeInsets.all(1),
                          child: Material(
                            color: selected ? green : Colors.transparent,
                            borderRadius: BorderRadius.circular(7),
                            child: InkWell(
                              key: ValueKey(
                                '${interval
                                    ? "interval"
                                    : minutes
                                    ? "minute"
                                    : "hour"}-$n',
                              ),
                              onTap: enabled
                                  ? () => update(() {
                                      value = v.clamp(min, max);
                                      if (!interval) minutes = true;
                                    })
                                  : null,
                              borderRadius: BorderRadius.circular(7),
                              child: Center(
                                child: label(
                                  interval ? '$n' : two(n),
                                  14,
                                  !enabled
                                      ? Colors.black26
                                      : selected
                                      ? Colors.white
                                      : ink,
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      button('取消', () => Navigator.pop(dialog)),
                      const SizedBox(width: 8),
                      button(
                        '确定',
                        () => Navigator.pop(dialog, value),
                        primary: true,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget timeField(String name, String text, VoidCallback select) => Material(
    color: mint,
    borderRadius: BorderRadius.circular(10),
    child: InkWell(
      key: ValueKey('pick-$name'),
      onTap: select,
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: 96,
        height: 34,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: label(text, 15, green, FontWeight.w600),
              ),
            ),
            const Icon(Icons.arrow_drop_down, size: 17, color: green),
          ],
        ),
      ),
    ),
  );

  Widget step(String name, String key, int delta, int min, int max) {
    final n = draft[key]!;
    void change(int by) =>
        setState(() => draft[key] = (n + by).clamp(min, max));
    return SizedBox(
      height: 46,
      child: Row(
        children: [
          Expanded(child: label(name)),
          icon(Icons.remove_circle_outline, '减少$name', () => change(-delta)),
          timeField(name, key == 'interval' ? '$n 分钟' : clock(n), () async {
            final choice = await pickValue(
              name,
              n,
              min,
              max,
              interval: key == 'interval',
            );
            if (mounted && choice != null) setState(() => draft[key] = choice);
          }),
          icon(Icons.add_circle_outline, '增加$name', () => change(delta)),
        ],
      ),
    );
  }

  Widget toggle(String name, String k) => SizedBox(
    height: 44,
    child: Row(
      children: [
        Expanded(child: label(name)),
        Switch(
          activeThumbColor: green,
          value: draft[k] == 1,
          onChanged: (v) => setState(() => draft[k] = v ? 1 : 0),
        ),
      ],
    ),
  );
  Future<void> lunchTimes() async {
    var from = draft['lunchStart']!, until = draft['lunchEnd']!;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, update) {
          Widget timeRow(
            String name,
            int value,
            int min,
            int max,
            ValueChanged<int> change,
          ) => Row(
            children: [
              Expanded(child: label(name)),
              icon(
                Icons.remove_circle_outline,
                '提前$name',
                () => update(() => change((value - 5).clamp(min, max))),
              ),
              timeField(name, clock(value), () async {
                final result = await pickValue(name, value, min, max);
                if (context.mounted && result != null)
                  update(() => change(result));
              }),
              icon(
                Icons.add_circle_outline,
                '推迟$name',
                () => update(() => change((value + 5).clamp(min, max))),
              ),
            ],
          );
          return Dialog(
            backgroundColor: paper,
            insetPadding: const EdgeInsets.all(14),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  label('午休时间', 18),
                  const SizedBox(height: 12),
                  timeRow('午休开始', from, 0, until - 1, (v) => from = v),
                  timeRow('午休结束', until, from + 1, 1440, (v) => until = v),
                  const SizedBox(height: 10),
                  label('午休结束后重新倒计时', 13, green, FontWeight.normal),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      button('取消', () => Navigator.pop(dialog, false)),
                      const SizedBox(width: 10),
                      button(
                        '确定',
                        () => Navigator.pop(dialog, true),
                        primary: true,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (saved == true && mounted)
      setState(() {
        draft['lunchStart'] = from;
        draft['lunchEnd'] = until;
        draft['lunch'] = 1;
      });
  }

  Widget settings() {
    final start = draft['start']!, end = draft['end']!;
    final span = draft['lunch'] == 1
        ? math.max(
            math.min(draft['lunchStart']!, end) - start,
            end - math.max(start, draft['lunchEnd']!),
          )
        : end - start;
    final error = draft['week'] == 0
        ? '请至少选一天'
        : span <= draft['interval']!
        ? '工作时段需长于提醒间隔'
        : '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: drag(
                const Icon(Icons.drag_indicator, color: green, size: 18),
              ),
            ),
            TextButton(
              onPressed: () => setState(() => petsTab = false),
              child: label('提醒设置', 16, petsTab ? Colors.grey : green),
            ),
            TextButton(
              onPressed: () => setState(() => petsTab = true),
              child: label('桌面猫咪', 16, petsTab ? green : Colors.grey),
            ),
            icon(Icons.close, '收起', () => show(0)),
          ],
        ),
        if (petsTab) ...[
          toggle('显示桌面猫咪', 'pet'),
          toggle('始终置顶', 'top'),
          toggle('鼠标移入时唤醒', 'interactive'),
          toggle('常驻倒计时', 'countdown'),
          const Divider(height: 22),
          label('猫咪大小'),
          Slider(
            min: 140,
            max: 300,
            divisions: 8,
            value: draft['size']!.toDouble().clamp(140, 300),
            onChanged: (v) => setState(() => draft['size'] = v.round()),
            activeColor: green,
          ),
          label('拖动可移位，右键可预览动画。', 13, ink, FontWeight.normal),
        ] else ...[
          step('每隔', 'interval', 5, 5, 180),
          step('开始时间', 'start', 15, 0, end - 1),
          step('结束时间', 'end', 15, start + 1, 1440),
          const Divider(height: 22),
          label('重复日期'),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(7, (i) {
              final bit = 1 << i, active = draft['week']! & bit != 0;
              return InkWell(
                onTap: () =>
                    setState(() => draft['week'] = draft['week']! ^ bit),
                child: CircleAvatar(
                  radius: 18,
                  backgroundColor: active ? green : mint,
                  child: label('一二三四五六日'[i], 14, active ? Colors.white : green),
                ),
              );
            }),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 44,
            child: Row(
              children: [
                label('午休暂停'),
                Expanded(
                  child: TextButton(
                    onPressed: lunchTimes,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          label(
                            '${clock(draft['lunchStart']!)} – ${clock(draft['lunchEnd']!)}',
                            14,
                            green,
                          ),
                          const Icon(
                            Icons.chevron_right,
                            size: 16,
                            color: green,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Switch(
                  activeThumbColor: green,
                  value: draft['lunch'] == 1,
                  onChanged: (v) => setState(() => draft['lunch'] = v ? 1 : 0),
                ),
              ],
            ),
          ),
          toggle('提示音', 'sound'),
        ],
        const Spacer(),
        if (error.isNotEmpty) label(error, 12, orange),
        Row(
          children: [
            TextButton(onPressed: () => host(3), child: label('退出程序', 13)),
            const SizedBox(width: 14),
            button('保存设置', () {
              if (error.isNotEmpty) return;
              final timingChanged = [
                'interval',
                'start',
                'end',
                'week',
                'lunch',
                'lunchStart',
                'lunchEnd',
              ].any((k) => draft[k] != p[k]);
              for (final k in [
                'interval',
                'start',
                'end',
                'week',
                'lunch',
                'lunchStart',
                'lunchEnd',
                'sound',
                'pet',
                'top',
                'interactive',
                'countdown',
                'size',
              ]) {
                p[k] = draft[k]!;
              }
              configure();
              if (timingChanged) {
                reset();
              } else {
                widget.db.save(p);
                show(0);
              }
            }, primary: true),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth < 280 || page == 0) return compact();
        return Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
          child: page == 2 && c.maxHeight > 440 ? settings() : panel(),
        );
      },
    ),
  );
}

class Kitty extends CustomPainter {
  final bool alert, sleep;
  Kitty(this.alert, this.sleep);
  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 80);
    final pen = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.7;
    void fill(Path p, Color color) {
      c.drawPath(
        p,
        pen
          ..color = color
          ..style = PaintingStyle.fill,
      );
    }

    void line(Path p) {
      c.drawPath(
        p,
        pen
          ..color = ink
          ..style = PaintingStyle.stroke,
      );
    }

    void dot(double x, double y, double r, Color color) {
      c.drawCircle(
        Offset(x, y),
        r,
        pen
          ..color = color
          ..style = PaintingStyle.fill,
      );
    }

    dot(40, 40, 39, alert ? const Color(0xffffcd98) : mint);
    final head = Path()
      ..moveTo(10, 39)
      ..lineTo(12, 13)
      ..quadraticBezierTo(13, 8, 28, 22)
      ..quadraticBezierTo(40, 19, 52, 22)
      ..quadraticBezierTo(68, 8, 68, 14)
      ..lineTo(70, 39)
      ..cubicTo(80, 79, 0, 79, 10, 39)
      ..close();
    fill(head, const Color(0xfffffaf0));
    c.save();
    c.clipPath(head);
    dot(16, 16, 20, const Color(0xfff5a559));
    dot(65, 15, 16, const Color(0xfff5a559));
    c.restore();
    line(head);
    for (final x in [27.0, 53.0]) {
      if (sleep) {
        line(
          Path()
            ..moveTo(x - 4, 41)
            ..quadraticBezierTo(x, 46, x + 4, 41),
        );
      } else {
        dot(x, 41, 3, ink);
      }
      dot(x < 40 ? 20 : 60, 49, 4, const Color(0xffffba9c));
    }
    line(
      Path()
        ..moveTo(34, 48)
        ..quadraticBezierTo(37, 52, 40, 47)
        ..quadraticBezierTo(43, 52, 46, 48),
    );
    final cup = Path()
      ..moveTo(28, 56)
      ..lineTo(52, 56)
      ..lineTo(49, 73)
      ..lineTo(31, 73)
      ..close();
    fill(cup, const Color(0xff65d2c4));
    line(cup);
    dot(40, 64, 3, Colors.white);
  }

  @override
  bool shouldRepaint(Kitty old) => alert != old.alert || sleep != old.sleep;
}
