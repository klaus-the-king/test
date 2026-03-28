import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import '../../../data/services/local_game_service.dart';
import '../../providers/activity_provider.dart';

class MapScreen extends ConsumerStatefulWidget {
  const MapScreen({super.key});

  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen> {
  final _mapController = MapController();
  bool _following = true;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(activityProvider);
    final pos = state.lastPosition;

    // Follow user when active
    if (_following && pos != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          _mapController.move(LatLng(pos.latitude, pos.longitude), _mapController.camera.zoom);
        } catch (_) {}
      });
    }

    return Scaffold(
      body: Stack(
        children: [
          // ── Map ─────────────────────────────────────────────────────────
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: pos != null
                  ? LatLng(pos.latitude, pos.longitude)
                  : const LatLng(-23.55, -46.63),
              initialZoom: 16,
              onPositionChanged: (_, hasGesture) {
                if (hasGesture && _following) {
                  setState(() => _following = false);
                }
              },
            ),
            children: [
              // Base map (OpenStreetMap)
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.cycler.app',
                tileBuilder: _darkTileBuilder,
              ),

              // H3 tiles layer
              PolygonLayer(
                polygons: state.nearbyTiles.map(_tileToPolygon).toList(),
              ),

              // User position dot
              if (pos != null)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: LatLng(pos.latitude, pos.longitude),
                      width: 20,
                      height: 20,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF00E676),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                          boxShadow: const [
                            BoxShadow(color: Color(0x8800E676), blurRadius: 8, spreadRadius: 4)
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),

          // ── Score overlay ────────────────────────────────────────────────
          if (state.isActive)
            Positioned(
              top: MediaQuery.of(context).padding.top + 16,
              left: 16,
              right: 16,
              child: _ScoreBar(state: state),
            ),

          // ── Re-center button ─────────────────────────────────────────────
          if (!_following)
            Positioned(
              bottom: 100,
              right: 16,
              child: FloatingActionButton.small(
                onPressed: () => setState(() => _following = true),
                backgroundColor: const Color(0xFF1A1A1A),
                child: const Icon(Icons.my_location, color: Color(0xFF00E676)),
              ),
            ),

          // ── Bottom bar ───────────────────────────────────────────────────
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: _BottomBar(state: state),
          ),
        ],
      ),
    );
  }

  Polygon _tileToPolygon(LocalTile tile) {
    final points = tile.boundary
        .map((coords) => LatLng(coords[0], coords[1]))
        .toList();

    Color fill;
    Color border;

    if (tile.isCaptured) {
      fill = const Color(0x8800E676);
      border = const Color(0xFF00E676);
    } else if (tile.isEligible) {
      fill = const Color(0x6600E676);
      border = const Color(0xFF00E676);
    } else if (tile.dwellSeconds > 0) {
      // In progress — show partial fill based on dwell
      const minDwell = 30;
      final pct = (tile.dwellSeconds / minDwell).clamp(0.0, 1.0);
      final alpha = (pct * 80).toInt();
      fill = Color.fromARGB(alpha, 0, 230, 118);
      border = const Color(0x4400E676);
    } else {
      fill = const Color(0x1500E676);
      border = const Color(0x2200E676);
    }

    return Polygon(
      points: points,
      color: fill,
      borderColor: border,
      borderStrokeWidth: tile.isEligible || tile.isCaptured ? 1.5 : 0.5,
    );
  }

  Widget _darkTileBuilder(BuildContext context, Widget tileWidget, TileImage tile) {
    return ColorFiltered(
      colorFilter: const ColorFilter.matrix([
        -0.9, 0, 0, 0, 255,
        0, -0.9, 0, 0, 255,
        0, 0, -0.9, 0, 255,
        0, 0, 0, 1, 0,
      ]),
      child: tileWidget,
    );
  }

  void _onTileTapped(LocalTile tile) {
    if (!ref.read(activityProvider).isActive) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Toque em GO para iniciar uma atividade'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    final result = ref.read(activityProvider.notifier).capture(tile.h3Index);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result.message),
        backgroundColor: result.success ? const Color(0xFF00E676) : const Color(0xFF333333),
        duration: const Duration(seconds: 2),
      ),
    );
  }
}

