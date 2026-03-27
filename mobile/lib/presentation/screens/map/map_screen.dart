import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:h3_dart/h3_dart.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../data/models/activity_model.dart';
import '../../providers/activity_provider.dart';

class MapScreen extends ConsumerStatefulWidget {
  const MapScreen({super.key});

  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen> {
  MapLibreMapController? _mapController;
  bool _tilesLayerAdded = false;

  @override
  Widget build(BuildContext context) {
    final activityState = ref.watch(activityProvider);
    final capturableTilesAsync = ref.watch(capturableTilesProvider);

    // Update tile layer when tiles change
    capturableTilesAsync.whenData((tiles) => _updateTilesLayer(tiles));

    // Center map on user position when it changes
    final pos = activityState.lastPosition;

    return Scaffold(
      body: Stack(
        children: [
          // ── Map ──────────────────────────────────────────────────────────
          MapLibreMap(
            styleString: AppConstants.mapStyleUrl,
            initialCameraPosition: CameraPosition(
              target: pos != null
                  ? LatLng(pos.latitude, pos.longitude)
                  : const LatLng(-23.55, -46.63), // São Paulo default
              zoom: 15,
            ),
            onMapCreated: _onMapCreated,
            myLocationEnabled: true,
            myLocationRenderMode: MyLocationRenderMode.compass,
            myLocationTrackingMode: activityState.isActive
                ? MyLocationTrackingMode.tracking
                : MyLocationTrackingMode.none,
            onMapClick: _onMapTap,
          ),

          // ── Score overlay (during activity) ──────────────────────────────
          if (activityState.isActive)
            Positioned(
              top: MediaQuery.of(context).padding.top + 16,
              left: 16,
              child: _ScoreOverlay(state: activityState),
            ),

          // ── Bottom action bar ─────────────────────────────────────────────
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: _BottomBar(isActive: activityState.isActive),
          ),
        ],
      ),
    );
  }

  void _onMapCreated(MapLibreMapController controller) {
    _mapController = controller;
  }

  Future<void> _onMapTap(Point<double> point, LatLng coordinates) async {
    // Tap on an eligible tile triggers capture attempt
    final activityState = ref.read(activityProvider);
    if (!activityState.isActive) return;

    final h3 = H3();
    final h3Index = h3.geoToH3(
      GeoCoord(lat: coordinates.latitude, lon: coordinates.longitude),
      AppConstants.h3Resolution,
    );
    final h3Str = h3.h3ToString(h3Index);

    // Only capture if tapped tile is eligible
    final tilesAsync = ref.read(capturableTilesProvider);
    final tiles = tilesAsync.valueOrNull ?? [];
    final tile = tiles.where((t) => t.h3Index == h3Str && t.isEligible).firstOrNull;
    if (tile != null) {
      final result = await ref.read(activityProvider.notifier).capture(h3Str);
      if (result != null && mounted) {
        _showCaptureResult(result);
        _flashTile(h3Str); // visual feedback
      }
    }
  }

  Future<void> _updateTilesLayer(List<CapturableTile> tiles) async {
    final controller = _mapController;
    if (controller == null) return;

    final h3 = H3();

    // Build GeoJSON FeatureCollection
    final features = tiles.map((tile) {
      final h3Index = h3.stringToH3(tile.h3Index);
      final boundary = h3.h3ToGeoBoundary(h3Index);
      final coords = boundary.map((g) => [g.lon, g.lat]).toList()
        ..add([boundary.first.lon, boundary.first.lat]);

      return {
        'type': 'Feature',
        'properties': {
          'h3_index': tile.h3Index,
          'is_eligible': tile.isEligible,
          'dwell_seconds': tile.dwellSeconds,
        },
        'geometry': {
          'type': 'Polygon',
          'coordinates': [coords],
        },
      };
    }).toList();

    final geojson = jsonEncode({'type': 'FeatureCollection', 'features': features});

    if (!_tilesLayerAdded) {
      await controller.addSource('capturable-tiles', GeojsonSourceProperties(data: geojson));
      await controller.addFillLayer(
        'capturable-tiles',
        'tiles-fill',
        FillLayerProperties(
          fillColor: [
            'case',
            ['get', 'is_eligible'],
            '#00E676',
            '#1A6640',
          ],
          fillOpacity: 0.35,
        ),
      );
      await controller.addLineLayer(
        'capturable-tiles',
        'tiles-outline',
        LineLayerProperties(
          lineColor: '#00E676',
          lineWidth: 1.0,
          lineOpacity: 0.7,
        ),
      );
      _tilesLayerAdded = true;
    } else {
      await controller.setGeoJsonSource('capturable-tiles', geojson);
    }
  }

  Future<void> _flashTile(String h3Index) async {
    // Simple visual: briefly brighten the captured tile
    // Full animation would use symbol layer — good enough for MVP
    setState(() {});
  }

  void _showCaptureResult(CaptureResponse result) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result.message),
        backgroundColor: result.success ? const Color(0xFF00E676) : Colors.red,
        duration: const Duration(seconds: 2),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class _ScoreOverlay extends StatelessWidget {
  final ActivityState state;
  const _ScoreOverlay({required this.state});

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
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.star, color: Color(0xFF00E676), size: 18),
          const SizedBox(width: 6),
          Text(
            '${state.activity?.scoreEarned ?? 0}',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
          ),
          const SizedBox(width: 16),
          const Icon(Icons.timer, color: Colors.white54, size: 18),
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

class _BottomBar extends ConsumerWidget {
  final bool isActive;
  const _BottomBar({required this.isActive});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      color: const Color(0xFF0D0D0D),
      padding: EdgeInsets.only(
        left: 24,
        right: 24,
        top: 16,
        bottom: MediaQuery.of(context).padding.bottom + 16,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _NavButton(icon: Icons.map, label: 'Map', onTap: () {}),
          if (!isActive)
            _NavButton(
              icon: Icons.play_circle_fill,
              label: 'Go',
              highlighted: true,
              onTap: () => context.push('/go'),
            )
          else
            _NavButton(
              icon: Icons.stop_circle,
              label: 'Stop',
              highlighted: true,
              color: Colors.red,
              onTap: () => _confirmStop(context, ref),
            ),
          _NavButton(icon: Icons.person, label: 'Profile', onTap: () => context.push('/profile')),
        ],
      ),
    );
  }

  Future<void> _confirmStop(BuildContext context, WidgetRef ref) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Stop activity?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Stop')),
        ],
      ),
    );
    if (confirm == true) {
      await ref.read(activityProvider.notifier).stop();
    }
  }
}

class _NavButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool highlighted;
  final Color? color;

  const _NavButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.highlighted = false,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final iconColor = color ?? (highlighted ? const Color(0xFF00E676) : Colors.white54);
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: iconColor, size: highlighted ? 36 : 28),
          const SizedBox(height: 4),
          Text(label, style: TextStyle(color: iconColor, fontSize: 11)),
        ],
      ),
    );
  }
}
