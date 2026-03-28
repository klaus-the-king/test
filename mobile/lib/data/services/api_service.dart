import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/activity_model.dart';
import '../models/user_model.dart';

const _storage = FlutterSecureStorage();
const _tokenKey = 'auth_token';
const _serverUrlKey = 'server_url';
const _defaultServerUrl = 'http://localhost:8000';

final apiServiceProvider = Provider<ApiService>((ref) => ApiService());

class ApiService {
  late final Dio _dio;
  String _baseUrl = _defaultServerUrl;

  ApiService() {
    _dio = Dio(BaseOptions(
      baseUrl: _baseUrl,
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
        // Ensure latest base URL is used
        options.baseUrl = _baseUrl;
        return handler.next(options);
      },
    ));
  }

  // ── Server URL config ─────────────────────────────────────────────────────

  Future<void> loadServerUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_serverUrlKey);
    if (saved != null && saved.isNotEmpty) {
      _baseUrl = saved;
      _dio.options.baseUrl = saved;
    }
  }

  Future<void> setServerUrl(String url) async {
    final cleaned = url.trim().replaceAll(RegExp(r'/$'), '');
    _baseUrl = cleaned;
    _dio.options.baseUrl = cleaned;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_serverUrlKey, cleaned);
  }

  String get serverUrl => _baseUrl;

  Future<String> getSavedServerUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_serverUrlKey) ?? _defaultServerUrl;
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
      'points': points.map((p) => p.toJson()).toList(),
    });
  }

  Future<List<CapturableTile>> getCapturableTiles(String activityId) async {
    final res = await _dio.get('/activity/$activityId/capturable');
    final data = res.data as Map<String, dynamic>;
    return (data['tiles'] as List)
        .map((t) => CapturableTile.fromJson(t as Map<String, dynamic>))
        .toList();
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
