import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../data/services/local_game_service.dart';
import '../../data/services/location_service.dart';

export '../../data/services/local_game_service.dart' show LocalTile, LocalCaptureResult, LocalActivitySummary;

final locationServiceProvider = Provider<LocationService>((ref) {
  final svc = LocationService();
  ref.onDispose(svc.dispose);
  return svc;
});

final activityProvider =
    StateNotifierProvider<ActivityNotifier, ActivityState>((ref) {
  return ActivityNotifier(
    ref.read(localGameServiceProvider),
    ref.read(locationServiceProvider),
  );
});

// ── State ─────────────────────────────────────────────────────────────────────

class ActivityState {
  final bool isActive;
  final Position? lastPosition;
  final List<LocalTile> nearbyTiles;
  final int elapsedSeconds;
  final int activityScore;
  final int capturedCount;
  final String? error;
  final LocalActivitySummary? lastSummary;

  const ActivityState({
    this.isActive = false,
    this.lastPosition,
    this.nearbyTiles = const [],
    this.elapsedSeconds = 0,
    this.activityScore = 0,
    this.capturedCount = 0,
    this.error,
    this.lastSummary,
  });

  ActivityState copyWith({
    bool? isActive,
    Position? lastPosition,
    List<LocalTile>? nearbyTiles,
    int? elapsedSeconds,
    int? activityScore,
    int? capturedCount,
    String? error,
    LocalActivitySummary? lastSummary,
  }) =>
      ActivityState(
        isActive: isActive ?? this.isActive,
        lastPosition: lastPosition ?? this.lastPosition,
        nearbyTiles: nearbyTiles ?? this.nearbyTiles,
        elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
        activityScore: activityScore ?? this.activityScore,
        capturedCount: capturedCount ?? this.capturedCount,
        error: error,
        lastSummary: lastSummary ?? this.lastSummary,
      );
}

// ── Notifier ──────────────────────────────────────────────────────────────────

class ActivityNotifier extends StateNotifier<ActivityState> {
  final LocalGameService _game;
  final LocationService _location;

  Timer? _elapsedTimer;
  Timer? _tilesRefreshTimer;
  StreamSubscription<Position>? _locationSub;

  ActivityNotifier(this._game, this._location) : super(const ActivityState()) {
    _startPassiveLocation();
  }

  /// Always track location passively so the map shows user position.
  Future<void> _startPassiveLocation() async {
    final ok = await _location.requestPermission();
    if (!ok) return;
    final pos = await _location.getCurrentPosition();
    if (pos != null && mounted) {
      state = state.copyWith(lastPosition: pos);
    }
    _location.startTracking();
    _locationSub = _location.positionStream.listen((pos) {
      if (!mounted) return;
      _game.updateLocation(pos.latitude, pos.longitude);
      state = state.copyWith(
        lastPosition: pos,
        nearbyTiles: _game.getNearbyTiles(pos.latitude, pos.longitude),
        activityScore: _game.activityScore,
        capturedCount: _game.capturedThisActivity,
      );
    });
  }

  Future<void> start() async {
    final hasPermission = await _location.requestPermission();
    if (!hasPermission) {
      state = state.copyWith(error: 'Permissão de localização necessária');
      return;
    }
    _game.startActivity();
    state = state.copyWith(
        isActive: true, elapsedSeconds: 0, activityScore: 0, capturedCount: 0, error: null);

    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      state = state.copyWith(elapsedSeconds: state.elapsedSeconds + 1);
    });

    // Refresh tiles every 5s even without GPS movement
    _tilesRefreshTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      final pos = state.lastPosition;
      if (pos == null || !mounted) return;
      state = state.copyWith(
        nearbyTiles: _game.getNearbyTiles(pos.latitude, pos.longitude),
        activityScore: _game.activityScore,
        capturedCount: _game.capturedThisActivity,
      );
    });
  }

  LocalCaptureResult capture(String h3Index) {
    final result = _game.captureTile(h3Index);
    if (result.success) {
      final pos = state.lastPosition;
      state = state.copyWith(
        activityScore: _game.activityScore,
        capturedCount: _game.capturedThisActivity,
        nearbyTiles: pos != null
            ? _game.getNearbyTiles(pos.latitude, pos.longitude)
            : state.nearbyTiles,
      );
    }
    return result;
  }

  Future<LocalActivitySummary> stop() async {
    _elapsedTimer?.cancel();
    _tilesRefreshTimer?.cancel();
    final summary = await _game.stopActivity();
    state = ActivityState(
      lastPosition: state.lastPosition,
      lastSummary: summary,
    );
    return summary;
  }

  @override
  void dispose() {
    _elapsedTimer?.cancel();
    _tilesRefreshTimer?.cancel();
    _locationSub?.cancel();
    super.dispose();
  }
}
