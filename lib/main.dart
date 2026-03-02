import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:geolocator/geolocator.dart';

// ─────────────────────────────────────────────────────────────
// ENTRY POINT
// ─────────────────────────────────────────────────────────────
void main() {
  runApp(const SafeGoApp());
}

class SafeGoApp extends StatelessWidget {
  const SafeGoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SafeGo',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0A0A0F),
        fontFamily: 'Roboto',
        colorScheme: ColorScheme.dark(
          primary: const Color(0xFF818CF8),
          surface: const Color(0xFF0A0A0F),
        ),
      ),
      home: const HomeScreen(),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────
class WeatherData {
  final double temp;
  final int humidity;
  final double uvi;
  final String description;
  final String city;
  final String country;

  const WeatherData({
    required this.temp,
    required this.humidity,
    required this.uvi,
    required this.description,
    required this.city,
    required this.country,
  });
}

class SafetyResult {
  final int score;
  final int uvScore;
  final int tempScore;
  final int humScore;

  const SafetyResult({
    required this.score,
    required this.uvScore,
    required this.tempScore,
    required this.humScore,
  });
}

// ─────────────────────────────────────────────────────────────
// SAFETY LOGIC
// ─────────────────────────────────────────────────────────────
class SafetyCalculator {
  static SafetyResult calculate(WeatherData w) {
    final uv = w.uvi;
    final temp = w.temp;
    final hum = w.humidity;

    double uvScore;
    if (uv <= 3) {
      uvScore = 100 - (uv / 3) * 30;
    } else if (uv <= 6) {
      uvScore = 70 - ((uv - 3) / 3) * 30;
    } else if (uv <= 8) {
      uvScore = 40 - ((uv - 6) / 2) * 20;
    } else {
      uvScore = max(0, 20 - (uv - 8) * 5);
    }

    double tempScore;
    if (temp >= 15 && temp <= 25) {
      tempScore = 100;
    } else if (temp < 15) {
      tempScore = max(0, 100 - (15 - temp) * 3);
    } else {
      tempScore = max(0, 100 - (temp - 25) * 3);
    }

    double humScore;
    if (hum >= 30 && hum <= 60) {
      humScore = 100;
    } else if (hum < 30) {
      humScore = max(0, 100 - (30 - hum) * 2);
    } else {
      humScore = max(0, 100 - (hum - 60) * 1.5);
    }

    final total = (uvScore * 0.45 + tempScore * 0.3 + humScore * 0.25).round();

    return SafetyResult(
      score: total,
      uvScore: uvScore.round(),
      tempScore: tempScore.round(),
      humScore: humScore.round(),
    );
  }

  static ({Color color, String label, String emoji, Color bg}) status(int score) {
    if (score >= 65) {
      return (
        color: const Color(0xFF22C55E),
        label: 'Safe',
        emoji: '🟢',
        bg: const Color(0xFF22C55E).withOpacity(0.12),
      );
    } else if (score >= 35) {
      return (
        color: const Color(0xFFF59E0B),
        label: 'Moderate Risk',
        emoji: '🟡',
        bg: const Color(0xFFF59E0B).withOpacity(0.12),
      );
    } else {
      return (
        color: const Color(0xFFEF4444),
        label: 'Unsafe',
        emoji: '🔴',
        bg: const Color(0xFFEF4444).withOpacity(0.12),
      );
    }
  }

  static List<String> tips(WeatherData w) {
    final List<String> t = [];
    if (w.uvi >= 6) t.add('☀️ Apply SPF 50+ sunscreen and wear a hat');
    if (w.uvi >= 8) t.add('🕶️ Protect your eyes — UV is extreme');
    if (w.temp > 35) t.add('🌡️ Stay hydrated, avoid peak sun hours');
    if (w.temp < 5) t.add('🧥 Layer up, frostbite risk is real');
    if (w.humidity > 80) t.add('💧 High humidity — limit strenuous activity');
    if (w.humidity < 20) t.add('🏜️ Very dry air — moisturize and hydrate');
    if (t.isEmpty) t.add('✅ Conditions look great for outdoor activities!');
    return t;
  }
}

// ─────────────────────────────────────────────────────────────
// WEATHER SERVICE
// ─────────────────────────────────────────────────────────────
class WeatherService {
  final String apiKey;
  WeatherService(this.apiKey);

