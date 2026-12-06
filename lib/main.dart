
import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const SniperApp());
}

class SniperApp extends StatelessWidget {
  const SniperApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      home: const ScopePage(),
    );
  }
}

class ScopePage extends StatefulWidget {
  const ScopePage({super.key});

  @override
  State<ScopePage> createState() => _ScopePageState();
}

class _ScopePageState extends State<ScopePage> with WidgetsBindingObserver {
  CameraController? _controller;
  final AudioPlayer _player = AudioPlayer();
  bool _scopeOn = true;
  bool _firing = false;
  bool _recoil = false;
  int _shots = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _player.setPlayerMode(PlayerMode.lowLatency);
    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) {
        setState(() => _error = 'لا توجد كاميرا في الجهاز');
        return;
      }
      final back = cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cams.first,
      );
      final c = CameraController(
        back,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await c.initialize();
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() {
        _controller = c;
        _error = null;
      });
    } on CameraException {
      if (mounted) setState(() => _error = 'اسمح للتطبيق باستخدام الكاميرا');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) {
      final c = _controller;
      _controller = null;
      c?.dispose();
      if (mounted) setState(() {});
    } else if (state == AppLifecycleState.resumed && _controller == null) {
      _initCamera();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    _player.dispose();
    super.dispose();
  }

  Future<void> _fire() async {
    if (_firing) return;
    _firing = true;
    setState(() {
      _shots++;
      _recoil = true;
    });
    HapticFeedback.heavyImpact();
    await _player.stop();
    unawaited(_player.play(AssetSource('shot.mp3')));
    final c = _controller;
    if (c != null && c.value.isInitialized) {
      try {
        await c.setFlashMode(FlashMode.torch);
        await Future.delayed(const Duration(milliseconds: 80));
        await c.setFlashMode(FlashMode.off);
      } catch (_) {}
    }
    await Future.delayed(const Duration(milliseconds: 100));
    if (mounted) setState(() => _recoil = false);
    _firing = false;
  }

  Widget _preview() {
    final c = _controller;
    if (c == null || !c.value.isInitialized) {
      return Center(
        child: _error == null
            ? const CircularProgressIndicator()
            : Text(_error!, textDirection: TextDirection.rtl),
      );
    }
    final size = c.value.previewSize!;
    return SizedBox.expand(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: size.height,
          height: size.width,
          child: CameraPreview(c),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          AnimatedScale(
            scale: _recoil ? 1.04 : 1.0,
            duration: const Duration(milliseconds: 80),
            child: Stack(
              children: [
                Positioned.fill(child: _preview()),
                if (_scopeOn)
                  const Positioned.fill(child: CustomPaint(painter: ScopePainter())),
              ],
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  'الطلقات: $_shots',
                  textDirection: TextDirection.rtl,
                  style: const TextStyle(fontSize: 16),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 24, left: 20, right: 20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Switch(
                          value: _scopeOn,
                          onChanged: (v) => setState(() => _scopeOn = v),
                        ),
                        const Text('العدسة', textDirection: TextDirection.rtl),
                      ],
                    ),
                    GestureDetector(
                      onTap: _fire,
                      child: Container(
                        width: 84,
                        height: 84,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white24,
                          border: Border.all(color: Colors.white, width: 4),
                        ),
                        child: const Center(
                          child: SizedBox(
                            width: 22,
                            height: 52,
                            child: CustomPaint(painter: BulletPainter()),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ScopePainter extends CustomPainter {
  const ScopePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final r = (size.shortestSide * 0.45);
    final k = r / 150;

    final mask = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addOval(Rect.fromCircle(center: center, radius: r));
    canvas.drawPath(mask, Paint()..color = Colors.black);

    canvas.drawCircle(
      center,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6 * k
        ..color = const Color(0xFF1A1A1A),
    );

    final thick = Paint()
      ..color = Colors.black
      ..strokeWidth = 5 * k;
    final thin = Paint()
      ..color = Colors.black
      ..strokeWidth = 1.2;

    Offset o(double dx, double dy) => center + Offset(dx * k, dy * k);

    canvas.drawLine(o(-150, 0), o(-50, 0), thick);
    canvas.drawLine(o(50, 0), o(150, 0), thick);
    canvas.drawLine(o(0, -150), o(0, -50), thick);
    canvas.drawLine(o(0, 50), o(0, 150), thick);
    canvas.drawLine(o(-50, 0), o(50, 0), thin);
    canvas.drawLine(o(0, -50), o(0, 50), thin);

    final dot = Paint()..color = Colors.black;
    for (final d in [-35.0, -18.0, 18.0, 35.0]) {
      canvas.drawCircle(o(d, 0), 2.5 * k, dot);
      canvas.drawCircle(o(0, d), 2.5 * k, dot);
    }
    canvas.drawCircle(center, 3 * k, Paint()..color = const Color(0xFFD62828));
  }

  @override
  bool shouldRepaint(covariant ScopePainter oldDelegate) => false;
}

class BulletPainter extends CustomPainter {
  const BulletPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final tip = Path()
      ..moveTo(0, h * 0.38)
      ..quadraticBezierTo(0, h * 0.08, w / 2, 0)
      ..quadraticBezierTo(w, h * 0.08, w, h * 0.38)
      ..close();
    canvas.drawPath(tip, Paint()..color = const Color(0xFFB87333));
    canvas.drawRect(
      Rect.fromLTWH(0, h * 0.38, w, h * 0.50),
      Paint()..color = const Color(0xFFE0B040),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, h * 0.88, w, h * 0.12),
      Paint()..color = const Color(0xFF8A6A1F),
    );
  }

  @override
  bool shouldRepaint(covariant BulletPainter oldDelegate) => false;
}
