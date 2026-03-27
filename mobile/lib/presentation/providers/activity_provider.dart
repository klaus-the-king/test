import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../core/constants/app_constants.dart';
import '../../data/models/activity_model.dart';
import '../../data/services/api_service.dart';
import '../../data/services/location_service.dart';

final locationServiceProvider = Provider<LocationService>((ref) {
  final svc = LocationService();
  ref.onDispose(svc.dispose);
  return svc;
});

final activityProvider =
    StateNotifierProvider<ActivityNotifier, ActivityState>((ref) {
  return ActivityNotifier(
    ref.read(apiServiceProvider),
    ref.read(locationServiceProvider),
  );
});

final capturableTilesProvider = StreamProvider.autoDispose<List<CapturableTile>>((ref) {
  final state = ref.watch(activityProvider);
  if (!state.isActive || state.activity == null) {
    return const Stream.empty();
  }
  final activityId = state.activity!.id;
  final api = ref.read(apiServiceProvider);

  return Stream.periodic(
    const Duration(seconds: AppConstants.capturableTilesPollIntervalSeconds),
  ).asyncMap((_) => api.getCapturableTiles(activityId));
});

// ─────────────────────────────────────────────────────────────────────────────

class ActivityState {
  final ActivityModel? activity;
  final bool isActive;
  final Position? lastPosition;
  final int elapsedSeconds;
  final String? error;

  const ActivityState({
    this.activity,
    this.isActive = false,
    this.lastPosition,
    this.elapsedSeconds = 0,
    this.error,
  });

  ActivityState copyWith({
    ActivityModel? activity,
    bool? isActive,
    Position? lastPosition,
    int? elapsedSeconds,
    String? error,
  }) =>
      ActivityState(
        activity: activity ?? this.activity,
        isActive: isActive ?? this.isActive,
        lastPosition: lastPosition ?? this.lastPosition,
        elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
        error: error,
      );
}

class ActivityNotifier extends StateNotifier<ActivityState> {
  final ApiService _api;
  final LocationService _location;

  Timer? _batchTimer;
  Timer? _elapsedTimer;
  final List<LocationPointInput> _pendingPoints = [];
  StreamSubscription<Position>? _locationSub;

  ActivityNotifier(this._api, this._location) : super(const ActivityState());

  Future<void> start() async {
    final hasPermission = await _location.requestPermission();
    if (!hasPermission) {
      state = state.copyWith(error: 'Location permission required');
      return;
    }

    final pos = await _location.getCurrentPosition();
    if (pos == null) {
      state = state.copyWith(error: 'Could not get location');
      return;
    }

    try {
      final activity = await _api.startActivity(lat: pos.latitude, lng: pos.longitude);
      state = ActivityState(activity: activity, isActive: true, lastPosition: pos);
      _startTracking(activity.id);
    } catch (e) {
      state = state.copyWith(error: e.toString());
    }
  }

  void _startTracking(String activityId) {
    _location.startTracking();

    _locationSub = _location.positionStream.listen((pos) {
      state = state.copyWith(lastPosition: pos);
      _pendingPoints.add(LocationPointInput(
        lat: pos.latitude,
        lng: pos.longitude,
        altitudeM: pos.altitude,
        accuracyM: pos.accuracy,
        speedMs: pos.speed,
        headingDeg: pos.heading,
        recordedAt: DateTime.now().toUtc(),
      ));

      if (_pendingPoints.length >= AppConstants.locationBatchMaxSize) {
        _flushPoints(activityId);
      }
    });

    // Periodic flush
    _batchTimer = Timer.periodic(
      const Duration(seconds: AppConstants.locationBatchIntervalSeconds),
      (_) => _flushPoints(activityId),
    );

    // Elapsed timer
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      state = state.copyWith(elapsedSeconds: state.elapsedSeconds + 1);
    });
  }

  Future<void> _flushPoints(String activityId) async {
    if (_pendingPoints.isEmpty) return;
    final batch = List<LocationPointInput>.from(_pendingPoints);
    _pendingPoints.clear();
    try {
      await _api.sendLocationBatch(activityId: activityId, points: batch);
    } catch (_) {
      // Put points back (best-effort)
      _pendingPoints.insertAll(0, batch);
    }
  }

  Future<CaptureResponse?> capture(String h3Index) async {
    final activity = state.activity;
    if (activity == null) return null;
    try {
      return await _api.captureTile(activityId: activity.id, h3Index: h3Index);
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> stop() async {
    final activity = state.activity;
    if (activity == null) return null;

    _batchTimer?.cancel();
    _elapsedTimer?.cancel();
    _locationSub?.cancel();
    _location.stopTracking();

    await _flushPoints(activity.id);

    try {
      final result = await _api.stopActivity(activity.id);
      state = const ActivityState();
      return result;
    } catch (e) {
      state = state.copyWith(error: e.toString());
      return null;
    }
  }

  @override
  void dispose() {
    _batchTimer?.cancel();
    _elapsedTimer?.cancel();
    _locationSub?.cancel();
    super.dispose();
  }
}
