class ActivityModel {
  final String id;
  final String status;
  final DateTime startedAt;
  final DateTime? endedAt;
  final int? durationS;
  final double? distanceM;
  final int scoreEarned;
  final int tilesCaptured;
  final bool isFlagged;

  const ActivityModel({
    required this.id,
    required this.status,
    required this.startedAt,
    this.endedAt,
    this.durationS,
    this.distanceM,
    required this.scoreEarned,
    required this.tilesCaptured,
    required this.isFlagged,
  });

  factory ActivityModel.fromJson(Map<String, dynamic> json) => ActivityModel(
        id: json['id'] as String,
        status: json['status'] as String,
        startedAt: DateTime.parse(json['started_at'] as String),
        endedAt: json['ended_at'] != null
            ? DateTime.tryParse(json['ended_at'] as String)
            : null,
        durationS: (json['duration_s'] as num?)?.toInt(),
        distanceM: (json['distance_m'] as num?)?.toDouble(),
        scoreEarned: (json['score_earned'] as num?)?.toInt() ?? 0,
        tilesCaptured: (json['tiles_captured'] as num?)?.toInt() ?? 0,
        isFlagged: json['is_flagged'] as bool? ?? false,
      );
}

class LocationPointInput {
  final double lat;
  final double lng;
  final double? altitudeM;
  final double? accuracyM;
  final double? speedMs;
  final double? headingDeg;
  final DateTime recordedAt;

  const LocationPointInput({
    required this.lat,
    required this.lng,
    this.altitudeM,
    this.accuracyM,
    this.speedMs,
    this.headingDeg,
    required this.recordedAt,
  });

  Map<String, dynamic> toJson() => {
        'lat': lat,
        'lng': lng,
        if (altitudeM != null) 'altitude_m': altitudeM,
        if (accuracyM != null) 'accuracy_m': accuracyM,
        if (speedMs != null) 'speed_ms': speedMs,
        if (headingDeg != null) 'heading_deg': headingDeg,
        'recorded_at': recordedAt.toUtc().toIso8601String(),
      };
}

class CapturableTile {
  final String h3Index;
  final double centerLat;
  final double centerLng;
  final int dwellSeconds;
  final bool isEligible;

  const CapturableTile({
    required this.h3Index,
    required this.centerLat,
    required this.centerLng,
    required this.dwellSeconds,
    required this.isEligible,
  });

  factory CapturableTile.fromJson(Map<String, dynamic> json) => CapturableTile(
        h3Index: json['h3_index'] as String,
        centerLat: (json['center_lat'] as num).toDouble(),
        centerLng: (json['center_lng'] as num).toDouble(),
        dwellSeconds: (json['dwell_seconds'] as num?)?.toInt() ?? 0,
        isEligible: json['is_eligible'] as bool? ?? false,
      );
}

class CaptureResponse {
  final bool success;
  final String h3Index;
  final int scoreAwarded;
  final int totalScore;
  final String message;

  const CaptureResponse({
    required this.success,
    required this.h3Index,
    required this.scoreAwarded,
    required this.totalScore,
    required this.message,
  });

  factory CaptureResponse.fromJson(Map<String, dynamic> json) => CaptureResponse(
        success: json['success'] as bool,
        h3Index: json['h3_index'] as String,
        scoreAwarded: (json['score_awarded'] as num?)?.toInt() ?? 0,
        totalScore: (json['total_score'] as num?)?.toInt() ?? 0,
        message: json['message'] as String? ?? '',
      );
}
