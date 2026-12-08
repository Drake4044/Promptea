import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'state/providers.dart';
import 'theme/app_theme.dart';
import 'ui/account_screens.dart';
import 'ui/home_screen.dart';
import 'ui/intro_overlay.dart';
import 'ui/login_screen.dart';
import 'ui/widgets.dart';

class PrompteaApp extends StatelessWidget {
  const PrompteaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Promptea',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      // Animación de entrada encima de todo, solo al abrir la app.
      builder: (context, child) =>
          IntroOverlay(child: child ?? const SizedBox.shrink()),
      home: const _AuthGate(),
    );
  }
}

/// Muestra el login o la app según haya sesión.
class _AuthGate extends ConsumerWidget {
  const _AuthGate();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userProvider);
    final Widget child = user.when(
      loading: () => const _Splash(key: ValueKey('splash')),
      error: (e, _) => LoginScreen(key: const ValueKey('login'), error: '$e'),
      data: (u) {
        // 1. Sin sesión: entrar con Google o mail.
        if (u == null) return const LoginScreen(key: ValueKey('login'));
        // 2. Cuenta de mail sin confirmar.
        if (!u.emailVerified) {
          return VerifyEmailScreen(key: ValueKey('verify-${u.uid}'), email: u.email);
        }
        // 3. Sin nombre de usuario: elegirlo (Google o mail).
        final username = ref.watch(usernameProvider);
        return username.when(
          loading: () => const _Splash(key: ValueKey('splash')),
          error: (e, _) => HomeScreen(key: ValueKey('home-${u.uid}')),
          data: (name) => name == null
              ? UsernameScreen(
                  key: ValueKey('username-${u.uid}'),
                  uid: u.uid,
                  suggestion: u.name.isNotEmpty ? u.name : u.email,
                )
              : HomeScreen(key: ValueKey('home-${u.uid}')),
        );
      },
    );
    return AnimatedSwitcher(duration: AppDurations.slow, child: child);
  }
}

class _Splash extends StatelessWidget {
  const _Splash({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: AnimatedBackdrop(child: Center(child: PrompteaLogo())),
    );
  }
}
