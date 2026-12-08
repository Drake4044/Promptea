import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/auth_service.dart';
import '../state/providers.dart';
import '../theme/app_theme.dart';
import 'widgets.dart';

/// Pantalla para confirmar el mail (cuentas creadas con mail y contraseña).
class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key, required this.email});
  final String email;

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  Timer? _poll;
  String? _message;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    // Revisa solo cada 4 segundos si ya tocaste el enlace del mail.
    _poll = Timer.periodic(const Duration(seconds: 4), (_) {
      ref.read(authServiceProvider).reload();
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _resend() async {
    setState(() => _sending = true);
    try {
      await ref.read(authServiceProvider).sendEmailVerification();
      if (mounted) setState(() => _message = 'Listo, te lo mandamos de nuevo.');
    } catch (e) {
      if (mounted) setState(() => _message = '$e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AccountScaffold(
      icon: Icons.mark_email_unread_outlined,
      title: 'Confirmá tu mail',
      text: 'Te mandamos un enlace a ${widget.email}. Tocalo y volvé: '
          'la app sigue sola. Si no lo ves, revisá la carpeta de spam.',
      children: [
        Pressable(
          child: SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(
              onPressed: () => ref.read(authServiceProvider).reload(),
              child: const Text('Ya lo confirmé'),
            ),
          ),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _sending ? null : _resend,
          child: const Text('Mandar el mail de nuevo'),
        ),
        TextButton(
          onPressed: () => ref.read(authServiceProvider).signOut(),
          child: const Text(
            'Usar otra cuenta',
            style: TextStyle(color: AppColors.textMuted),
          ),
        ),
        if (_message != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _message!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.success),
            ),
          ),
      ],
    );
  }
}

/// Elegir el nombre de usuario (único, se muestra sin @).
/// Aparece la primera vez, tanto con Google como con mail.
class UsernameScreen extends ConsumerStatefulWidget {
  const UsernameScreen({super.key, required this.uid, this.suggestion = ''});
  final String uid;
  final String suggestion;

  @override
  ConsumerState<UsernameScreen> createState() => _UsernameScreenState();
}

enum _Check { idle, checking, free, taken }

class _UsernameScreenState extends ConsumerState<UsernameScreen> {
  late final _name = TextEditingController(text: _suggest(widget.suggestion));
  final _service = UsernameService();
  Timer? _debounce;
  _Check _check = _Check.idle;
  String? _error;
  bool _saving = false;

  /// Sugiere un nombre a partir del nombre de Google o del mail.
  static String _suggest(String source) {
    final base = source.split('@').first.toLowerCase();
    final cleaned = base
        .replaceAll(RegExp(r'[áàä]'), 'a')
        .replaceAll(RegExp(r'[éèë]'), 'e')
        .replaceAll(RegExp(r'[íìï]'), 'i')
        .replaceAll(RegExp(r'[óòö]'), 'o')
        .replaceAll(RegExp(r'[úùü]'), 'u')
        .replaceAll('ñ', 'n')
        .replaceAll(RegExp(r'\s+'), '.')
        .replaceAll(RegExp(r'[^a-z0-9._]'), '');
    return cleaned.length > 20 ? cleaned.substring(0, 20) : cleaned;
  }

  @override
  void initState() {
    super.initState();
    if (_name.text.isNotEmpty) _onChanged(_name.text);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _name.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    final error = UsernameService.validate(value);
    setState(() {
      _error = value.isEmpty ? null : error;
      _check = _Check.idle;
    });
    if (error != null) return;
    setState(() => _check = _Check.checking);
    // Espera a que dejes de escribir para consultar si está libre.
    _debounce = Timer(const Duration(milliseconds: 450), () async {
      try {
        final free = await _service.isAvailable(value, widget.uid);
        if (!mounted || _name.text != value) return;
        setState(() => _check = free ? _Check.free : _Check.taken);
      } catch (_) {
        if (mounted) setState(() => _check = _Check.idle);
      }
    });
  }

  Future<void> _save() async {
    final value = _name.text;
    final error = UsernameService.validate(value);
    if (error != null || _check == _Check.taken) {
      setState(() => _error = error ?? 'Ese nombre ya está en uso.');
      return;
    }
    setState(() => _saving = true);
    try {
      await _service.claim(value, widget.uid);
      // Al guardarse, la app pasa sola a la pantalla principal.
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final Widget? status = switch (_check) {
      _Check.checking => const Padding(
          padding: EdgeInsets.all(14),
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      _Check.free => const Icon(Icons.check_circle, color: AppColors.success),
      _Check.taken => const Icon(Icons.cancel, color: AppColors.danger),
      _Check.idle => null,
    };

    return _AccountScaffold(
      icon: Icons.badge_outlined,
      title: 'Elegí tu nombre de usuario',
      text: 'Es único: nadie más puede usarlo. Letras, números, punto y '
          'guion bajo.',
      children: [
        TextField(
          controller: _name,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onChanged: _onChanged,
          onSubmitted: (_) => _save(),
          decoration: InputDecoration(
            labelText: 'Nombre de usuario',
            hintText: 'martin.castro',
            errorText: _error ??
                (_check == _Check.taken ? 'Ese nombre ya está en uso.' : null),
            helperText: _check == _Check.free ? '¡Está libre!' : null,
            helperStyle: const TextStyle(color: AppColors.success),
            suffixIcon: AnimatedSwitcher(
              duration: AppDurations.fast,
              child: status ?? const SizedBox.shrink(),
            ),
          ),
        ),
        const SizedBox(height: 18),
        Pressable(
          child: SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(
              onPressed: _saving || _check == _Check.taken ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Listo'),
            ),
          ),
        ),
        TextButton(
          onPressed: () => ref.read(authServiceProvider).signOut(),
          child: const Text(
            'Cerrar sesión',
            style: TextStyle(color: AppColors.textMuted),
          ),
        ),
      ],
    );
  }
}

class _AccountScaffold extends StatelessWidget {
  const _AccountScaffold({
    required this.icon,
    required this.title,
    required this.text,
    required this.children,
  });

  final IconData icon;
  final String title;
  final String text;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AnimatedBackdrop(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: Column(
                  children: [
                    SlideIn(
                      child: Container(
                        width: 84,
                        height: 84,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.blue900,
                          border: Border.all(color: AppColors.gold),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.gold.withValues(alpha: 0.25),
                              blurRadius: 24,
                            ),
                          ],
                        ),
                        child: Icon(icon, size: 40, color: AppColors.gold),
                      ),
                    ),
                    const SizedBox(height: 22),
                    SlideIn(
                      index: 1,
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SlideIn(
                      index: 2,
                      child: Text(
                        text,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          height: 1.4,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                    const SizedBox(height: 26),
                    ...children,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
