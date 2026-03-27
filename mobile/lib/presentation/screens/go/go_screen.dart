import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/activity_provider.dart';

/// "Go" screen — shown before starting an activity.
/// Simple pre-flight checklist + big START button.
class GoScreen extends ConsumerStatefulWidget {
  const GoScreen({super.key});

  @override
  ConsumerState<GoScreen> createState() => _GoScreenState();
}

class _GoScreenState extends ConsumerState<GoScreen> {
  bool _locationReady = false;
  bool _checking = true;

  @override
  void initState() {
    super.initState();
    _checkLocation();
  }

  Future<void> _checkLocation() async {
    final locationSvc = ref.read(locationServiceProvider);
    final hasPermission = await locationSvc.requestPermission();
    final pos = hasPermission ? await locationSvc.getCurrentPosition() : null;
    if (mounted) {
      setState(() {
        _locationReady = pos != null;
        _checking = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final activityState = ref.watch(activityProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Ready to Go')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Pre-flight check',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 24),

            // Status indicators
            _CheckItem(
              label: 'Location permission',
              status: _checking ? _CheckStatus.loading : (_locationReady ? _CheckStatus.ok : _CheckStatus.error),
            ),
            const SizedBox(height: 12),
            _CheckItem(
              label: 'GPS signal',
              status: _checking ? _CheckStatus.loading : (_locationReady ? _CheckStatus.ok : _CheckStatus.warning),
            ),
            const SizedBox(height: 12),
            _CheckItem(
              label: 'Connected to server',
              status: _CheckStatus.ok, // optimistic for MVP; add ping check later
            ),

            const SizedBox(height: 12),

            // How it works
            const Divider(),
            const SizedBox(height: 16),
            const Text('How it works', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 12),
            const _Rule(icon: Icons.directions_walk, text: 'Move around your city'),
            const _Rule(icon: Icons.grid_on, text: 'Stay 30s in a tile to make it capturable'),
            const _Rule(icon: Icons.touch_app, text: 'Tap eligible tiles to capture them'),
            const _Rule(icon: Icons.star, text: 'Score = 100pts + dwell bonus per tile'),

            const Spacer(),

            if (activityState.error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  activityState.error!,
                  style: const TextStyle(color: Colors.red),
                  textAlign: TextAlign.center,
                ),
              ),

            ElevatedButton(
              onPressed: (_locationReady && !_checking && !activityState.isActive)
                  ? _startActivity
                  : null,
              child: const Text('START'),
            ),

            const SizedBox(height: 12),
            TextButton(
              onPressed: () => context.pop(),
              child: const Text('Cancel', style: TextStyle(color: Colors.white54)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _startActivity() async {
    await ref.read(activityProvider.notifier).start();
    if (mounted && ref.read(activityProvider).isActive) {
      context.go('/map');
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────

enum _CheckStatus { loading, ok, warning, error }

class _CheckItem extends StatelessWidget {
  final String label;
  final _CheckStatus status;
  const _CheckItem({required this.label, required this.status});

  @override
  Widget build(BuildContext context) {
    Widget icon;
    switch (status) {
      case _CheckStatus.loading:
        icon = const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2));
      case _CheckStatus.ok:
        icon = const Icon(Icons.check_circle, color: Color(0xFF00E676));
      case _CheckStatus.warning:
        icon = const Icon(Icons.warning, color: Colors.orange);
      case _CheckStatus.error:
        icon = const Icon(Icons.error, color: Colors.red);
    }
    return Row(children: [icon, const SizedBox(width: 12), Text(label)]);
  }
}

class _Rule extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Rule({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 20, color: const Color(0xFF00E676)),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: const TextStyle(color: Colors.white70))),
        ],
      ),
    );
  }
}
