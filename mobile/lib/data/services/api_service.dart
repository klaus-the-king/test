import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/constants/app_constants.dart';
import '../models/activity_model.dart';
import '../models/user_model.dart';

const _storage = FlutterSecureStorage();
const _tokenKey = 'auth_token';

// ── Singleton provider ────────────────────────────────────────────────────────

final apiServiceProvider = Provider<ApiService>((ref) => ApiService());

// ── Service ───────────────────────────────────────────────────────────────────

class ApiService {
  late final Dio _dio;

  ApiService() {
    _dio = Dio(BaseOptions(
      baseUrl: AppConstants.apiBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
      headers: {'Content-Type': 'application/json'},
    ));

    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        final token = await _storage.read(key: _tokenKey);
        if (token != null) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        return handler.next(options);
      },
      onError: (error, handler) {
        // TODO: refresh token logic goes here
        return handler.next(error);
      },
    ));
  }

  // ── Auth ──────────────────────────────────────────────────────────────────

  Future<AuthTokenModel> register({
    required String username,
    required String email,
    required String password,
    String? displayName,
  }) async {
    final res = await _dio.post('/auth/register', data: {
      'username': username,
      'email': email,
      'password': password,
      if (displayName != null) 'display_name': displayName,
    });
    final token = AuthTokenModel.fromJson(res.data as Map<String, dynamic>);
    await _storage.write(key: _tokenKey, value: token.accessToken);
    return token;
  }

  Future<AuthTokenModel> login({
    required String email,
    required String password,
  }) async {
    final res = await _dio.post('/auth/login', data: {
      'email': email,
      'password': password,
    });
    final token = AuthTokenModel.fromJson(res.data as Map<String, dynamic>);
    await _storage.write(key: _tokenKey, value: token.accessToken);
    return token;
  }

  Future<void> logout() => _storage.delete(key: _tokenKey);

  Future<bool> isAuthenticated() async {
    final token = await _storage.read(key: _tokenKey);
    return token != null;
  }

  // ── Profile ───────────────────────────────────────────────────────────────

  Future<UserModel> getMyProfile() async {
    final res = await _dio.get('/profile/me');
    return UserModel.fromJson(res.data as Map<String, dynamic>);
  }

  // ── Activity ──────────────────────────────────────────────────────────────

  Future<ActivityModel> startActivity({
    required double lat,
    required double lng,
    String? appVersion,
    String? deviceOs,
  }) async {
    final res = await _dio.post('/activity/start', data: {
      'start_lat': lat,
      'start_lng': lng,
      if (appVersion != null) 'client_app_version': appVersion,
      if (deviceOs != null) 'device_os': deviceOs,
    });
    return ActivityModel.fromJson(res.data as Map<String, dynamic>);
  }

  Future<void> sendLocationBatch({
    required String activityId,
    required List<LocationPointInput> points,
  }) async {
    await _dio.post('/activity/$activityId/location', data: {
      'points': points.map((p) => {
        'lat': p.lat,
        'lng': p.lng,
        if (p.altitudeM != null) 'altitude_m': p.altitudeM,
        if (p.accuracyM != null) 'accuracy_m': p.accuracyM,
        if (p.speedMs != null) 'speed_ms': p.speedMs,
        if (p.headingDeg != null) 'heading_deg': p.headingDeg,
        'recorded_at': p.recordedAt.toUtc().toIso8601String(),
      }).toList(),
    });
  }

  Future<List<CapturableTile>> getCapturableTiles(String activityId) async {
    final res = await _dio.get('/activity/$activityId/capturable');
    final data = res.data as Map<String, dynamic>;
    final tiles = (data['tiles'] as List)
        .map((t) => CapturableTile.fromJson(t as Map<String, dynamic>))
        .toList();
    return tiles;
  }

  Future<CaptureResponse> captureTile({
    required String activityId,
    required String h3Index,
  }) async {
    final res = await _dio.post('/activity/$activityId/capture', data: {
      'h3_index': h3Index,
      'activity_id': activityId,
    });
    return CaptureResponse.fromJson(res.data as Map<String, dynamic>);
  }

  Future<Map<String, dynamic>> stopActivity(String activityId) async {
    final res = await _dio.post('/activity/$activityId/stop', data: {});
    return res.data as Map<String, dynamic>;
  }

  // ── Leaderboard ───────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> getLeaderboard({String period = 'all_time'}) async {
    final res = await _dio.get('/leaderboard', queryParameters: {'period': period});
    return res.data as Map<String, dynamic>;
  }
}
