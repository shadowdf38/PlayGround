import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const A5damliApp());
}

class A5damliApp extends StatelessWidget {
  const A5damliApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'A5damli',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFFF5B45)),
        scaffoldBackgroundColor: const Color(0xFF10172A),
        fontFamily: null,
      ),
      home: const Directionality(textDirection: TextDirection.rtl, child: GameScreen()),
    );
  }
}

class FallingOrb {
  double x;
  double y;
  double size;
  double speed;
  final Color color;
  final bool good;
  final int points;

  FallingOrb({
    required this.x,
    required this.y,
    required this.size,
    required this.speed,
    required this.color,
    required this.good,
    required this.points,
  });
}

class GameScreen extends StatefulWidget {
  const GameScreen({super.key});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with TickerProviderStateMixin {
  static const double basketWidth = 92;
  static const double basketHeight = 44;

  late AnimationController _ticker;
  final math.Random _random = math.Random();
  final List<FallingOrb> _orbs = [];

  double _basketX = 0.5;
  int _score = 0;
  int _lives = 3;
  int _combo = 0;
  int _bestCombo = 0;
  int _catchCount = 0;
  bool _playing = false;
  bool _paused = false;
  bool _gameOver = false;
  double _spawnTimer = 0;
  double _elapsed = 0;
  double _lastFrame = 0;
  String _flash = '';
  Color _flashColor = Colors.white;

  @override
  void initState() {
    super.initState();
    _ticker = AnimationController(vsync: this, duration: const Duration(days: 1))
      ..addListener(_update)
      ..forward();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _startGame() {
    setState(() {
      _orbs.clear();
      _score = 0;
      _lives = 3;
      _combo = 0;
      _bestCombo = 0;
      _catchCount = 0;
      _elapsed = 0;
      _spawnTimer = 0;
      _basketX = 0.5;
      _playing = true;
      _paused = false;
      _gameOver = false;
      _flash = '';
    });
  }

  void _togglePause() {
    if (!_playing) return;
    setState(() => _paused = !_paused);
  }

  void _update() {
    if (!_playing || _paused || _gameOver) {
      _lastFrame = _ticker.value * 86400000;
      return;
    }

    final now = _ticker.value * 86400000;
    final dt = _lastFrame == 0 ? 0.016 : ((now - _lastFrame) / 1000).clamp(0.0, 0.04);
    _lastFrame = now;
    _elapsed += dt;

    _spawnTimer -= dt;
    if (_spawnTimer <= 0) {
      _spawnOrb();
      final difficulty = (_elapsed / 30).clamp(0.0, 1.0);
      _spawnTimer = 0.72 - difficulty * 0.32 + _random.nextDouble() * 0.24;
    }

    final difficulty = (_elapsed / 30).clamp(0.0, 1.5);
    bool changed = false;
    for (final orb in List<FallingOrb>.from(_orbs)) {
      orb.y += (0.20 + difficulty * 0.08 + orb.speed) * dt;

      final basketLeft = _basketX - basketWidth / 900;
      final basketRight = _basketX + basketWidth / 900;
      final caught = orb.y > 0.78 && orb.y < 0.88 && orb.x > basketLeft && orb.x < basketRight;

      if (caught) {
        _orbs.remove(orb);
        if (orb.good) {
          _combo++;
          _bestCombo = math.max(_bestCombo, _combo);
          _catchCount++;
          final bonus = (_combo ~/ 5) * 2;
          _score += orb.points + bonus;
          _flash = '+${orb.points + bonus}  كومبو $_combo×';
          _flashColor = const Color(0xFF57E389);
        } else {
          _combo = 0;
          _lives--;
          _flash = 'خدعة! خسرت حياة';
          _flashColor = const Color(0xFFFF5B45);
        }
        changed = true;
      } else if (orb.y > 1.02) {
        _orbs.remove(orb);
        if (orb.good) {
          _combo = 0;
          _lives--;
          _flash = 'فاتك الكنز';
          _flashColor = const Color(0xFFFFD166);
        }
        changed = true;
      }
    }

    if (_lives <= 0) {
      _lives = 0;
      _playing = false;
      _gameOver = true;
    }

    if (changed || _orbs.isNotEmpty) setState(() {});
  }

  void _spawnOrb() {
    final isBad = _random.nextDouble() < (_elapsed > 18 ? 0.28 : 0.18);
    final size = 34.0 + _random.nextDouble() * 12;
    _orbs.add(FallingOrb(
      x: 0.08 + _random.nextDouble() * 0.84,
      y: -0.08,
      size: size,
      speed: _random.nextDouble() * 0.08,
      color: isBad ? const Color(0xFFFF5B45) : (_random.nextBool() ? const Color(0xFFFFD166) : const Color(0xFF57E389)),
      good: !isBad,
      points: isBad ? 0 : (_random.nextDouble() < 0.12 ? 25 : 10),
    ));
  }

  void _moveBasket(DragUpdateDetails details, BoxConstraints constraints) {
    if (!_playing || _paused) return;
    setState(() {
      _basketX = (details.localPosition.dx / constraints.maxWidth).clamp(0.07, 0.93);
    });
  }

  String get _rank {
    if (_score >= 500) return 'أسطورة';
    if (_score >= 260) return 'محترف';
    if (_score >= 120) return 'مميز';
    return 'مبتدئ';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF10172A),
      body: SafeArea(
        child: LayoutBuilder(builder: (context, constraints) {
          return GestureDetector(
            onPanUpdate: (d) => _moveBasket(d, constraints),
            onTapDown: (d) {
              if (!_playing || _paused) return;
              setState(() => _basketX = (d.localPosition.dx / constraints.maxWidth).clamp(0.07, 0.93));
            },
            child: Stack(
              children: [
                Positioned.fill(child: CustomPaint(painter: _GridPainter(_elapsed))),
                Column(
                  children: [
                    _buildHeader(),
                    Expanded(
                      child: Stack(
                        children: [
                          ..._orbs.map((orb) => Positioned(
                                left: orb.x * constraints.maxWidth - orb.size / 2,
                                top: orb.y * constraints.maxHeight,
                                child: _buildOrb(orb),
                              )),
                          Positioned(
                            left: _basketX * constraints.maxWidth - basketWidth / 2,
                            bottom: 22,
                            child: _buildBasket(),
                          ),
                          if (_flash.isNotEmpty)
                            Positioned(
                              top: constraints.maxHeight * 0.25,
                              left: 0,
                              right: 0,
                              child: Center(child: AnimatedDefaultTextStyle(
                                duration: const Duration(milliseconds: 180),
                                style: TextStyle(color: _flashColor, fontSize: 20, fontWeight: FontWeight.w900, shadows: const [Shadow(blurRadius: 8, color: Colors.black)]),
                                child: Text(_flash),
                              )),
                            ),
                          if (_playing && _paused) _buildPauseOverlay(),
                          if (!_playing && !_gameOver) _buildStartOverlay(),
                          if (_gameOver) _buildGameOverOverlay(),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        }),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      height: 78,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        gradient: LinearGradient(colors: [Color(0xFF18243D), Color(0xFF10172A)]),
        border: Border(bottom: BorderSide(color: Color(0x22FFFFFF))),
      ),
      child: Row(
        children: [
          Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('A5DAMLI', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: 1.4)),
            Text('$_catchCount كنوز  •  رتبة $_rank', style: const TextStyle(color: Color(0xFF9DACCC), fontSize: 11)),
          ]),
          const Spacer(),
          _stat('النقاط', '$_score', const Color(0xFFFFD166)),
          const SizedBox(width: 12),
          Row(children: List.generate(3, (i) => Padding(padding: const EdgeInsets.only(left: 3), child: Icon(Icons.favorite, size: 18, color: i < _lives ? const Color(0xFFFF5B45) : const Color(0xFF3A4358))))),
          const SizedBox(width: 8),
          IconButton(onPressed: _togglePause, icon: Icon(_paused ? Icons.play_arrow_rounded : Icons.pause_rounded, color: Colors.white)),
        ],
      ),
    );
  }

  Widget _stat(String label, String value, Color color) {
    return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Text(label, style: const TextStyle(color: Color(0xFF9DACCC), fontSize: 10)),
      Text(value, style: TextStyle(color: color, fontSize: 17, fontWeight: FontWeight.w900)),
    ]);
  }

  Widget _buildOrb(FallingOrb orb) {
    return Container(
      width: orb.size,
      height: orb.size,
      decoration: BoxDecoration(
        color: orb.color,
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: orb.color.withOpacity(.65), blurRadius: 14, spreadRadius: 1)],
        gradient: RadialGradient(colors: [Colors.white.withOpacity(.95), orb.color, orb.color.withOpacity(.75)], stops: const [0.05, 0.35, 1]),
      ),
      child: Icon(orb.good ? Icons.auto_awesome_rounded : Icons.bolt_rounded, color: orb.good ? const Color(0xFF714F00) : Colors.white, size: orb.size * .44),
    );
  }

  Widget _buildBasket() {
    return Container(
      width: basketWidth,
      height: basketHeight,
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(14), bottom: Radius.circular(24)),
        gradient: const LinearGradient(colors: [Color(0xFF57E389), Color(0xFF20A76A)]),
        border: Border.all(color: Colors.white.withOpacity(.65), width: 2),
        boxShadow: const [BoxShadow(color: Color(0x6657E389), blurRadius: 18, offset: Offset(0, 6))],
      ),
      child: const Icon(Icons.shield_moon_rounded, color: Colors.white, size: 28),
    );
  }

  Widget _buildStartOverlay() {
    return Center(child: Container(
      width: 300,
      margin: const EdgeInsets.symmetric(horizontal: 24),
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      decoration: BoxDecoration(color: const Color(0xE918243D), borderRadius: BorderRadius.circular(28), border: Border.all(color: const Color(0x33FFFFFF)), boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 30)]),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 74, height: 74, decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [Color(0xFFFFD166), Color(0xFFFF8A65)])), child: const Icon(Icons.auto_awesome, size: 42, color: Color(0xFF10172A))),
        const SizedBox(height: 16),
        const Text('جمّع الكنوز', style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        const Text('حرّك الدرع باللمس أو السحب. تجنب النيازك الحمراء!', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFFBAC6DE), height: 1.5)),
        const SizedBox(height: 20),
        SizedBox(width: double.infinity, child: FilledButton(onPressed: _startGame, style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFF5B45), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 15), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))), child: const Text('ابدأ التحدي', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)))),
      ]),
    );
  }

  Widget _buildPauseOverlay() {
    return Container(color: const Color(0xCC10172A), child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      const Icon(Icons.pause_circle_filled_rounded, color: Color(0xFFFFD166), size: 74),
      const SizedBox(height: 12),
      const Text('متوقف مؤقتاً', style: TextStyle(color: Colors.white, fontSize: 27, fontWeight: FontWeight.w900)),
      const SizedBox(height: 18),
      FilledButton.icon(onPressed: _togglePause, icon: const Icon(Icons.play_arrow), label: const Text('استمر'), style: FilledButton.styleFrom(backgroundColor: const Color(0xFF57E389), foregroundColor: const Color(0xFF10172A), padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14))),
    ])));
  }

  Widget _buildGameOverOverlay() {
    return Container(color: const Color(0xD410172A), child: Center(child: Container(
      width: 300,
      margin: const EdgeInsets.symmetric(horizontal: 24),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(color: const Color(0xFF18243D), borderRadius: BorderRadius.circular(26), border: Border.all(color: const Color(0x33FFFFFF))),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.emoji_events_rounded, color: Color(0xFFFFD166), size: 66),
        const SizedBox(height: 10),
        const Text('انتهت الجولة', style: TextStyle(color: Colors.white, fontSize: 27, fontWeight: FontWeight.w900)),
        const SizedBox(height: 16),
        Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          _stat('النقاط', '$_score', const Color(0xFFFFD166)),
          _stat('أفضل كومبو', '$_bestCombo×', const Color(0xFF57E389)),
        ]),
        const SizedBox(height: 20),
        SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: _startGame, icon: const Icon(Icons.replay_rounded), label: const Text('العب مرة أخرى'), style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFF5B45), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14)))),
      ]),
    )));
  }
}

class _GridPainter extends CustomPainter {
  final double time;
  _GridPainter(this.time);

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF18243D), Color(0xFF10172A)]).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, bg);

    final grid = Paint()..color = const Color(0x12FFFFFF)..strokeWidth = 1;
    const spacing = 42.0;
    final offset = (time * 8) % spacing;
    for (double y = offset; y < size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    for (double x = 0; x < size.width; x += spacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }

    final glow = Paint()..color = const Color(0x08FF5B45);
    canvas.drawCircle(Offset(size.width * .84, size.height * .18), 150, glow);
  }

  @override
  bool shouldRepaint(covariant _GridPainter oldDelegate) => true;
}
