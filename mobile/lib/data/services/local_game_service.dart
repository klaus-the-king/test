import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:h3_dart/h3_dart.dart';
import 'package:shared_preferences/shared_preferences.dart';

final localGameServiceProvider = Provider<LocalGameService>((ref) {
  final svc = LocalGameService();
  svc.init();
  return svc;
});

// ── Data classes ──────────────────────────────────────────────────────────────

class LocalTile {
  final String h3Index;
  final double centerLat;
  final double centerLng;
  final List<List<double>> boundary; // [[lat, lng], ...]
  final int dwellSeconds;
  final bool isEligible;
  final bool isCaptured;

  const LocalTile({
    required this.h3Index,
    required this.centerLat,
    required this.centerLng,
    required this.boundary,
    required this.dwellSeconds,
    required this.isEligible,
    required this.isCaptured,
  });
}

class LocalCaptureResult {
  final bool success;
  final int scoreAwarded;
  final String message;
  const LocalCaptureResult({
    required this.success,
    required this.scoreAwarded,
    required this.message,
  });
}

class LocalActivitySummary {
  final int scoreEarned;
  final int tilesCaptured;
  final int durationS;
  const LocalActivitySummary({
    required this.scoreEarned,
    required this.tilesCaptured,
    required this.durationS,
  });
}

// ── Service ───────────────────────────────────────────────────────────────────

class LocalGameService {
  static const int _resolution = 9;
  static const int _minDwellSeconds = 30;
  static const int _baseScore = 100;
  static const int _tileRings = 4; // tiles rendered around user

  final _h3 = H3();
  late SharedPreferences _prefs;

  // Activity state
  bool _isActive = false;
  DateTime? _startTime;
  String? _currentTileStr;
  DateTime? _currentTileEntryTime;

  // h3Index → accumulated dwell seconds (before leaving the tile)
  final Map<String, int> _dwellAccum = {};
  final Set<String> _capturedThisActivity = {};
  int _activityScore = 0;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  // ── Persistent stats ──────────────────────────────────────────────────────

  int get totalScore => _prefs.getInt('total_score') ?? 0;
  int get totalTilesCaptured => _prefs.getInt('tiles_captured') ?? 0;
  int get activityScore => _activityScore;
  bool get isActive => _isActive;
  int get capturedThisActivity => _capturedThisActivity.length;

  // ── Activity lifecycle ────────────────────────────────────────────────────

  void startActivity() {
    _isActive = true;
    _startTime = DateTime.now();
    _dwellAccum.clear();
    _capturedThisActivity.clear();
    _activityScore = 0;
    _currentTileStr = null;
    _currentTileEntryTime = null;
  }

  /// Call this on every GPS update.
  void updateLocation(double lat, double lng) {
    if (!_isActive) return;
    final idx = _h3.geoToH3(GeoCoord(lat: lat, lon: lng), _resolution);
    final tileStr = _h3.h3ToString(idx);
    final now = DateTime.now();

    if (tileStr != _currentTileStr) {
      // Flush dwell from previous tile
      if (_currentTileStr != null && _currentTileEntryTime != null) {
        final elapsed = now.difference(_currentTileEntryTime!).inSeconds;
        _dwellAccum[_currentTileStr!] =
            (_dwellAccum[_currentTileStr!] ?? 0) + elapsed;
      }
      _currentTileStr = tileStr;
      _currentTileEntryTime = now;
    }
  }

  /// Returns tiles in a radius around [lat, lng] with dwell/eligibility info.
  List<LocalTile> getNearbyTiles(double lat, double lng) {
    final centerIdx = _h3.geoToH3(GeoCoord(lat: lat, lon: lng), _resolution);
    final nearby = _h3.kRing(centerIdx, _tileRings);
    final now = DateTime.now();

    return nearby.map((idx) {
      final tileStr = _h3.h3ToString(idx);
      final center = _h3.h3ToGeo(idx);
      final rawBoundary = _h3.h3ToGeoBoundary(idx);
      final boundary = rawBoundary.map((g) => [g.lat, g.lon]).toList();

      int dwell = _dwellAccum[tileStr] ?? 0;
      if (_isActive &&
          tileStr == _currentTileStr &&
          _currentTileEntryTime != null) {
        dwell += now.difference(_currentTileEntryTime!).inSeconds;
      }

      return LocalTile(
        h3Index: tileStr,
        centerLat: center.lat,
        centerLng: center.lon,
        boundary: boundary,
        dwellSeconds: dwell,
        isEligible: _isActive &&
            dwell >= _minDwellSeconds &&
            !_capturedThisActivity.contains(tileStr),
        isCaptured: _capturedThisActivity.contains(tileStr),
      );
    }).toList();
  }

  LocalCaptureResult captureTile(String h3Index) {
    if (!_isActive) {
      return const LocalCaptureResult(
          success: false, scoreAwarded: 0, message: 'Inicie uma atividade primeiro');
    }
    if (_capturedThisActivity.contains(h3Index)) {
      return const LocalCaptureResult(
          success: false, scoreAwarded: 0, message: 'Tile já capturado');
    }

    final now = DateTime.now();
    int dwell = _dwellAccum[h3Index] ?? 0;
    if (h3Index == _currentTileStr && _currentTileEntryTime != null) {
      dwell += now.difference(_currentTileEntryTime!).inSeconds;
    }

    if (dwell < _minDwellSeconds) {
      final remaining = _minDwellSeconds - dwell;
      return LocalCaptureResult(
          success: false,
          scoreAwarded: 0,
          message: 'Fique mais ${remaining}s neste tile');
    }

    final bonus = min(dwell - _minDwellSeconds, 60);
    final score = _baseScore + bonus;
    _capturedThisActivity.add(h3Index);
    _activityScore += score;

    return LocalCaptureResult(
        success: true, scoreAwarded: score, message: '+$score pts!');
  }

  Future<LocalActivitySummary> stopActivity() async {
    final duration =
        _startTime != null ? DateTime.now().difference(_startTime!).inSeconds : 0;
    final summary = LocalActivitySummary(
      scoreEarned: _activityScore,
      tilesCaptured: _capturedThisActivity.length,
      durationS: duration,
    );

    await _prefs.setInt('total_score', totalScore + _activityScore);
    await _prefs.setInt('tiles_captured', totalTilesCaptured + _capturedThisActivity.length);

    _isActive = false;
    _startTime = null;
    _currentTileStr = null;
    _currentTileEntryTime = null;
    _dwellAccum.clear();
    _capturedThisActivity.clear();
    _activityScore = 0;

    return summary;
  }
}