  Future<WeatherData> fetchByCoords(double lat, double lon) async {
    final wUrl = Uri.parse(
        'https://api.openweathermap.org/data/2.5/weather?lat=$lat&lon=$lon&units=metric&appid=$apiKey');
    final uvUrl = Uri.parse(
        'https://api.openweathermap.org/data/2.5/uvi?lat=$lat&lon=$lon&appid=$apiKey');

    final responses = await Future.wait([http.get(wUrl), http.get(uvUrl)]);

    if (responses[0].statusCode != 200) {
      throw Exception('Invalid API key or network error');
    }

    final w = jsonDecode(responses[0].body);
    final uv = jsonDecode(responses[1].body);

    return WeatherData(
      temp: (w['main']['temp'] as num).toDouble(),
      humidity: w['main']['humidity'] as int,
      uvi: (uv['value'] as num).toDouble(),
      description: w['weather'][0]['description'] as String,
      city: w['name'] as String,
      country: w['sys']['country'] as String,
    );
  }

  Future<WeatherData> fetchByCity(String cityName) async {
    final gUrl = Uri.parse(
        'https://api.openweathermap.org/geo/1.0/direct?q=${Uri.encodeComponent(cityName)}&limit=1&appid=$apiKey');
    final gRes = await http.get(gUrl);
    final gData = jsonDecode(gRes.body) as List;

    if (gData.isEmpty) throw Exception('City not found');

    final lat = (gData[0]['lat'] as num).toDouble();
    final lon = (gData[0]['lon'] as num).toDouble();
    return fetchByCoords(lat, lon);
  }
}

