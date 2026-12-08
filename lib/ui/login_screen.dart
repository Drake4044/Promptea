import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/providers.dart';
import '../theme/app_theme.dart';
import 'widgets.dart';

/// Entrar con Google o con mail y contraseña (también crear cuenta y
/// recuperar la contraseña).
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.error});
  final String? error;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _creating = false; // false = entrar, true = crear cuenta
  bool _loading = false;
  bool _showPassword = false;
  String? _error;
  String? _info;

  @override
  void initState() {
    super.initState();
    _error = widget.error;
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _submit() {
    final email = _email.text.trim();
    final password = _password.text;
    if (email.isEmpty || password.isEmpty) {
      setState(() => _error = 'Completá tu mail y tu contraseña.');
      return;
    }
    final auth = ref.read(authServiceProvider);
    _run(() => _creating
        ? auth.signUpWithEmail(email, password)
        : auth.signInWithEmail(email, password));
  }

  void _forgot() {
    final email = _email.text.trim();
    if (email.isEmpty) {
      setState(() => _error = 'Escribí tu mail y volvé a tocar '
          '"¿Olvidaste tu contraseña?".');
      return;
    }
    _run(() async {
      await ref.read(authServiceProvider).sendPasswordReset(email);
      if (mounted) {
        setState(() => _info = 'Te mandamos un mail a $email para cambiar '
            'la contraseña. Revisá también la carpeta de spam.');
      }
    });
  }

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
                child: AutofillGroup(
                  child: Column(
                    children: [
                      const SlideIn(child: PrompteaLogo(size: 96)),
                      const SizedBox(height: 20),
                      const SlideIn(
                        index: 2,
                        child: Text(
                          'Promptea',
                          style: TextStyle(
                            fontSize: 36,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      const SlideIn(
                        index: 3,
                        child: Text(
                          'Ordená tus tareas.\nConvertilas en prompts perfectos.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15,
                            height: 1.4,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                      const SizedBox(height: 32),
                      SlideIn(
                        index: 4,
                        child: Pressable(
                          child: SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: FilledButton.icon(
                              onPressed: _loading
                                  ? null
                                  : () => _run(ref
                                      .read(authServiceProvider)
                                      .signInWithGoogle),
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: Colors.black87,
                                side: const BorderSide(color: AppColors.gold),
                              ),
                              icon: const Text(
                                'G',
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.blue500,
                                ),
                              ),
                              label: const Text('Continuar con Google'),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),
                      const Row(
                        children: [
                          Expanded(child: Divider()),
                          Padding(
                            padding: EdgeInsets.symmetric(horizontal: 12),
                            child: Text(
                              'o con tu mail',
                              style: TextStyle(color: AppColors.textMuted),
                            ),
                          ),
                          Expanded(child: Divider()),
                        ],
                      ),
                      const SizedBox(height: 18),
                      SlideIn(
                        index: 5,
                        child: TextField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Mail',
                            prefixIcon: Icon(Icons.mail_outline),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SlideIn(
                        index: 6,
                        child: TextField(
                          controller: _password,
                          obscureText: !_showPassword,
                          autofillHints: [
                            _creating
                                ? AutofillHints.newPassword
                                : AutofillHints.password,
                          ],
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _submit(),
                          decoration: InputDecoration(
                            labelText: 'Contraseña',
                            helperText:
                                _creating ? 'Mínimo 6 caracteres.' : null,
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              tooltip: _showPassword ? 'Ocultar' : 'Mostrar',
                              icon: Icon(_showPassword
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined),
                              onPressed: () => setState(
                                  () => _showPassword = !_showPassword),
                            ),
                          ),
                        ),
                      ),
                      if (!_creating)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: _loading ? null : _forgot,
                            child: const Text('¿Olvidaste tu contraseña?'),
                          ),
                        )
                      else
                        const SizedBox(height: 16),
                      Pressable(
                        child: SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: FilledButton(
                            onPressed: _loading ? null : _submit,
                            child: _loading
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(_creating ? 'Crear cuenta' : 'Entrar'),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: _loading
                            ? null
                            : () => setState(() {
                                  _creating = !_creating;
                                  _error = null;
                                  _info = null;
                                }),
                        child: Text(
                          _creating
                              ? '¿Ya tenés cuenta? Entrá'
                              : '¿No tenés cuenta? Creala',
                          style: const TextStyle(color: AppColors.gold),
                        ),
                      ),
                      AnimatedSize(
                        duration: AppDurations.normal,
                        child: _error == null && _info == null
                            ? const SizedBox(width: double.infinity)
                            : Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(
                                  _error ?? _info!,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: _error != null
                                        ? AppColors.danger
                                        : AppColors.success,
                                  ),
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