// ── Score bar ─────────────────────────────────────────────────────────────────

class _ScoreBar extends StatelessWidget {
  final ActivityState state;
  const _ScoreBar({required this.state});

  @override
  Widget build(BuildContext context) {
    final mins = state.elapsedSeconds ~/ 60;
    final secs = state.elapsedSeconds % 60;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.black87,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.star, color: Color(0xFF00E676), size: 18),
          const SizedBox(width: 6),
          Text(
            '${state.activityScore}',
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
          ),
          const SizedBox(width: 4),
          const Text('pts', style: TextStyle(color: Colors.white54, fontSize: 12)),
          const Spacer(),
          const Icon(Icons.grid_on, color: Colors.white54, size: 16),
          const SizedBox(width: 4),
          Text('${state.capturedCount}',
              style: const TextStyle(color: Colors.white70, fontSize: 14)),
          const SizedBox(width: 16),
          const Icon(Icons.timer, color: Colors.white54, size: 16),
          const SizedBox(width: 4),
          Text(
            '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}',
            style: const TextStyle(color: Colors.white70, fontSize: 14),
          ),
        ],
      ),
    );
  }
}

// ── Bottom bar ────────────────────────────────────────────────────────────────

class _BottomBar extends ConsumerWidget {
  final ActivityState state;
  const _BottomBar({required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF0D0D0D),
        border: Border(top: BorderSide(color: Color(0xFF222222))),
      ),
      padding: EdgeInsets.only(
        left: 24,
        right: 24,
        top: 16,
        bottom: MediaQuery.of(context).padding.bottom + 16,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _NavBtn(icon: Icons.map, label: 'Mapa', onTap: () {}),
          if (!state.isActive)
            _NavBtn(
              icon: Icons.play_circle_fill,
              label: 'GO',
              highlighted: true,
              onTap: () => ref.read(activityProvider.notifier).start(),
            )
          else
            _NavBtn(
              icon: Icons.stop_circle,
              label: 'Stop',
              highlighted: true,
              color: Colors.redAccent,
              onTap: () => _confirmStop(context, ref),
            ),
          _NavBtn(
            icon: Icons.person,
            label: 'Perfil',
            onTap: () => context.push('/profile'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmStop(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1A),
        title: const Text('Encerrar atividade?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Encerrar')),
        ],
      ),
    );
    if (ok == true) {
      final summary = await ref.read(activityProvider.notifier).stop();
      if (context.mounted) _showSummary(context, summary);
    }
  }

  void _showSummary(BuildContext context, LocalActivitySummary summary) {
    final mins = summary.durationS ~/ 60;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1A),
        title: const Text('Atividade encerrada!',
            style: TextStyle(color: Color(0xFF00E676))),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _SumRow(icon: Icons.star, label: 'Score', value: '${summary.scoreEarned} pts'),
            _SumRow(icon: Icons.grid_on, label: 'Tiles', value: '${summary.tilesCaptured}'),
            _SumRow(
                icon: Icons.timer,
                label: 'Tempo',
                value: '${mins}min ${summary.durationS % 60}s'),
          ],
        ),
        actions: [
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK')),
        ],
      ),
    );
  }
}

class _SumRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _SumRow({required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, color: const Color(0xFF00E676), size: 20),
          const SizedBox(width: 10),
          Text(label, style: const TextStyle(color: Colors.white54)),
          const Spacer(),
          Text(value,
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

class _NavBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool highlighted;
  final Color? color;

  const _NavBtn({
    required this.icon,
    required this.label,
    required this.onTap,
    this.highlighted = false,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? (highlighted ? const Color(0xFF00E676) : Colors.white54);
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: c, size: highlighted ? 40 : 26),
          const SizedBox(height: 4),
          Text(label, style: TextStyle(color: c, fontSize: 11)),
        ],
      ),
    );
  }
}