// ─────────────────────────────────────────────────────────────
// HOME SCREEN
// ─────────────────────────────────────────────────────────────
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  String _apiKey = '';
  bool _keySet = false;
  bool _loading = false;
  String? _error;
  WeatherData? _weather;
  SafetyResult? _result;

  final TextEditingController _keyCtrl = TextEditingController();
  final TextEditingController _cityCtrl = TextEditingController();

  late AnimationController _scoreAnim;
  late Animation<double> _scoreAnimation;

  @override
  void initState() {
    super.initState();
    _scoreAnim = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1200));
    _scoreAnimation =
        CurvedAnimation(parent: _scoreAnim, curve: Curves.easeOut);
  }

  @override
  void dispose() {
    _scoreAnim.dispose();
    _keyCtrl.dispose();
    _cityCtrl.dispose();
    super.dispose();
  }

  void _setWeather(WeatherData w) {
    final result = SafetyCalculator.calculate(w);
    setState(() {
      _weather = w;
      _result = result;
      _loading = false;
      _error = null;
    });
    _scoreAnim.forward(from: 0);
  }

  Future<void> _fetchByCity(String city) async {
    setState(() { _loading = true; _error = null; });
    try {
      final data = await WeatherService(_apiKey).fetchByCity(city);
      _setWeather(data);
    } catch (e) {
      setState(() { _loading = false; _error = e.toString().replaceAll('Exception: ', ''); });
    }
  }

  Future<void> _fetchByLocation() async {
    setState(() { _loading = true; _error = null; });
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) throw Exception('Location services are disabled');

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          throw Exception('Location permission denied');
        }
      }
      if (permission == LocationPermission.deniedForever) {
        throw Exception('Location permission permanently denied');
      }

      final pos = await Geolocator.getCurrentPosition();
      final data = await WeatherService(_apiKey)
          .fetchByCoords(pos.latitude, pos.longitude);
      _setWeather(data);
    } catch (e) {
      setState(() {
        _loading = false;
        _error = e.toString().replaceAll('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.8),
            radius: 1.2,
            colors: [Color(0xFF1A1A3E), Color(0xFF0A0A0F)],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _buildHeader(),
                const SizedBox(height: 28),
                if (!_keySet) _buildApiKeyCard(),
                if (_keySet) ...[
                  _buildSearchBar(),
                  const SizedBox(height: 10),
                  _buildLocateButton(),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  _buildError(),
                ],
                if (_loading) ...[
                  const SizedBox(height: 48),
                  const CircularProgressIndicator(color: Color(0xFF818CF8)),
                  const SizedBox(height: 12),
                  Text('Fetching conditions…',
                      style: TextStyle(color: Colors.white.withOpacity(0.4), fontSize: 13)),
                ],
                if (_weather != null && !_loading) ...[
                  const SizedBox(height: 28),
                  _buildResults(),
                ],
                if (_weather == null && !_loading && _error == null) ...[
                  const SizedBox(height: 60),
                  _buildEmptyState(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Header ──────────────────────────────────────────────────
  Widget _buildHeader() {
    return Column(children: [
      const Text('🌿', style: TextStyle(fontSize: 36)),
      const SizedBox(height: 4),
      const Text('SafeGo',
          style: TextStyle(
              fontSize: 38, fontWeight: FontWeight.w700, color: Colors.white,
              letterSpacing: -1, height: 1)),
      const SizedBox(height: 6),
      Text('OUTDOOR SAFETY EVALUATOR',
          style: TextStyle(
              color: Colors.white.withOpacity(0.35),
              fontSize: 11, letterSpacing: 2.5)),
    ]);
  }

  // ── API Key Card ─────────────────────────────────────────────
  Widget _buildApiKeyCard() {
    return _GlassCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        RichText(
          text: TextSpan(
            style: TextStyle(color: Colors.white.withOpacity(0.55), fontSize: 13, height: 1.6),
            children: const [
              TextSpan(text: 'Enter your '),
              TextSpan(text: 'OpenWeatherMap API key',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
              TextSpan(text: ' to get started.\nGet a free key at openweathermap.org/api'),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: _GlassInput(
              controller: _keyCtrl,
              hint: 'Paste API key here…',
              obscure: true,
            ),
          ),
          const SizedBox(width: 10),
          GestureDetector(
            onTap: () {
              if (_keyCtrl.text.trim().isNotEmpty) {
                setState(() { _apiKey = _keyCtrl.text.trim(); _keySet = true; });
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text('Set',
                  style: TextStyle(color: Color(0xFF0A0A0F),
                      fontWeight: FontWeight.w700, fontSize: 14)),
            ),
          ),
        ]),
      ]),
    );
  }

  // ── Search Bar ───────────────────────────────────────────────
  Widget _buildSearchBar() {
    return Row(children: [
      Expanded(
        child: _GlassInput(
          controller: _cityCtrl,
          hint: 'Search city…',
          onSubmit: (v) { if (v.trim().isNotEmpty) _fetchByCity(v.trim()); },
        ),
      ),
      const SizedBox(width: 10),
      GestureDetector(
        onTap: () {
          if (_cityCtrl.text.trim().isNotEmpty) {
            _fetchByCity(_cityCtrl.text.trim());
            _cityCtrl.clear();
          }
        },
        child: _GlassBox(
          child: const Text('🔍', style: TextStyle(fontSize: 20)),
        ),
      ),
    ]);
  }

  // ── Locate Button ────────────────────────────────────────────
  Widget _buildLocateButton() {
    return GestureDetector(
      onTap: _fetchByLocation,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFF6366F1).withOpacity(0.15),
          border: Border.all(color: const Color(0xFF6366F1).withOpacity(0.3)),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Text('📍', style: TextStyle(fontSize: 16)),
          const SizedBox(width: 8),
          Text('Use my current location',
              style: TextStyle(color: const Color(0xFFA5B4FC), fontSize: 14,
                  fontWeight: FontWeight.w500)),
        ]),
      ),
    );
  }

  // ── Error ────────────────────────────────────────────────────
  Widget _buildError() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFEF4444).withOpacity(0.1),
        border: Border.all(color: const Color(0xFFEF4444).withOpacity(0.25)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: [
        const Text('⚠️'),
        const SizedBox(width: 8),
        Expanded(child: Text(_error!,
            style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 13))),
      ]),
    );
  }

  // ── Empty State ───────────────────────────────────────────────
  Widget _buildEmptyState() {
    return Column(children: [
      const Text('🌤️', style: TextStyle(fontSize: 52)),
      const SizedBox(height: 14),
      Text('Search for a city or use your\nlocation to check outdoor safety',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white.withOpacity(0.25), fontSize: 14, height: 1.6)),
    ]);
  }

  // ── Results ───────────────────────────────────────────────────
  Widget _buildResults() {
    final w = _weather!;
    final r = _result!;
    final s = SafetyCalculator.status(r.score);
    final tipsList = SafetyCalculator.tips(w);

    return Column(children: [
      // Location & description
      Text('📍 ${w.city}, ${w.country}',
          style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600)),
      const SizedBox(height: 4),
      Text(w.description.toUpperCase(),
          style: TextStyle(color: Colors.white.withOpacity(0.35), fontSize: 11, letterSpacing: 2)),

      const SizedBox(height: 24),

      // Score arc
      AnimatedBuilder(
        animation: _scoreAnimation,
        builder: (_, __) => _ScoreArcWidget(
          score: r.score,
          progress: _scoreAnimation.value,
          color: s.color,
        ),
      ),

      const SizedBox(height: 14),

      // Status badge
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: BoxDecoration(
          color: s.bg,
          border: Border.all(color: s.color.withOpacity(0.35)),
          borderRadius: BorderRadius.circular(100),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(s.emoji, style: const TextStyle(fontSize: 18)),
          const SizedBox(width: 8),
          Text(s.label,
              style: TextStyle(color: s.color, fontSize: 16, fontWeight: FontWeight.w700)),
        ]),
      ),

      const SizedBox(height: 24),

      // Metrics row
      Row(children: [
        Expanded(child: _MetricCard(icon: '☀️', label: 'UV Index',
            value: w.uvi.toStringAsFixed(1),
            sub: w.uvi < 3 ? 'Low' : w.uvi < 6 ? 'Moderate' : w.uvi < 8 ? 'High' : 'Very High')),
        const SizedBox(width: 10),
        Expanded(child: _MetricCard(icon: '🌡️', label: 'Temperature',
            value: '${w.temp.round()}°C',
            sub: w.temp < 10 ? 'Cold' : w.temp < 25 ? 'Comfortable' : 'Hot')),
        const SizedBox(width: 10),
        Expanded(child: _MetricCard(icon: '💧', label: 'Humidity',
            value: '${w.humidity}%',
            sub: w.humidity < 30 ? 'Dry' : w.humidity < 65 ? 'Ideal' : 'Humid')),
      ]),

      const SizedBox(height: 16),

      // Score breakdown
      _GlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('SCORE BREAKDOWN',
              style: TextStyle(color: Colors.white.withOpacity(0.35),
                  fontSize: 10, letterSpacing: 2)),
          const SizedBox(height: 14),
          _ScoreBar(label: 'UV Safety (45%)', value: r.uvScore, anim: _scoreAnimation),
          const SizedBox(height: 12),
          _ScoreBar(label: 'Temperature (30%)', value: r.tempScore, anim: _scoreAnimation),
          const SizedBox(height: 12),
          _ScoreBar(label: 'Humidity (25%)', value: r.humScore, anim: _scoreAnimation),
        ]),
      ),

      const SizedBox(height: 16),

      // Tips
      _GlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('SAFETY TIPS',
              style: TextStyle(color: Colors.white.withOpacity(0.35),
                  fontSize: 10, letterSpacing: 2)),
          const SizedBox(height: 14),
          ...tipsList.asMap().entries.map((e) => Column(children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(children: [
                Expanded(child: Text(e.value,
                    style: TextStyle(color: Colors.white.withOpacity(0.7),
                        fontSize: 13, height: 1.5))),
              ]),
            ),
            if (e.key < tipsList.length - 1)
              Divider(color: Colors.white.withOpacity(0.05), height: 1),
          ])),
        ]),
      ),

      const SizedBox(height: 12),
      Text('Last updated: ${TimeOfDay.now().format(context)}',
          style: TextStyle(color: Colors.white.withOpacity(0.2), fontSize: 11)),
      const SizedBox(height: 20),
    ]);
  }
}

