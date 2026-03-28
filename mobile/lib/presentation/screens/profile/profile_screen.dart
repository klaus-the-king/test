import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../providers/activity_provider.dart';

final localStatsProvider = FutureProvider.autoDispose<Map<String, int>>((ref) async {
  final prefs = await SharedPreferences.getInstance();
  return {
    'total_score': prefs.getInt('total_score') ?? 0,
    'tiles_captured': prefs.getInt('tiles_captured') ?? 0,
  };
});

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsAsync = ref.watch(localStatsProvider);
    final actState = ref.watch(activityProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Perfil')),
      body: statsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Erro: $e')),
        data: (stats) {
          final score = stats['total_score'] ?? 0;
          final tiles = stats['tiles_captured'] ?? 0;

          return ListView(
            padding: const EdgeInsets.all(24),
            children: [
              // Avatar
              Center(
                child: Column(
                  children: [
                    Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        color: const Color(0xFF00E676),
                        shape: BoxShape.circle,
                        boxShadow: const [
                          BoxShadow(
                              color: Color(0x4400E676),
                              blurRadius: 20,
                              spreadRadius: 4)
                        ],
                      ),
                      child: const Icon(Icons.person, size: 44, color: Colors.black),
                    ),
                    const SizedBox(height: 12),
                    const Text('Jogador Local',
                        style: TextStyle(
                            fontSize: 22, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    const Text('Modo offline',
                        style: TextStyle(color: Colors.white54, fontSize: 13)),
                  ],
                ),
              ),

              const SizedBox(height: 32),

              // Stats
              Row(
                children: [
                  _StatCard(
                      label: 'Score Total',
                      value: score.toString(),
                      icon: Icons.star),
                  const SizedBox(width: 12),
                  _StatCard(
                      label: 'Tiles',
                      value: tiles.toString(),
                      icon: Icons.grid_on),
                ],
              ),

              const SizedBox(height: 12),

              if (actState.isActive) ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1A3323),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF00E676), width: 1),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.radio_button_checked,
                          color: Color(0xFF00E676), size: 16),
                      const SizedBox(width: 8),
                      Text(
                        'Atividade em andamento  •  ${actState.activityScore} pts  •  ${actState.capturedCount} tiles',
                        style: const TextStyle(
                            color: Color(0xFF00E676), fontSize: 13),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],

              const SizedBox(height: 8),

              // Reset button
              OutlinedButton.icon(
                onPressed: () => _confirmReset(context, ref),
                icon: const Icon(Icons.delete_outline,
                    color: Colors.white38, size: 18),
                label: const Text('Resetar progresso',
                    style: TextStyle(color: Colors.white38)),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFF333333)),
                  minimumSize: const Size(double.infinity, 44),
                ),
              ),

              const SizedBox(height: 32),

              // How to play
              const Text('Como jogar',
                  style: TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              const _Tip(icon: Icons.play_circle, text: 'Toque em GO no mapa'),
              const _Tip(
                  icon: Icons.directions_walk,
                  text: 'Caminhe e fique 30s em um tile'),
              const _Tip(
                  icon: Icons.touch_app,
                  text: 'Tile verde = toque para capturar'),
              const _Tip(
                  icon: Icons.star, text: 'Cada tile vale 100+ pontos'),
            ],
          );
        },
      ),
    );
  }

  Future<void> _confirmReset(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1A),
        title: const Text('Resetar progresso?'),
        content: const Text('Isso apagará seu score e tiles capturados.',
            style: TextStyle(color: Colors.white54)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Resetar')),
        ],
      ),
    );
    if (ok == true) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('total_score');
      await prefs.remove('tiles_captured');
      ref.invalidate(localStatsProvider);
    }
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  const _StatCard(
      {required this.label, required this.value, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 20),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1A1A),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Icon(icon, color: const Color(0xFF00E676), size: 22),
            const SizedBox(height: 8),
            Text(value,
                style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF00E676))),
            const SizedBox(height: 4),
            Text(label,
                style:
                    const TextStyle(color: Colors.white54, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

class _Tip extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Tip({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, color: const Color(0xFF00E676), size: 18),
          const SizedBox(width: 10),
          Text(text, style: const TextStyle(color: Colors.white70)),
        ],
      ),
    );
  }
}
