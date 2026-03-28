class UserModel {
  final String id;
  final String username;
  final String? displayName;
  final int totalScore;
  final int tilesCaptured;
  final double totalDistanceM;
  final DateTime? memberSince;
  final int? rank;

  const UserModel({
    required this.id,
    required this.username,
    this.displayName,
    required this.totalScore,
    required this.tilesCaptured,
    required this.totalDistanceM,
    this.memberSince,
    this.rank,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) => UserModel(
        id: json['id'] as String,
        username: json['username'] as String,
        displayName: json['display_name'] as String?,
        totalScore: (json['total_score'] as num?)?.toInt() ?? 0,
        tilesCaptured: (json['tiles_captured'] as num?)?.toInt() ?? 0,
        totalDistanceM: (json['total_distance_m'] as num?)?.toDouble() ?? 0.0,
        memberSince: json['member_since'] != null
            ? DateTime.tryParse(json['member_since'] as String)
            : null,
        rank: (json['rank'] as num?)?.toInt(),
      );
}

class AuthTokenModel {
  final String accessToken;
  final String tokenType;
  final String userId;
  final String username;

  const AuthTokenModel({
    required this.accessToken,
    required this.tokenType,
    required this.userId,
    required this.username,
  });

  factory AuthTokenModel.fromJson(Map<String, dynamic> json) => AuthTokenModel(
        accessToken: json['access_token'] as String,
        tokenType: json['token_type'] as String? ?? 'bearer',
        userId: json['user_id'] as String,
        username: json['username'] as String,
      );
}
