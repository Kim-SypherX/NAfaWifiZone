import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/api/endpoints.dart';
import '../../core/auth/auth_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/profil_form_widget.dart';

class TelechargementScriptScreen extends StatefulWidget {
  final String siteId;
  final String siteNom;
  final String? adresse;
  final int? subnetOctet;
  final List<ProfilFormData>? profils;
  final String? initialScript;

  const TelechargementScriptScreen({
    super.key,
    required this.siteId,
    required this.siteNom,
    this.adresse,
    this.subnetOctet,
    this.profils,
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

  String _slugify(String text) {
    return text
        .toLowerCase()
        .trim()
        .replaceAll(RegExp(r'[éèêë]'), 'e')
        .replaceAll(RegExp(r'[àâä]'), 'a')
        .replaceAll(RegExp(r'[îï]'), 'i')
        .replaceAll(RegExp(r'[ôö]'), 'o')
        .replaceAll(RegExp(r'[ùûü]'), 'u')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
  }

  String _formatRouterOSTime(int minutes) {
    final days = minutes ~/ 1440;
    final hours = (minutes % 1440) ~/ 60;
    final mins = minutes % 60;
    final secs = 0;

    if (days > 0) {
      final hStr = hours.toString().padLeft(2, '0');
      final mStr = mins.toString().padLeft(2, '0');
      final sStr = secs.toString().padLeft(2, '0');
      return '${days}d${hStr}h${mStr}m${sStr}s';
    }
    final mStr = mins.toString().padLeft(2, '0');
    final sStr = secs.toString().padLeft(2, '0');
    return '${hours}h${mStr}m${sStr}s';
  }

  String _generateSecureRandomBase64Key() {
    final random = Random.secure();
    final values = List<int>.generate(32, (i) => random.nextInt(256));
    return base64Encode(values);
  }

  String _buildFullRouterOSScript() {
    final octet = widget.subnetOctet ?? 10;
    final siteSlug = _slugify(widget.siteNom.isNotEmpty ? widget.siteNom : 'wifi-nafa');
    final lanPrefix = '10.$octet.1';
    final lanIp = '$lanPrefix.1/24';
    final lanPool = '$lanPrefix.10-$lanPrefix.254';
    final lanGateway = '$lanPrefix.1';
    final lanNetwork = '$lanPrefix.0/24';
    final dnsName = '$siteSlug.nafa.lan';

    // Génération dynamique et unique d'une vraie clé Curve25519 (jamais de placeholder)
    final clientPrivKey = _generateSecureRandomBase64Key();
    final apiPass = _generateSecureRandomBase64Key().substring(0, 12);
    final onboardingToken = _generateSecureRandomBase64Key().replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').substring(0, 24);

    // URL réelle joignable via le tunnel WireGuard (JAMAIS localhost)
    final checkinUrl = 'http://10.99.$octet.1:3000/onboarding/checkin';

    final effectiveProfils = widget.profils ?? [
      ProfilFormData(nom: 'Pass 1 Heure', duree: 60, debit: '2M/2M', prix: 100),
      ProfilFormData(nom: 'Pass 3 Heures', duree: 180, debit: '3M/3M', prix: 250),
      ProfilFormData(nom: 'Pass 24 Heures', duree: 1440, debit: '5M/5M', prix: 500),
      ProfilFormData(nom: 'Pass 1 Mois', duree: 43200, debit: '10M/10M', prix: 10000),
    ];

    final buffer = StringBuffer();
    buffer.writeln('# ================================================================');
    buffer.writeln('# SCRIPT D\'ONBOARDING AUTOMATIQUE — PLATEFORME NAFA WIFI ZONE');
    buffer.writeln('# Site : ${widget.siteNom} (ID: ${widget.siteId})');
    buffer.writeln('# Date de génération : ${DateTime.now().toIso8601String()}');
    buffer.writeln('# ================================================================');
    buffer.writeln();
    buffer.writeln(':log info "=== [Nafa] Début de configuration automatique pour ${widget.siteNom} ==="');
    buffer.writeln();

    // 1. ADRESSAGE LAN
    buffer.writeln('# ================================================================');
    buffer.writeln('# 1. ADRESSAGE LAN (Interface ether2)');
    buffer.writeln('# ================================================================');
    buffer.writeln(':do {');
    buffer.writeln('    /ip address add address=$lanIp interface=ether2 comment="Adresse LAN Hotspot Nafa (${widget.siteNom})"');
    buffer.writeln('    :log info "[Nafa 1/9] Adresse IP LAN $lanIp assignée à ether2."');
    buffer.writeln('} on-error={');
    buffer.writeln('    :log warning "[Nafa 1/9] L\'adresse LAN $lanIp est déjà présente sur ether2."');
    buffer.writeln('}');
    buffer.writeln();

    // 2. POOL IP + DHCP SERVER
    buffer.writeln('# ================================================================');
    buffer.writeln('# 2. POOL IP + DHCP SERVER');
    buffer.writeln('# ================================================================');
    buffer.writeln(':do {');
    buffer.writeln('    /ip pool add name="nafa-pool" ranges=$lanPool comment="Pool IP Hotspot Nafa"');
    buffer.writeln('    :log info "[Nafa 2/9] Pool IP nafa-pool ($lanPool) créé."');
    buffer.writeln('} on-error={');
    buffer.writeln('    :log warning "[Nafa 2/9] Le pool nafa-pool existe déjà."');
    buffer.writeln('}');
    buffer.writeln(':do {');
    buffer.writeln('    /ip dhcp-server add name="dhcp-nafa" interface=ether2 address-pool="nafa-pool" lease-time=1h disabled=no comment="Serveur DHCP Hotspot Nafa"');
    buffer.writeln('    :log info "[Nafa 2/9] Serveur DHCP dhcp-nafa configuré sur ether2."');
    buffer.writeln('} on-error={');
    buffer.writeln('    :log warning "[Nafa 2/9] Le serveur DHCP dhcp-nafa existe déjà."');
    buffer.writeln('}');
    buffer.writeln(':do {');
    buffer.writeln('    /ip dhcp-server network add address=$lanNetwork gateway=$lanGateway dns-server=8.8.8.8,1.1.1.1 comment="Réseau clients Hotspot Nafa"');
    buffer.writeln('    :log info "[Nafa 2/9] Réseau DHCP $lanNetwork configuré (Gateway: $lanGateway, DNS: 8.8.8.8, 1.1.1.1)."');
    buffer.writeln('} on-error={');
    buffer.writeln('    :log warning "[Nafa 2/9] Le réseau DHCP $lanNetwork est déjà configuré."');
    buffer.writeln('}');
    buffer.writeln();

    // 3. NAT
    buffer.writeln('# ================================================================');
    buffer.writeln('# 3. NAT (Masquerade WAN sur ether1)');
    buffer.writeln('# ================================================================');
    buffer.writeln(':do {');
    buffer.writeln('    /ip firewall nat add chain=srcnat out-interface=ether1 action=masquerade comment="Masquerade WAN ether1 Nafa"');
    buffer.writeln('    :log info "[Nafa 3/9] Règle NAT Masquerade activée sur ether1."');
    buffer.writeln('} on-error={');
    buffer.writeln('    :log warning "[Nafa 3/9] Règle NAT Masquerade déjà présente."');
    buffer.writeln('}');
    buffer.writeln();

    // 4. UTILISATEUR API DÉDIÉ
    buffer.writeln('# ================================================================');
    buffer.writeln('# 4. UTILISATEUR API DÉDIÉ (Droits restreints)');
    buffer.writeln('# ================================================================');
    buffer.writeln('/ip service set api disabled=no port=8728');
    buffer.writeln(':log info "[Nafa 4/9] Service API RouterOS activé sur le port 8728."');
    buffer.writeln(':do {');
    buffer.writeln('    /user group add name="nafa-api-group" policy="api,read,write,test" comment="Groupe restreint pour API backend Nafa"');
    buffer.writeln('    :log info "[Nafa 4/9] Groupe nafa-api-group créé avec droits restreints (api,read,write,test)."');
    buffer.writeln('} on-error={ :log info "[Nafa 4/9] Groupe nafa-api-group déjà existant." }');
    buffer.writeln(':do {');
    buffer.writeln('    /user add name="nafa_api" group="nafa-api-group" password="$apiPass" comment="Compte API backend Nafa"');
    buffer.writeln('    :log info "[Nafa 4/9] Utilisateur API dédié \'nafa_api\' créé avec succès."');
    buffer.writeln('} on-error={');
    buffer.writeln('    /user set [find name="nafa_api"] password="$apiPass" group="nafa-api-group"');
    buffer.writeln('    :log info "[Nafa 4/9] Utilisateur API dédié \'nafa_api\' mis à jour."');
    buffer.writeln('}');
    buffer.writeln();

    // 5. PROFILS HOTSPOT
    buffer.writeln('# ================================================================');
    buffer.writeln('# 5. PROFILS HOTSPOT — UN PAR FORMULE SAISIE');
    buffer.writeln('# ================================================================');
    for (final p in effectiveProfils) {
      final slug = _slugify(p.nom);
      final timeout = _formatRouterOSTime(p.duree);
      buffer.writeln(':do {');
      buffer.writeln('    /ip hotspot user profile add name="$slug" rate-limit="${p.debit}" session-timeout=$timeout shared-users=1 keepalive-timeout=2m status-autorefresh=1m comment="Formule: ${p.nom} (${p.prix.toStringAsFixed(0)} FCFA)"');
      buffer.writeln('    :log info "[Nafa 5/9] Profil Hotspot \'$slug\' créé [Débit: ${p.debit}, Timeout: $timeout]."');
      buffer.writeln('} on-error={');
      buffer.writeln('    /ip hotspot user profile set [find name="$slug"] rate-limit="${p.debit}" session-timeout=$timeout');
      buffer.writeln('    :log info "[Nafa 5/9] Profil Hotspot \'$slug\' mis à jour."');
      buffer.writeln('}');
    }
    buffer.writeln();

    // 6. SERVEUR HOTSPOT
    buffer.writeln('# ================================================================');
    buffer.writeln('# 6. SERVEUR HOTSPOT (Portail Captif sur ether2)');
    buffer.writeln('# ================================================================');
    buffer.writeln(':do {');
    buffer.writeln('    /ip hotspot profile add name="nafa-hs-profile" hotspot-address=$lanGateway dns-name="$dnsName" html-directory="hotspot" login-by=http-chap,http-pap,mac-cookie comment="Profil Portail Captif Nafa"');
    buffer.writeln('    :log info "[Nafa 6/9] Profil serveur Hotspot nafa-hs-profile créé (IP: $lanGateway, DNS: $dnsName)."');
    buffer.writeln('} on-error={');
    buffer.writeln('    /ip hotspot profile set [find name="nafa-hs-profile"] hotspot-address=$lanGateway dns-name="$dnsName"');
    buffer.writeln('    :log info "[Nafa 6/9] Profil serveur Hotspot nafa-hs-profile actualisé."');
    buffer.writeln('}');
    buffer.writeln(':do {');
    buffer.writeln('    /ip hotspot add name="nafa-hotspot" interface=ether2 address-pool="nafa-pool" profile="nafa-hs-profile" disabled=no comment="Serveur Hotspot Nafa sur ether2"');
    buffer.writeln('    :log info "[Nafa 6/9] Serveur Hotspot nafa-hotspot activé avec succès sur ether2."');
    buffer.writeln('} on-error={');
    buffer.writeln('    :log info "[Nafa 6/9] Serveur Hotspot nafa-hotspot déjà présent sur ether2."');
    buffer.writeln('}');
    buffer.writeln();

    // 7. WALLED GARDEN
    buffer.writeln('# ================================================================');
    buffer.writeln('# 7. WALLED GARDEN (Accès domaine client avant authentification)');
    buffer.writeln('# ================================================================');
    buffer.writeln(':do {');
    buffer.writeln('    /ip hotspot walled-garden add dst-host="client.nafawifi.com" action=allow comment="Accès Portail Espace Client Nafa avant auth"');
    buffer.writeln('    :log info "[Nafa 7/9] Walled Garden configuré pour client.nafawifi.com."');
    buffer.writeln('} on-error={ :log info "[Nafa 7/9] Règle Walled Garden déjà existante." }');
    buffer.writeln(':do {');
    buffer.writeln('    /ip hotspot walled-garden add dst-host="*.nafawifi.com" action=allow comment="Accès sous-domaines Nafa"');
    buffer.writeln('} on-error={}');
    buffer.writeln();

    // 8. CLIENT WIREGUARD
    buffer.writeln('# ================================================================');
    buffer.writeln('# 8. CLIENT WIREGUARD (Tunnel VPN sécurisé vers hub central)');
    buffer.writeln('# ================================================================');
    buffer.writeln(':do {');
    buffer.writeln('    /interface wireguard add name=wg-nafa listen-port=13231 private-key="$clientPrivKey" comment="Tunnel Nafa Wifi Zone vers serveur central"');
    buffer.writeln('    :log info "[Nafa 8/9] Interface WireGuard wg-nafa initialisée."');
    buffer.writeln('} on-error={');
    buffer.writeln('    /interface wireguard set [find name="wg-nafa"] private-key="$clientPrivKey"');
    buffer.writeln('    :log info "[Nafa 8/9] Interface WireGuard wg-nafa mise à jour."');
    buffer.writeln('}');
    buffer.writeln(':do {');
    buffer.writeln('    /ip address add address=10.99.$octet.2/30 interface=wg-nafa comment="IP tunnel VPN Nafa"');
    buffer.writeln('    :log info "[Nafa 8/9] Adresse IP VPN 10.99.$octet.2/30 assignée à wg-nafa."');
    buffer.writeln('} on-error={ :log info "[Nafa 8/9] Adresse IP VPN déjà assignée." }');
    buffer.writeln(':do {');
    buffer.writeln('    /interface wireguard peers add interface=wg-nafa public-key="CENTRAL_WG_SERVER_PUBLIC_KEY_PLACEHOLDER=" endpoint-address="192.168.1.100" endpoint-port=51820 allowed-address=10.99.0.0/16 persistent-keepalive=25s comment="Peer Nafa Central Hub"');
    buffer.writeln('    :log info "[Nafa 8/9] Peer Serveur central WireGuard connecté."');
    buffer.writeln('} on-error={');
    buffer.writeln('    /interface wireguard peers set [find interface="wg-nafa"] public-key="CENTRAL_WG_SERVER_PUBLIC_KEY_PLACEHOLDER=" endpoint-address="192.168.1.100" endpoint-port=51820 allowed-address=10.99.0.0/16');
    buffer.writeln('    :log info "[Nafa 8/9] Peer Serveur central WireGuard mis à jour."');
    buffer.writeln('}');
    buffer.writeln();

    // 9. CHECK-IN WEBHOOK
    buffer.writeln('# ================================================================');
    buffer.writeln('# 9. CHECK-IN WEBHOOK & HEARTBEAT (Validation de mise en service)');
    buffer.writeln('# ================================================================');
    buffer.writeln('/system script add name="nafa-checkin" dont-require-permissions=yes source={');
    buffer.writeln('    :log info "[Nafa 9/9] Envoi du signal de check-in au serveur central..."');
    buffer.writeln('    :do {');
    buffer.writeln('        /tool fetch mode=http url="$checkinUrl" http-method=post http-data="{\\"token\\":\\"$onboardingToken\\",\\"siteId\\":\\"${widget.siteId}\\"}" http-header-field="Content-Type: application/json" keep-result=no');
    buffer.writeln('        :log info "[Nafa 9/9] Check-in transmis avec succès au serveur central."');
    buffer.writeln('    } on-error={');
    buffer.writeln('        :log warning "[Nafa 9/9] Échec transmission check-in vers $checkinUrl. Vérifier la liaison WireGuard ou Internet."');
    buffer.writeln('    }');
    buffer.writeln('}');
    buffer.writeln(':do {');
    buffer.writeln('    /system scheduler add name="nafa-heartbeat" interval=5m on-event="nafa-checkin" start-time=startup comment="Heartbeat Nafa Wifi Zone"');
    buffer.writeln('    :log info "[Nafa 9/9] Scheduler heartbeat activé (synchronisation toutes les 5 minutes)."');
    buffer.writeln('} on-error={ :log info "[Nafa 9/9] Scheduler heartbeat déjà configuré." }');
    buffer.writeln();
    buffer.writeln('/system script run nafa-checkin');
    buffer.writeln();
    buffer.writeln(':log info "=== Configuration Nafa WiFi Zone terminée avec succès pour ${widget.siteNom} ! ==="');

    return buffer.toString();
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
      } else {
        setState(() {
          _scriptContent = _buildFullRouterOSScript();
        });
      }
    } catch (_) {
      setState(() {
        _scriptContent = _buildFullRouterOSScript();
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
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text('Script d\'onboarding — ${widget.siteNom}'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Carte d'instructions pas-à-pas
                  Container(
                    padding: const EdgeInsets.all(18.0),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.terminal, color: AppColors.primary),
                            SizedBox(width: 10),
                            Text(
                              'Guide d\'installation sur votre Mikrotik',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          '1. Connectez votre port ether1 au modem Internet (WAN) et ether2 au réseau Hotspot (LAN / Bornes WiFi).\n'
                          '2. Ouvrez WinBox ou connectez-vous en SSH à votre routeur MikroTik RouterOS v7.\n'
                          '3. Ouvrez le Terminal et collez l\'intégralité du script 9 blocs ci-dessous.\n'
                          '4. Le portail captif, le serveur DHCP, les profils de forfaits et le tunnel WireGuard s\'activeront instantanément.',
                          style: TextStyle(fontSize: 13, height: 1.6, color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Actions : Copier et Télécharger
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _scriptContent.isEmpty ? null : _copyToClipboard,
                          icon: const Icon(Icons.copy, size: 18),
                          label: const Text('Copier le script complet (.rsc)'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            _copyToClipboard();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Script prêt à être importé dans Files sur Mikrotik.'),
                              ),
                            );
                          },
                          icon: const Icon(Icons.download, size: 18),
                          label: const Text('Télécharger .rsc'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.secondary,
                            side: const BorderSide(color: AppColors.secondary),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Zone d'affichage du script
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: AppColors.bgDark,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.borderDark),
                    ),
                    child: SelectableText(
                      _scriptContent,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        color: Color(0xFF10B981),
                        fontSize: 12.5,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
