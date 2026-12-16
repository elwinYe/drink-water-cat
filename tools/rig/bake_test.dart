import 'dart:math';
import 'dart:typed_data';
import 'dart:io';
import 'package:rive/src/runtime_artboard.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rive/src/rive_core/bones/root_bone.dart';
import 'package:rive/src/rive_core/bones/bone.dart';

// Offline FK needs no drawing surface, Yoga layout, audio or artboard scheduler.
// calculateWorldTransform explicitly evaluates each parent chain in order.
class RigContext implements RuntimeArtboard {
  int serial = 0;
  @override
  bool markDependenciesDirty(covariant dynamic object) => false;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
  RootBone root(String name) => RootBone()
    ..context = this
    ..id = ++serial
    ..name = name;
  Bone joint(Bone parent, String name) => Bone()
    ..context = this
    ..id = ++serial
    ..parent = parent
    ..name = name;
}

double ease(double x) {
  x = x.clamp(0, 1);
  return x * x * (3 - 2 * x);
}

double mix(double a, double b, double t) => a + (b - a) * t;

class Rig {
  final ctx = RigContext();
  late final back = ctx.root('pelvis');
  late final neck = ctx.joint(back, 'shoulder');
  late final head = ctx.joint(neck, 'skull');
  late final tail = ctx.root('tail');
  late final legs = List.generate(4, (i) => ctx.root('leg$i'));
  late final feet = List.generate(4, (i) => ctx.joint(legs[i], 'paw$i'));
  List<double> sample(int clip, double t) {
    double gate(double a, double b) => ease((t - a) / (b - a));
    double pulse(double a, double b, double c, double d) =>
        gate(a, b) * (1 - gate(c, d));
    double up = 0,
        stand = 0,
        stretch = 0,
        yawn = 0,
        look = 0,
        blink = 0,
        wash = 0,
        rub = 0,
        lick = 0,
        dip = 0,
        walk = 0,
        lap = 0;
    double breath = sin(t * 2 * pi / 3.2);
    if (clip == 1 || clip == 4) {
      up = gate(.04, .57);
      stretch = pulse(.33, .92, 1.24, 1.93);
      yawn = pulse(.45, .83, 1.1, 1.55);
      stand = gate(1.32, 2.03);
      blink = gate(1.17, 1.85);
    }
    if (clip == 1) {
      look = gate(2.12, 2.9);
    }
    if (clip == 2) {
      up = stand = look = blink = 1;
      for (final a in [.7, 8.25, 12.87, 17.12]) {
        blink -= pulse(a, a + .17, a + .31, a + .54);
      }
      wash = pulse(1.92, 2.49, 4.59, 5.2);
      blink *= 1 - pulse(2.17, 2.46, 4.75, 5.21);
      for (final a in [2.32, 3.47]) {
        rub += pulse(a + .34, a + .66, a + .85, a + 1.1);
        lick += pulse(a - .06, a + .12, a + .21, a + .36);
      }
    }
    if (clip == 3) {
      look = 1 - gate(0, .54);
      stand = 1 - gate(.03, .61);
      up = 1 - gate(.28, 1);
      blink = 1 - gate(.06, .57);
    }
    if (clip == 4) {
      walk = pulse(1.59, 2.73, 17.85, 19.04);
      dip = pulse(2.14, 2.8, 17.8, 18.31);
      blink *= 1 - dip;
      stand *= 1 - gate(18.71, 19.39);
      up *= 1 - gate(19, 19.6);
      blink *= 1 - gate(18.7, 19.19);
      if (t >= 2.8 && t < 17.8) {
        double phase = (t - 2.8) % 3;
        lap =
            pow(sin(phase * 2.65 * pi), 2).toDouble() *
            (1 - ease((phase - 2.49) / .19));
      }
    }
    final stride = walk * 37;
    final hipX = 45 + stride + look * 6;
    final hipY = 100 - 15 * stand - 16 * stretch + look * 16 + breath * 1.35;
    final shoulderX = 85 + stride + stretch * 5 - look * 3;
    final shoulderY =
        104 - 20 * stand - 8 * up + 17 * dip - 2 * stretch + breath * .85;
    final hx =
        100 + stride + stretch * 4 - look * 15 + dip * 23 + wash * 3 + rub * 3;
    final hy =
        102 -
        up * 21 +
        stretch * 3 -
        stand * 12 +
        dip * 17.9 +
        lap * 1.15 +
        wash * 6 -
        rub * 6 +
        breath * .75;
    final ang =
        .06 -
        .18 * yawn -
        .08 * up +
        .19 * dip +
        .11 * wash -
        .25 * rub +
        .035 * sin(3 * t) * look;
    final spine = atan2(shoulderY - hipY, shoulderX - hipX);
    final tilt = atan2(hy - shoulderY, hx - shoulderX);
    back
      ..x = hipX
      ..y = hipY
      ..length = dist(shoulderX - hipX, shoulderY - hipY)
      ..rotation = spine;
    neck
      ..length = dist(hx - shoulderX, hy - shoulderY)
      ..rotation = tilt - spine;
    head
      ..rotation = ang - tilt
      ..length = 0;
    head.calculateWorldTransform();
    tail
      ..x = hipX - 9
      ..y = hipY + 4
      ..length = 32
      ..rotation = 2.21 + .6 * stand - .35 * look + .14 * sin(t * 2.35);
    tail.calculateWorldTransform();
    final out = <double>[];
    void emit(Bone b) {
      final m = b.worldTransform;
      out.addAll([m[4], m[5], atan2(m[1], m[0])]);
    }

    emit(back);
    emit(neck);
    emit(head);
    emit(tail);
    for (int i = 0; i < 4; i++) {
      final fore = i >= 2, near = i.isOdd;
      final origin = fore ? neck.worldTransform : back.worldTransform;
      final x = origin[4] + (near ? -1 : 12), y = origin[5] + 6;
      final start = 1.56 + [.16, .45, .38, .0][i];
      final step = clip != 4
          ? 0.0
          : pulse(
              start,
              start + .66,
              17.86 + 2.02 - start,
              18.52 + 2.02 - start,
            );
      double px =
          (fore ? (near ? 89.0 : 112.0) : (near ? 41.0 : 61.0)) + step * 37;
      px += fore ? stretch * 13 - stand * 6 - look * 11 : look * 5;
      double py = (near ? 132.0 : 129.0) - sin(step * pi) * 9;
      if (i == 3) {
        px = mix(px, hx + 10 + rub * 13, wash);
        py = mix(py, hy + 31 - 19 * rub, wash);
      }
      // Two-link IK with a planted paw target. Opposite elbows and hocks.
      final gap = dist(px - x, py - y).clamp(.001, 90.0);
      final len = gap * (i == 3 && wash > .01 ? .515 : .508);
      final bend = acos((gap / (2 * len)).clamp(0, 1)) * (fore ? 1 : -1);
      final bearing = atan2(py - y, px - x);
      legs[i]
        ..x = x
        ..y = y
        ..rotation = bearing + bend
        ..length = len;
      feet[i]
        ..rotation = -2 * bend
        ..length = len;
      feet[i].calculateWorldTransform();
      final end = feet[i].tipWorldTranslation;
      out.addAll([
        x,
        y,
        feet[i].worldTransform[4],
        feet[i].worldTransform[5],
        end.x,
        end.y,
      ]);
    }
    out.addAll([blink, yawn, lick, lap, wash, breath, dip, stand, look]);
    return out;
  }

  double dist(double x, double y) => sqrt(x * x + y * y);
}

void main() {
  test('Bake Rive FK at 60 Hz', () {
    final rig = Rig();
    final buf = BytesBuilder();
    for (final duration in [3.2, 2.92, 19.7, 1.0, 19.6].asMap().entries) {
      final frames = (duration.value * 60).round();
      final data = Float32List((frames + 1) * 45);
      for (int i = 0; i <= frames; i++) {
        final s = rig.sample(duration.key, i * duration.value / frames);
        if (s.length != 45 || !s.every((x) => x.isFinite))
          fail('invalid bone transform');
        data.setAll(i * 45, s);
      }
      buf.add(data.buffer.asUint8List());
    }
    File('../../art/kitten.motion').writeAsBytesSync(buf.takeBytes());
  });
}
