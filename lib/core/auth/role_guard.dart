import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'auth_service.dart';
import '../models/user_model.dart';
import '../../routes/app_router.dart';

class RoleGuard extends StatelessWidget {
  final List<UserRole> allowedRoles;
  final Widget child;
  final Widget? fallback;

  const RoleGuard({
    super.key,
    required this.allowedRoles,
    required this.child,
    this.fallback,
  });

  @override
  Widget build(BuildContext context) {
    final authService = context.watch<AuthService>();
    final user = authService.currentUser;

    if (user == null || !allowedRoles.contains(user.role)) {
      return fallback ??
          Scaffold(
            appBar: AppBar(title: const Text('Accès restreint')),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.lock_outline, size: 64, color: Colors.amber),
                    const SizedBox(height: 16),
                    const Text(
                      'Accès non autorisé',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Votre rôle (${user?.roleDisplayName ?? "Inconnu"}) n\'a pas accès à cet espace.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: () async {
                        await authService.logout();
                        if (context.mounted) {
                          Navigator.of(context).pushNamedAndRemoveUntil(AppRouter.login, (route) => false);
                        }
                      },
                      child: const Text('Se déconnecter'),
                    ),
                  ],
                ),
              ),
            ),
          );
    }

    return child;
  }
}
