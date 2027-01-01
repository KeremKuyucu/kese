import 'package:material_ui/material_ui.dart';

/// The wallet of the app icon (`store/icons/logo.svg`), without its background.
class WalletMark extends StatelessWidget {
  const WalletMark({super.key, required this.width});

  final double width;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(
      width,
      width * _WalletPainter.box.height / _WalletPainter.box.width,
    ),
    painter: const _WalletPainter(),
  );
}

class _WalletPainter extends CustomPainter {
  const _WalletPainter();

  /// The part of the 1024x1024 drawing the wallet covers.
  static const Rect box = Rect.fromLTRB(262, 290, 786, 724);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..scale(size.width / box.width)
      ..translate(-box.left, -box.top);

    Paint gradient(Rect rect, List<Color> colors, Alignment end) => Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: end,
        colors: colors,
      ).createShader(rect);

    RRect rounded(Rect rect, double radius) =>
        RRect.fromRectAndRadius(rect, Radius.circular(radius));

    const card = Rect.fromLTWH(-190, -90, 380, 200);
    canvas
      ..save()
      ..translate(512, 415)
      ..rotate(-7 * 3.14159265 / 180)
      ..drawRRect(
        rounded(card, 44),
        gradient(card, const [
          Color(0xFF4ADE80),
          Color(0xFF10B981),
        ], Alignment.bottomRight),
      )
      ..restore();

    const body = Rect.fromLTWH(262, 384, 500, 340);
    canvas
      ..drawRRect(
        rounded(body, 68),
        gradient(body, const [
          Color(0xFFA5B4FC),
          Color(0xFF6366F1),
        ], const Alignment(0.6, 1)),
      )
      ..drawLine(
        const Offset(318, 434),
        const Offset(650, 434),
        Paint()
          ..color = const Color(0x4DFFFFFF)
          ..strokeWidth = 8
          ..strokeCap = StrokeCap.round,
      )
      ..drawRRect(
        rounded(const Rect.fromLTWH(584, 494, 202, 120), 56),
        Paint()..color = const Color(0xFF181C30),
      );

    final coin = Rect.fromCircle(center: const Offset(646, 554), radius: 30);
    canvas.drawOval(
      coin,
      gradient(coin, const [
        Color(0xFFFDE047),
        Color(0xFFF59E0B),
      ], Alignment.bottomLeft),
    );
  }

  @override
  bool shouldRepaint(_WalletPainter oldDelegate) => false;
}

/// Google's "G", which its sign-in button rules ask for.
class GoogleMark extends StatelessWidget {
  const GoogleMark({super.key, this.size = 20});

  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: const _GooglePainter());
}

class _GooglePainter extends CustomPainter {
  const _GooglePainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 18);

    void fill(Color color, Path path) =>
        canvas.drawPath(path..close(), Paint()..color = color);

    fill(
      const Color(0xFF4285F4),
      Path()
        ..moveTo(17.64, 9.2)
        ..relativeCubicTo(0, -0.637, -0.057, -1.251, -0.164, -1.84)
        ..lineTo(9, 7.36)
        ..relativeLineTo(0, 3.481)
        ..relativeLineTo(4.844, 0)
        ..relativeCubicTo(-0.209, 1.125, -0.843, 2.078, -1.796, 2.717)
        ..relativeLineTo(0, 2.258)
        ..relativeLineTo(2.908, 0)
        ..relativeCubicTo(1.702, -1.567, 2.684, -3.874, 2.684, -6.615),
    );
    fill(
      const Color(0xFF34A853),
      Path()
        ..moveTo(9, 18)
        ..relativeCubicTo(2.43, 0, 4.467, -0.806, 5.956, -2.18)
        ..relativeLineTo(-2.908, -2.259)
        ..relativeCubicTo(-0.806, 0.54, -1.837, 0.86, -3.048, 0.86)
        ..relativeCubicTo(-2.344, 0, -4.328, -1.584, -5.036, -3.711)
        ..lineTo(0.957, 10.71)
        ..relativeLineTo(0, 2.332)
        ..arcToPoint(
          const Offset(9, 18),
          radius: const Radius.circular(8.997),
          clockwise: false,
        ),
    );
    fill(
      const Color(0xFFFBBC05),
      Path()
        ..moveTo(3.964, 10.71)
        ..arcToPoint(
          const Offset(3.682, 9),
          radius: const Radius.circular(5.41),
        )
        ..relativeCubicTo(0, -0.593, 0.102, -1.17, 0.282, -1.71)
        ..lineTo(3.964, 4.958)
        ..lineTo(0.957, 4.958)
        ..arcToPoint(
          const Offset(0, 9),
          radius: const Radius.circular(8.996),
          clockwise: false,
        )
        ..relativeCubicTo(0, 1.452, 0.348, 2.827, 0.957, 4.042),
    );
    fill(
      const Color(0xFFEA4335),
      Path()
        ..moveTo(9, 3.58)
        ..relativeCubicTo(1.321, 0, 2.508, 0.454, 3.44, 1.345)
        ..relativeLineTo(2.582, -2.58)
        ..cubicTo(13.463, 0.891, 11.426, 0, 9, 0)
        ..arcToPoint(
          const Offset(0.957, 4.958),
          radius: const Radius.circular(8.997),
          clockwise: false,
        )
        ..lineTo(3.964, 7.29)
        ..cubicTo(4.672, 5.163, 6.656, 3.58, 9, 3.58),
    );
  }

  @override
  bool shouldRepaint(_GooglePainter oldDelegate) => false;
}