// ─────────────────────────────────────────────────────────────
// SCORE ARC WIDGET
// ─────────────────────────────────────────────────────────────
class _ScoreArcWidget extends StatelessWidget {
  final int score;
  final double progress;
  final Color color;

  const _ScoreArcWidget({required this.score, required this.progress, required this.color});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 180,
      height: 150,
      child: CustomPaint(
        painter: _ArcPainter(
          score: score,
          progress: progress,
          color: color,
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('$score',
                  style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w800,
                      color: Colors.white, height: 1)),
              Text('/ 100',
                  style: TextStyle(fontSize: 12, color: Colors.white.withOpacity(0.35),
                      letterSpacing: 1)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _ArcPainter extends CustomPainter {
  final int score;
  final double progress;
  final Color color;

  _ArcPainter({required this.score, required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    const radius = 70.0;
    const strokeW = 10.0;
    const startAngle = 135 * (pi / 180.0);
    const sweepAngle = 270 * (pi / 180.0);

    final rect = Rect.fromCircle(center: Offset(cx, cy), radius: radius);

    // Track
    final trackPaint = Paint()
      ..color = Colors.white.withOpacity(0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, startAngle, sweepAngle, false, trackPaint);

    // Progress
    final progressSweep = sweepAngle * (score / 100.0) * progress;
    if (progressSweep > 0) {
      // Glow
      final glowPaint = Paint()
        ..color = color.withOpacity(0.25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeW + 6
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
      canvas.drawArc(rect, startAngle, progressSweep, false, glowPaint);

      final progressPaint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeW
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(rect, startAngle, progressSweep, false, progressPaint);
    }
  }

  @override
  bool shouldRepaint(_ArcPainter old) =>
      old.progress != progress || old.score != score || old.color != color;
}

// ─────────────────────────────────────────────────────────────
// SCORE BAR
// ─────────────────────────────────────────────────────────────
class _ScoreBar extends StatelessWidget {
  final String label;
  final int value;
  final Animation<double> anim;

  const _ScoreBar({required this.label, required this.value, required this.anim});

  Color get barColor {
    if (value >= 65) return const Color(0xFF22C55E);
    if (value >= 35) return const Color(0xFFF59E0B);
    return const Color(0xFFEF4444);
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(label, style: TextStyle(color: Colors.white.withOpacity(0.5), fontSize: 12)),
        Text('$value', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
      ]),
      const SizedBox(height: 6),
      ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: Container(
          height: 5,
          color: Colors.white.withOpacity(0.06),
          child: AnimatedBuilder(
            animation: anim,
            builder: (_, __) => FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: (value / 100.0) * anim.value,
              child: Container(color: barColor),
            ),
          ),
        ),
      ),
    ]);
  }
}

