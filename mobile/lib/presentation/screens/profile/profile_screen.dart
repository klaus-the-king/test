import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/user_model.dart';
import '../../../data/services/api_service.dart';
import '../../providers/auth_provider.dart';

final profileProvider = FutureProvider.autoDispose<UserModel>((ref) {
  return ref.read(apiServiceProvider).getMyProfile();
});

final leaderboardProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) {
  return ref.read(apiServiceProvider).getLeaderboard();
});

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileProvider);
    final leaderboardAsync = ref.watch(leaderboardProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () => ref.read(authStateProvider.notifier).logout(),
          ),
        ],
      ),
      body: profileAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (profile) => ListView(
          padding: const EdgeInsets.all(20),
          children: [
            // Avatar + name
            Center(
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 40,
                    backgroundColor: const Color(0xFF00E676),
                    child: Text(
                      profile.username.substring(0, 1).toUpperCase(),
                      style: const TextStyle(fontSize: 32, color: Colors.black, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    profile.displayName ?? profile.username,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  Text('@${profile.username}', style: const TextStyle(color: Colors.white54)),
                  if (profile.rank != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '#${profile.rank} globally',
                        style: const TextStyle(color: Color(0xFF00E676), fontWeight: FontWeight.bold),
                      ),
                    ),
                ],
              ),
            ),

            const SizedBox(height: 28),

            // Stats grid
            Row(
              children: [
                _StatCard(label: 'Score', value: profile.totalScore.toString()),
                const SizedBox(width: 12),
                _StatCard(label: 'Tiles', value: profile.tilesCaptured.toString()),
                const SizedBox(width: 12),
                _StatCard(
                  label: 'Distance',
                  value: '${(profile.totalDistanceM / 1000).toStringAsFixed(1)}km',
                ),
              ],
            ),

            const SizedBox(height: 28),

            // Leaderboard section
            const Text(
              'Leaderboard',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            leaderboardAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Text('Could not load leaderboard: $e'),
              data: (data) {
                final entries = (data['entries'] as List?) ?? [];
                return Column(
                  children: entries.take(20).toList().asMap().entries.map((e) {
                    final entry = e.value as Map<String, dynamic>;
                    final rank = entry['rank'] as int;
                    final isMe = entry['user_id'] == profile.id;
                    return _LeaderboardRow(
                      rank: rank,
                      username: entry['username'] as String,
                      score: entry['total_score'] as int,
                      isMe: isMe,
                    );
                  }).toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  const _StatCard({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1A1A),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF00E676))),
            const SizedBox(height: 4),
            Text(label, style: const TextStyle(color: Colors.white54, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

class _LeaderboardRow extends StatelessWidget {
  final int rank;
  final String username;
  final int score;
  final bool isMe;
  const _LeaderboardRow({required this.rank, required this.username, required this.score, required this.isMe});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isMe ? const Color(0xFF1A3323) : const Color(0xFF1A1A1A),
        borderRadius: BorderRadius.circular(10),
        border: isMe ? Border.all(color: const Color(0xFF00E676), width: 1) : null,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 32,
            child: Text(
              '#$rank',
              style: TextStyle(
                color: rank <= 3 ? const Color(0xFF00E676) : Colors.white54,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Expanded(child: Text(username, style: const TextStyle(fontWeight: FontWeight.w500))),
          Text('$score pts', style: const TextStyle(color: Colors.white54)),
        ],
      ),
    );
  }
}
