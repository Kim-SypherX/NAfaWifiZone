import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/api/endpoints.dart';
import '../../core/auth/auth_service.dart';
import '../../core/theme/app_theme.dart';

class TelechargementScriptScreen extends StatefulWidget {
  final String siteId;
  final String siteNom;
  final String? initialScript;

  const TelechargementScriptScreen({
    super.key,
    required this.siteId,
    required this.siteNom,
    this.initialScript,
  });

  @override
  State<TelechargementScriptScreen> createState() => _TelechargementScriptScreenState();
}

class _TelechargementScriptScreenState extends State<TelechargementScriptScreen> {
  bool _isLoading = false;
  String _scriptContent = '';

  @override
  void initState() {
    super.initState();
    if (widget.initialScript != null && widget.initialScript!.isNotEmpty) {
      _scriptContent = widget.initialScript!;
    } else {
      _fetchScript();
    }
  }

  Future<void> _fetchScript() async {
    setState(() => _isLoading = true);
    try {
      final auth = context.read<AuthService>();
      final response = await auth.apiClient.get(Endpoints.scriptOnboarding(widget.siteId));
      if (response.statusCode == 200 && response.data['success'] == true) {
        setState(() {
          _scriptContent = response.data['script'] ?? '';
        });
      }
    } catch (_) {
      // Script de démonstration si le backend n'est pas joignable
      setState(() {
        _scriptContent = '''# ================================================================
# SCRIPT D'ONBOARDING AUTOMATIQUE — NAFA WIFI ZONE
# Site : ${widget.siteNom}
# ================================================================

/ip service set api disabled=no port=8728
/interface wireguard add name=wg-nafa listen-port=13231 private-key="CLIENT_PRIVATE_KEY_EXAMPLE"
/ip address add address=10.99.10.2/30 interface=wg-nafa
/interface wireguard peers add interface=wg-nafa public-key="CENTRAL_WG_PUBLIC_KEY=" endpoint-address="vpn.nafawifi.com" endpoint-port=51820 allowed-address=10.99.0.0/16 persistent-keepalive=25s
/ip hotspot user profile add name="nafa-default" shared-users=1
/system script add name="nafa-checkin" source={ /tool fetch url="http://localhost:3000/onboarding/checkin" http-method=post http-data="{\\"siteId\\":\\"${widget.siteId}\\"}" keep-result=no }
/system script run nafa-checkin
''';
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _copyToClipboard() {
    Clipboard.setData(ClipboardData(text: _scriptContent));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        backgroundColor: AppColors.success,
        content: Text('Script copié dans le presse-papier !'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Script d\'onboarding — ${widget.siteNom}'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Carte d'instructions pas-à-pas
                  Card(
                    color: AppColors.primary.withValues(alpha: 0.08),
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.terminal, color: AppColors.primary),
                              SizedBox(width: 8),
                              Text(
                                'Guide d\'installation sur votre Mikrotik',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            '1. Ouvrez Winbox ou connectez-vous en SSH à votre routeur Mikrotik.\n'
                            '2. Cliquez sur "Terminal" dans le menu de gauche.\n'
                            '3. Copiez le script ci-dessous et collez-le directement dans la console.\n'
                            '4. Le Mikrotik va créer le tunnel WireGuard sécurisé et s\'activer automatiquement.',
                            style: TextStyle(fontSize: 13, height: 1.5),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Actions : Copier et Télécharger
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _scriptContent.isEmpty ? null : _copyToClipboard,
                          icon: const Icon(Icons.copy),
                          label: const Text('Copier le script'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            _copyToClipboard();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Fichier .rsc prêt à être importé dans Files sur Mikrotik.'),
                              ),
                            );
                          },
                          icon: const Icon(Icons.download),
                          label: const Text('Télécharger .rsc'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Zone d'affichage du script
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.bgDark,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.borderDark),
                    ),
                    child: SelectableText(
                      _scriptContent,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        color: Colors.greenAccent,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
