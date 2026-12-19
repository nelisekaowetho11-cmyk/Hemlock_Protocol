
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const Color navy = Color(0xFF050E20);
  static const Color panel = Color(0xFF092B5C);
  static const Color blue = Color(0xFF087BFF);
  static const Color cyan = Color(0xFF00C8FF);
  static const Color muted = Color(0xFF9BB5D8);

  Future<void> _contactOwner() async {
    final uri = Uri.parse('https://wa.me/27728582891');

    try {
      final opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (!opened && mounted) {
        _message('Could not open WhatsApp.');
      }
    } catch (_) {
      if (mounted) _message('Could not open WhatsApp.');
    }
  }

  void _message(String value) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(value),
        backgroundColor: panel,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _crown({double size = 48}) {
    return SizedBox(
      width: size,
      height: size * 0.72,
      child: CustomPaint(
        painter: _CrownPainter(),
      ),
    );
  }

  Widget _connectionButton(double size) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: cyan,
                width: 2.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: cyan.withValues(alpha: 0.32),
                  blurRadius: 35,
                  spreadRadius: 5,
                ),
                BoxShadow(
                  color: blue.withValues(alpha: 0.28),
                  blurRadius: 65,
                  spreadRadius: 12,
                ),
              ],
            ),
          ),
          Container(
            width: size * 0.92,
            height: size * 0.92,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: cyan.withValues(alpha: 0.65),
                width: 1.5,
              ),
            ),
          ),
          Container(
            width: size * 0.84,
            height: size * 0.84,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const RadialGradient(
                colors: [
                  Color(0xFF164E91),
                  Color(0xFF0A2852),
                  Color(0xFF06152E),
                ],
              ),
              border: Border.all(
                color: blue.withValues(alpha: 0.75),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: blue.withValues(alpha: 0.3),
                  blurRadius: 30,
                  spreadRadius: 3,
                ),
              ],
            ),
          ),
          Text(
            'P',
            style: TextStyle(
              color: Colors.white,
              fontSize: size * 0.49,
              height: 1,
              fontWeight: FontWeight.w900,
              shadows: [
                Shadow(
                  color: cyan.withValues(alpha: 0.8),
                  blurRadius: 24,
                ),
                Shadow(
                  color: blue.withValues(alpha: 0.9),
                  blurRadius: 35,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _stat({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            color: cyan,
            size: 25,
          ),
          const SizedBox(height: 8),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: muted,
              fontSize: 10,
            ),
          ),
          const SizedBox(height: 7),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statisticsCard() {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: 18,
      ),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF103F7C),
            Color(0xFF071C40),
            Color(0xFF0B3266),
          ],
        ),
        borderRadius: BorderRadius.circular(19),
        border: Border.all(
          color: cyan.withValues(alpha: 0.55),
        ),
        boxShadow: [
          BoxShadow(
            color: blue.withValues(alpha: 0.2),
            blurRadius: 20,
          ),
        ],
      ),
      child: Row(
        children: [
          _stat(
            icon: Icons.speed_rounded,
            label: 'Ping',
            value: '-- ms',
          ),
          _stat(
            icon: Icons.access_alarm_rounded,
            label: 'Connection time',
            value: '00:00',
          ),
          _stat(
            icon: Icons.arrow_downward_rounded,
            label: 'Download',
            value: '0 KB/s',
          ),
          _stat(
            icon: Icons.arrow_upward_rounded,
            label: 'Upload',
            value: '0 KB/s',
          ),
        ],
      ),
    );
  }

  Widget _shortcut({
    required IconData icon,
    required String title,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: BoxDecoration(
          color: const Color(0xFF0A2C60),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: cyan.withValues(alpha: 0.4),
          ),
        ),
        child: Column(
          children: [
            Icon(
              icon,
              color: cyan,
              size: 27,
            ),
            const SizedBox(height: 6),
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _shortcuts() {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF123D78),
            Color(0xFF071A3B),
          ],
        ),
        borderRadius: BorderRadius.circular(19),
        border: Border.all(
          color: blue.withValues(alpha: 0.65),
        ),
        boxShadow: [
          BoxShadow(
            color: blue.withValues(alpha: 0.2),
            blurRadius: 20,
          ),
        ],
      ),
      child: Row(
        children: [
          _shortcut(
            icon: Icons.home_work_rounded,
            title: 'Servers',
          ),
          const SizedBox(width: 9),
          _shortcut(
            icon: Icons.settings_rounded,
            title: 'Configs',
          ),
        ],
      ),
    );
  }

  Widget _whatsappButton() {
    return OutlinedButton(
      onPressed: _contactOwner,
      style: OutlinedButton.styleFrom(
        backgroundColor: const Color(0xFF103B70),
        foregroundColor: Colors.white,
        side: BorderSide(
          color: cyan.withValues(alpha: 0.75),
          width: 1.3,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: 21,
          vertical: 11,
        ),
        shape: const StadiumBorder(),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: const BoxDecoration(
              color: Color(0xFF16CE70),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.chat_rounded,
              color: Colors.white,
              size: 15,
            ),
          ),
          const SizedBox(width: 9),
          const Text(
            'Whatsapp',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final circleSize = (width * 0.65).clamp(220.0, 270.0);

    return Scaffold(
      backgroundColor: navy,
      body: Stack(
        children: [
          const Positioned.fill(
            child: CustomPaint(
              painter: _WaveBackgroundPainter(),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return ListView(
                  padding: const EdgeInsets.fromLTRB(
                    19,
                    13,
                    19,
                    24,
                  ),
                  children: [
                    Center(child: _crown(size: 48)),
                    const SizedBox(height: 8),
                    const Center(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: 'PrimeNet ',
                              style: TextStyle(
                                color: Colors.white,
                              ),
                            ),
                            TextSpan(
                              text: 'VPN',
                              style: TextStyle(
                                color: cyan,
                              ),
                            ),
                          ],
                        ),
                        style: TextStyle(
                          fontSize: 29,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 7),
                    const Center(
                      child: Text(
                        'Contact the owner',
                        style: TextStyle(
                          color: cyan,
                          fontSize: 11,
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Center(child: _whatsappButton()),
                    SizedBox(
                      height: width < 380 ? 38 : 48,
                    ),
                    Center(
                      child: _connectionButton(circleSize),
                    ),
                    const SizedBox(height: 24),
                    const Center(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.circle,
                            color: Colors.redAccent,
                            size: 14,
                          ),
                          SizedBox(width: 9),
                          Text(
                            'Disconnected',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 23,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 9),
                    const Center(
                      child: Text(
                        'VPN connection status',
                        style: TextStyle(
                          color: muted,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const SizedBox(height: 25),
                    _statisticsCard(),
                    const SizedBox(height: 19),
                    _shortcuts(),
                    const SizedBox(height: 22),
                    const Center(
                      child: Text(
                        'Created by Neliseka Mdunge',
                        style: TextStyle(
                          color: cyan,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CrownPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..shader = const LinearGradient(
        colors: [
          Color(0xFFFFE66D),
          Color(0xFFFFB900),
          Color(0xFFD58A00),
        ],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(
        Rect.fromLTWH(0, 0, size.width, size.height),
      );

    final path = Path()
      ..moveTo(size.width * 0.13, size.height * 0.28)
      ..lineTo(size.width * 0.36, size.height * 0.53)
      ..lineTo(size.width * 0.50, size.height * 0.08)
      ..lineTo(size.width * 0.65, size.height * 0.53)
      ..lineTo(size.width * 0.88, size.height * 0.28)
      ..lineTo(size.width * 0.79, size.height * 0.88)
      ..lineTo(size.width * 0.21, size.height * 0.88)
      ..close();

    canvas.drawPath(path, paint);

    final band = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        size.width * 0.18,
        size.height * 0.75,
        size.width * 0.64,
        size.height * 0.12,
      ),
      const Radius.circular(3),
    );

    canvas.drawRRect(band, paint);

    final dotPaint = Paint()
      ..color = const Color(0xFFFFE66D);

    for (final point in [
      Offset(size.width * 0.13, size.height * 0.25),
      Offset(size.width * 0.50, size.height * 0.06),
      Offset(size.width * 0.88, size.height * 0.25),
    ]) {
      canvas.drawCircle(point, size.width * 0.055, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _WaveBackgroundPainter extends CustomPainter {
  const _WaveBackgroundPainter();

  static const Color cyan = Color(0xFF00C8FF);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    final backgroundPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFF06152F),
          Color(0xFF020A19),
          Color(0xFF061B3B),
          Color(0xFF020918),
        ],
      ).createShader(rect);

    canvas.drawRect(rect, backgroundPaint);

    final glowPaint = Paint()
      ..color = const Color(0xFF087BFF).withValues(alpha: 0.12)
      ..maskFilter = const MaskFilter.blur(
        BlurStyle.normal,
        65,
      );

    canvas.drawCircle(
      Offset(size.width * 0.9, size.height * 0.35),
      size.width * 0.42,
      glowPaint,
    );

    canvas.drawCircle(
      Offset(size.width * 0.1, size.height * 0.75),
      size.width * 0.38,
      glowPaint,
    );

    final wavePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.1
      ..shader = const LinearGradient(
        colors: [
          Color(0x000078FF),
          Color(0xFF006EFF),
          Color(0xFF00C8FF),
          Color(0xFF087BFF),
          Color(0x000078FF),
        ],
      ).createShader(rect);

    final wavePaintThin = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0xFF087BFF).withValues(alpha: 0.32);

    final first = Path()
      ..moveTo(-size.width * 0.2, size.height * 0.31)
      ..cubicTo(
        size.width * 0.25,
        size.height * 0.19,
        size.width * 0.43,
        size.height * 0.48,
        size.width * 1.15,
        size.height * 0.25,
      );

    final second = Path()
      ..moveTo(-size.width * 0.2, size.height * 0.76)
      ..cubicTo(
        size.width * 0.3,
        size.height * 0.62,
        size.width * 0.55,
        size.height * 0.95,
        size.width * 1.2,
        size.height * 0.72,
      );

    final third = Path()
      ..moveTo(-size.width * 0.15, size.height * 0.91)
      ..cubicTo(
        size.width * 0.28,
        size.height * 0.77,
        size.width * 0.7,
        size.height * 1.08,
        size.width * 1.2,
        size.height * 0.86,
      );

    canvas.drawPath(first, wavePaint);
    canvas.drawPath(second, wavePaint);
    canvas.drawPath(third, wavePaintThin);

    final glowWave = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..color = cyan.withValues(alpha: 0.08)
      ..maskFilter = const MaskFilter.blur(
        BlurStyle.normal,
        13,
      );

    canvas.drawPath(first, glowWave);
    canvas.drawPath(second, glowWave);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
