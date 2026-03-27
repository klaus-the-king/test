import 'package:freezed_annotation/freezed_annotation.dart';

part 'activity_model.freezed.dart';
part 'activity_model.g.dart';

@freezed
class ActivityModel with _$ActivityModel {
  const factory ActivityModel({
    required String id,
    required String status,
    required DateTime startedAt,
    DateTime? endedAt,
    int? durationS,
    double? distanceM,
    required int scoreEarned,
    required int tilesCaptured,
    required bool isFlagged,
  }) = _ActivityModel;

  factory ActivityModel.fromJson(Map<String, dynamic> json) => _$ActivityModelFromJson(json);
}

@freezed
class LocationPointInput with _$LocationPointInput {
  const factory LocationPointInput({
    required double lat,
    required double lng,
    double? altitudeM,
    double? accuracyM,
    double? speedMs,
    double? headingDeg,
    required DateTime recordedAt,
  }) = _LocationPointInput;

  factory LocationPointInput.fromJson(Map<String, dynamic> json) => _$LocationPointInputFromJson(json);

  Map<String, dynamic> toJson() => _$LocationPointInputToJson(this as _LocationPointInput);
}

@freezed
class CapturableTile with _$CapturableTile {
  const factory CapturableTile({
    required String h3Index,
    required double centerLat,
    required double centerLng,
    required int dwellSeconds,
    required bool isEligible,
  }) = _CapturableTile;

  factory CapturableTile.fromJson(Map<String, dynamic> json) => _$CapturableTileFromJson(json);
}

@freezed
class CaptureResponse with _$CaptureResponse {
  const factory CaptureResponse({
    required bool success,
    required String h3Index,
    required int scoreAwarded,
    required int totalScore,
    required String message,
  }) = _CaptureResponse;

  factory CaptureResponse.fromJson(Map<String, dynamic> json) => _$CaptureResponseFromJson(json);
}