// ─────────────────────────────────────────────────────────────
// METRIC CARD
// ─────────────────────────────────────────────────────────────
class _MetricCard extends StatelessWidget {
  final String icon, label, value, sub;

  const _MetricCard({required this.icon, required this.label,
      required this.value, required this.sub});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(icon, style: const TextStyle(fontSize: 20)),
        const SizedBox(height: 6),
        Text(value,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800,
                color: Colors.white, height: 1)),
        const SizedBox(height: 3),
        Text(label, style: TextStyle(fontSize: 9, color: Colors.white.withOpacity(0.35),
            letterSpacing: 1, fontWeight: FontWeight.w500)),
        const SizedBox(height: 2),
        Text(sub, style: TextStyle(fontSize: 10, color: Colors.white.withOpacity(0.5))),
      ]),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// GLASS CARD
// ─────────────────────────────────────────────────────────────
class _GlassCard extends StatelessWidget {
  final Widget child;
  const _GlassCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
        borderRadius: BorderRadius.circular(18),
      ),
      child: child,
    );
  }
}

// ─────────────────────────────────────────────────────────────
// GLASS INPUT
// ─────────────────────────────────────────────────────────────
class _GlassInput extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final bool obscure;
  final void Function(String)? onSubmit;

  const _GlassInput({required this.controller, required this.hint,
      this.obscure = false, this.onSubmit});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.06),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: TextField(
        controller: controller,
        obscureText: obscure,
        onSubmitted: onSubmit,
        style: const TextStyle(color: Colors.white, fontSize: 15),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(color: Colors.white.withOpacity(0.25), fontSize: 14),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 13),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// GLASS BOX (icon button)
// ─────────────────────────────────────────────────────────────
class _GlassBox extends StatelessWidget {
  final Widget child;
  const _GlassBox({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.06),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: child,
    );
  }
}