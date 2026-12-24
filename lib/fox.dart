import 'package:flutter/material.dart';
import 'dart:math' as math;

class Fox extends CustomPainter {
  const Fox();
  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 150, size.height / 130);
    const orange = Color(0xffe77942),
        cream = Color(0xfffff6dc),
        ink = Color(0xff452e31);
    void oval(double x, double y, double w, double h, Color color) =>
        c.drawOval(
          Rect.fromCenter(center: Offset(x, y), width: w, height: h),
          Paint()..color = color,
        );
    void fill(Path p, Color color) => c.drawPath(p, Paint()..color = color);
    for (final point in [
      const Offset(15, 59),
      const Offset(114, 12),
      const Offset(137, 53),
    ]) {
      c.save();
      c.translate(point.dx, point.dy);
      fill(
        Path()
          ..moveTo(0, -8)
          ..quadraticBezierTo(1, -1, 6, 0)
          ..quadraticBezierTo(1, 1, 0, 8)
          ..quadraticBezierTo(-1, 1, -6, 0)
          ..quadraticBezierTo(-1, -1, 0, -8),
        Colors.white,
      );
      c.restore();
    }
    oval(77, 119, 119, 13, const Color(0x18a44e20));
    oval(88, 93, 94, 58, orange);
    c.save();
    c.translate(66, 65);
    c.rotate(-.12);
    for (final sign in [-1.0, 1.0]) {
      c.save();
      c.scale(sign, 1);
      fill(
        Path()
          ..moveTo(10, -23)
          ..quadraticBezierTo(38, -59, 42, -46)
          ..quadraticBezierTo(49, -22, 40, 4),
        orange,
      );
      fill(
        Path()
          ..moveTo(22, -21)
          ..lineTo(37, -38)
          ..lineTo(36, -10),
        ink,
      );
      c.restore();
    }
    oval(0, 0, 97, 69, orange);
    for (final sign in [-1.0, 1.0]) {
      c.save();
      c.scale(sign, 1);
      fill(
        Path()
          ..moveTo(0, 16)
          ..quadraticBezierTo(23, -10, 52, 5)
          ..quadraticBezierTo(42, 33, 0, 36),
        cream,
      );
      c.drawArc(
        const Rect.fromLTWH(12, -5, 13, 12),
        .2,
        math.pi - .4,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..color = ink,
      );
      oval(30, 11, 10, 5, const Color(0xfff5aa84));
      c.restore();
    }
    oval(0, 15, 10, 7, ink);
    c.restore();
    fill(
      Path()
        ..moveTo(136, 82)
        ..cubicTo(153, 129, 75, 137, 19, 101)
        ..cubicTo(70, 112, 83, 56, 136, 82),
      const Color(0xffc65330),
    );
    fill(
      Path()
        ..moveTo(19, 101)
        ..quadraticBezierTo(45, 105, 66, 91)
        ..lineTo(62, 101)
        ..lineTo(76, 99)
        ..lineTo(66, 108)
        ..lineTo(77, 116)
        ..quadraticBezierTo(45, 117, 19, 101),
      cream,
    );
  }

  @override
  bool shouldRepaint(Fox oldDelegate) => false;
}
