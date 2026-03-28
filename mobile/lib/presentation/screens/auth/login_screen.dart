import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../data/services/api_service.dart';
import '../../providers/auth_provider.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _serverUrlCtrl = TextEditingController(text: 'http://localhost:8000');
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  bool _showRegister = false;
  bool _showServerConfig = false;

  @override
  void initState() {
    super.initState();
    _loadSavedUrl();
  }

  Future<void> _loadSavedUrl() async {
    final saved = await ref.read(apiServiceProvider).getSavedServerUrl();
    if (mounted) _serverUrlCtrl.text = saved;
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authStateProvider);

    ref.listen(authStateProvider, (_, next) {
      if (next.isAuthenticated) context.go('/map');
    });

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 40),

              // Logo
              const Text(
                'CYCLER',
                style: TextStyle(
                  fontSize: 40,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF00E676),
                  letterSpacing: 6,
                ),
              ),
              const SizedBox(height: 4),
              const Text('Capture the world.', style: TextStyle(color: Colors.white54, fontSize: 16)),
              const SizedBox(height: 40),

              // ── Server URL (collapsible) ────────────────────────────────
              GestureDetector(
                onTap: () => setState(() => _showServerConfig = !_showServerConfig),
                child: Row(
                  children: [
                    const Icon(Icons.dns, size: 16, color: Colors.white38),
                    const SizedBox(width: 6),
                    Text(
                      _serverUrlCtrl.text,
                      style: const TextStyle(color: Colors.white38, fontSize: 12),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      _showServerConfig ? Icons.expand_less : Icons.expand_more,
                      size: 16,
                      color: Colors.white38,
                    ),
                  ],
                ),
              ),

              if (_showServerConfig) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _serverUrlCtrl,
                  keyboardType: TextInputType.url,
                  style: const TextStyle(fontSize: 13),
                  decoration: const InputDecoration(
                    hintText: 'http://192.168.1.100:8000',
                    labelText: 'URL do servidor',
                    helperText: 'IP do PC na rede Wi-Fi (ex: ipconfig no Windows)',
                    helperStyle: TextStyle(fontSize: 11),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _saveServerUrl,
                    child: const Text('Salvar URL', style: TextStyle(fontSize: 12)),
                  ),
                ),
              ],

              const SizedBox(height: 24),

              // ── Form ───────────────────────────────────────────────────
              if (_showRegister) ...[
                TextField(
                  controller: _usernameCtrl,
                  decoration: const InputDecoration(hintText: 'Username'),
                ),
                const SizedBox(height: 12),
              ],

              TextField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(hintText: 'Email'),
              ),
              const SizedBox(height: 12),

              TextField(
                controller: _passwordCtrl,
                obscureText: true,
                decoration: const InputDecoration(hintText: 'Senha (mín. 8 caracteres)'),
              ),

              if (authState.error != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.red.withOpacity(0.3)),
                  ),
                  child: Text(authState.error!, style: const TextStyle(color: Colors.red, fontSize: 13)),
                ),
              ],

              const SizedBox(height: 24),

              ElevatedButton(
                onPressed: authState.isLoading ? null : _submit,
                child: authState.isLoading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                      )
                    : Text(_showRegister ? 'Criar Conta' : 'Entrar'),
              ),

              const SizedBox(height: 16),

              Center(
                child: TextButton(
                  onPressed: () => setState(() => _showRegister = !_showRegister),
                  child: Text(
                    _showRegister
                        ? 'Já tem conta? Fazer login'
                        : 'Não tem conta? Registrar',
                    style: const TextStyle(color: Colors.white54),
                  ),
                ),
              ),
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _saveServerUrl() async {
    await ref.read(apiServiceProvider).setServerUrl(_serverUrlCtrl.text);
    if (mounted) {
      setState(() => _showServerConfig = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('URL do servidor salva'), duration: Duration(seconds: 1)),
      );
    }
  }

  Future<void> _submit() async {
    // Always save server URL before submitting
    await ref.read(apiServiceProvider).setServerUrl(_serverUrlCtrl.text);

    if (_showRegister) {
      await ref.read(authStateProvider.notifier).register(
            _usernameCtrl.text.trim(),
            _emailCtrl.text.trim(),
            _passwordCtrl.text,
          );
    } else {
      await ref.read(authStateProvider.notifier).login(
            _emailCtrl.text.trim(),
            _passwordCtrl.text,
          );
    }
  }

  @override
  void dispose() {
    _serverUrlCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _usernameCtrl.dispose();
    super.dispose();
  }
}
