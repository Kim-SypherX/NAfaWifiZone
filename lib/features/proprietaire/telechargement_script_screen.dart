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
  final String? customLanIp;
  final List<ProfilFormData>? profils;
  final String? initialScript;

  const TelechargementScriptScreen({
    super.key,
    required this.siteId,
    required this.siteNom,
    this.adresse,
    this.subnetOctet,
    this.customLanIp,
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

  String _formatRouterOSInterval(int minutes) {
    if (minutes >= 2880 && minutes % 1440 == 0) {
      final days = minutes ~/ 1440;
      return '${days}d';
    }
    if (minutes >= 60 && minutes % 60 == 0) {
      final hours = minutes ~/ 60;
      return '${hours}h';
    }
    return '${minutes}m';
  }

  String _generateSecureRandomBase64Key() {
    final random = Random.secure();
    final values = List<int>.generate(32, (i) => random.nextInt(256));
    return base64Encode(values);
  }

  String _buildFullRouterOSScript() {
    final octet = widget.subnetOctet ?? 10;
    final siteSlug = _slugify(widget.siteNom.isNotEmpty ? widget.siteNom : 'wifi-nafa');
    String lanPrefix = '10.$octet.1';
    String lanGateway = '$lanPrefix.1';
    String lanNetworkAddress = '$lanPrefix.0';
    String lanPool = '$lanPrefix.10-$lanPrefix.254';
    String lanNetwork = '$lanPrefix.0/24';
    String lanIp = '$lanGateway/24';

    if (widget.customLanIp != null && widget.customLanIp!.trim().isNotEmpty) {
      final cleanIp = widget.customLanIp!.split('/')[0].trim();
      final parts = cleanIp.split('.');
      if (parts.length == 4 && parts.every((p) => int.tryParse(p) != null && int.parse(p) >= 0 && int.parse(p) <= 255)) {
        lanPrefix = '${parts[0]}.${parts[1]}.${parts[2]}';
        lanGateway = cleanIp;
        lanNetworkAddress = '$lanPrefix.0';
        lanNetwork = '$lanPrefix.0/24';
        lanIp = '$cleanIp/24';
        final gwLast = int.parse(parts[3]);
        final startHost = gwLast < 10 ? 10 : (gwLast + 5 < 250 ? gwLast + 5 : 2);
        lanPool = '$lanPrefix.$startHost-$lanPrefix.254';
      }
    }
    final dnsName = '$siteSlug.wifi';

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
    buffer.writeln('# Architecture : RouterOS 6.x / 7.x (RB951, hEX, hAP, RB4011, etc.)');
    buffer.writeln('# ================================================================');
    buffer.writeln();
    buffer.writeln(':log info "=== [Nafa] Début de configuration automatique pour ${widget.siteNom} ==="');
    buffer.writeln();

    // 1. BRIDGE HOTSPOT & PORTS LAN + WLAN
    buffer.writeln('# ================================================================');
    buffer.writeln('# 1. CRÉATION DU BRIDGE HOTSPOT (bridge1) & REGROUPEMENT DES PORTS');
    buffer.writeln('# ================================================================');
    buffer.writeln(':do {');
    buffer.writeln('    /interface bridge add name=bridge1 port-cost-mode=short comment="Bridge Hotspot Principal Nafa"');
    buffer.writeln('    :log info "[Nafa 1/13] Bridge \'bridge1\' initialisé."');
    buffer.writeln('} on-error={ :log info "[Nafa 1/13] Bridge \'bridge1\' déjà existant." }');
    buffer.writeln(':do { /interface bridge port add bridge=bridge1 interface=ether2 internal-path-cost=10 path-cost=10 comment="LAN ether2" } on-error={}');
    buffer.writeln(':do { /interface bridge port add bridge=bridge1 interface=ether3 internal-path-cost=10 path-cost=10 comment="LAN ether3" } on-error={}');
    buffer.writeln(':do { /interface bridge port add bridge=bridge1 interface=ether4 internal-path-cost=10 path-cost=10 comment="LAN ether4" } on-error={}');
    buffer.writeln(':do { /interface bridge port add bridge=bridge1 interface=ether5 internal-path-cost=10 path-cost=10 comment="LAN ether5" } on-error={}');
    buffer.writeln(':do { /interface bridge port add bridge=bridge1 interface=wlan1 internal-path-cost=10 path-cost=10 comment="WiFi integre" } on-error={}');
    buffer.writeln(':log info "[Nafa 1/13] Ports LAN et sans-fil associés au bridge1."');
    buffer.writeln(':do { /interface list add name=WAN } on-error={}');
    buffer.writeln(':do { /interface list add name=LAN } on-error={}');
    buffer.writeln(':do { /interface list member add interface=ether1 list=WAN } on-error={}');
    buffer.writeln(':do { /interface list member add interface=bridge1 list=LAN } on-error={}');
    buffer.writeln();

    // 2. WAN DHCP CLIENT
    buffer.writeln('# ================================================================');
    buffer.writeln('# 2. CONFIGURATION WAN (Accès Internet automatique sur ether1)');
    buffer.writeln('# ================================================================');
    buffer.writeln(':do {');
    buffer.writeln('    /ip dhcp-client add interface=ether1 disabled=no comment="Client DHCP WAN ether1 (Modem/Box)"');
    buffer.writeln('    :log info "[Nafa 2/13] Client DHCP WAN configuré sur ether1."');
    buffer.writeln('} on-error={ :log info "[Nafa 2/13] Client DHCP WAN déjà présent sur ether1." }');
    buffer.writeln();

    // 3. WIRELESS AP
    buffer.writeln('# ================================================================');
    buffer.writeln('# 3. POINT D\'ACCÈS SANS-FIL INTÉGRÉ (wlan1)');
    buffer.writeln('# ================================================================');
    buffer.writeln(':do {');
    buffer.writeln('    /interface wireless security-profiles set [ find default=yes ] supplicant-identity=MikroTik');
    buffer.writeln('    /interface wireless set [ find default-name=wlan1 ] band=2ghz-b/g/n disabled=no frequency=auto mode=ap-bridge ssid="${widget.siteNom}" wireless-protocol=802.11');
    buffer.writeln('    :log info "[Nafa 3/13] Interface WiFi wlan1 configurée avec le SSID \'${widget.siteNom}\'."');
    buffer.writeln('} on-error={ :log info "[Nafa 3/13] Aucune interface sans-fil wlan1 intégrée sur ce boîtier." }');
    buffer.writeln();

    // 4. ADRESSAGE LAN SUR bridge1
    buffer.writeln('# ================================================================');
    buffer.writeln('# 4. ADRESSAGE LAN & POOL DHCP SUR bridge1');
    buffer.writeln('# ================================================================');
    buffer.writeln(':do {');
    buffer.writeln('    /ip address add address=$lanIp network=$lanNetworkAddress interface=bridge1 comment="Adresse LAN Hotspot Nafa (${widget.siteNom})"');
    buffer.writeln('    :log info "[Nafa 4/13] Adresse IP LAN $lanIp assignée à bridge1."');
    buffer.writeln('} on-error={ :log warning "[Nafa 4/13] L\'adresse LAN $lanIp est déjà présente sur bridge1." }');
    buffer.writeln(':do {');
    buffer.writeln('    /ip pool add name="nafa-pool" ranges=$lanPool comment="Pool IP Hotspot Nafa"');
    buffer.writeln('    :log info "[Nafa 4/13] Pool IP nafa-pool ($lanPool) créé."');
    buffer.writeln('} on-error={ :log warning "[Nafa 4/13] Le pool nafa-pool existe déjà." }');
    buffer.writeln(':do {');
    buffer.writeln('    /ip dhcp-server add name="dhcp-nafa" interface=bridge1 address-pool="nafa-pool" add-arp=yes always-broadcast=yes lease-time=1h disabled=no comment="Serveur DHCP Hotspot Nafa"');
    buffer.writeln('    :log info "[Nafa 4/13] Serveur DHCP dhcp-nafa configuré sur bridge1."');
    buffer.writeln('} on-error={ :log warning "[Nafa 4/13] Le serveur DHCP dhcp-nafa existe déjà." }');
    buffer.writeln(':do {');
    buffer.writeln('    /ip dhcp-server network add address=$lanNetwork gateway=$lanGateway dns-server=$lanGateway,8.8.8.8,1.1.1.1 comment="Réseau clients Hotspot Nafa"');
    buffer.writeln('    :log info "[Nafa 4/13] Réseau DHCP $lanNetwork configuré (Gateway: $lanGateway, DNS: $lanGateway, 8.8.8.8, 1.1.1.1)."');
    buffer.writeln('} on-error={ :log warning "[Nafa 4/13] Le réseau DHCP $lanNetwork est déjà configuré." }');
    buffer.writeln(':do { /ip dns set servers=8.8.8.8,1.1.1.1,8.8.4.4 } on-error={}');
    buffer.writeln();

    // 5. PARE-FEU : ANTI-PARTAGE TETHERING (TTL=1) & NAT
    buffer.writeln('# ================================================================');
    buffer.writeln('# 5. SÉCURITÉ PARE-FEU : ANTI-PARTAGE TETHERING (TTL=1) & NAT');
    buffer.writeln('# ================================================================');
    buffer.writeln(':do { /ip firewall filter add action=passthrough chain=unused-hs-chain comment="place hotspot rules here" disabled=yes } on-error={}');
    buffer.writeln(':do {');
    buffer.writeln('    /ip firewall mangle add action=change-ttl chain=postrouting new-ttl=set:1 out-interface=bridge1 passthrough=yes comment="Anti-partage Hotspot Nafa (TTL=1)"');
    buffer.writeln('    :log info "[Nafa 5/13] Règle Mangle Anti-partage de connexion (TTL=1) activée."');
    buffer.writeln('} on-error={ :log info "[Nafa 5/13] Règle Mangle TTL déjà présente." }');
    buffer.writeln(':do { /ip firewall nat add action=passthrough chain=unused-hs-chain comment="place hotspot rules here" disabled=yes } on-error={}');
    buffer.writeln(':do {');
    buffer.writeln('    /ip firewall nat add chain=srcnat out-interface=ether1 action=masquerade comment="Masquerade WAN ether1 Nafa"');
    buffer.writeln('    :log info "[Nafa 5/13] Règle NAT Masquerade activée sur ether1."');
    buffer.writeln('} on-error={ :log warning "[Nafa 5/13] Règle NAT Masquerade WAN déjà présente." }');
    buffer.writeln(':do {');
    buffer.writeln('    /ip firewall nat add chain=srcnat src-address=$lanNetwork action=masquerade comment="Masquerade réseau Hotspot Nafa"');
    buffer.writeln('    :log info "[Nafa 5/13] Règle NAT Masquerade activée pour le réseau hotspot $lanNetwork."');
    buffer.writeln('} on-error={}');
    buffer.writeln();

    // 6. CLOCK & LOGGING
    buffer.writeln('# ================================================================');
    buffer.writeln('# 6. HORLOGE SYSTÈME & JOURNALISATION SUR DISQUE');
    buffer.writeln('# ================================================================');
    buffer.writeln(':do { /system clock set time-zone-name="Africa/Ouagadougou" } on-error={}');
    buffer.writeln(':do { /system logging add action=disk prefix="->" topics=hotspot,info,debug } on-error={}');
    buffer.writeln(':do { /system note set show-at-login=no } on-error={}');
    buffer.writeln();

    // 7. SERVEUR HOTSPOT SUR bridge1
    buffer.writeln('# ================================================================');
    buffer.writeln('# 7. SERVEUR HOTSPOT (Portail Captif sur bridge1)');
    buffer.writeln('# ================================================================');
    buffer.writeln(':do {');
    buffer.writeln('    /ip hotspot profile set [ find default=yes ] html-directory=hotspot login-by=cookie,http-chap,http-pap,mac-cookie');
    buffer.writeln('    /ip hotspot profile add name="nafa-hs-profile" hotspot-address=$lanGateway dns-name="$dnsName" html-directory="hotspot" login-by=cookie,http-chap,http-pap,mac-cookie');
    buffer.writeln('    :log info "[Nafa 7/13] Profil serveur Hotspot nafa-hs-profile créé (IP: $lanGateway, DNS: $dnsName)."');
    buffer.writeln('} on-error={');
    buffer.writeln('    /ip hotspot profile set [find name="nafa-hs-profile"] hotspot-address=$lanGateway dns-name="$dnsName"');
    buffer.writeln('    :log info "[Nafa 7/13] Profil serveur Hotspot nafa-hs-profile actualisé."');
    buffer.writeln('}');
    buffer.writeln(':do {');
    buffer.writeln('    /ip hotspot add name="nafa-hotspot" interface=bridge1 address-pool="nafa-pool" profile="nafa-hs-profile" addresses-per-mac=1 disabled=no');
    buffer.writeln('    :log info "[Nafa 7/13] Serveur Hotspot nafa-hotspot activé avec succès sur bridge1."');
    buffer.writeln('} on-error={ :log info "[Nafa 7/13] Serveur Hotspot nafa-hotspot déjà présent sur bridge1." }');
    buffer.writeln();

    // 8. PROFILS HOTSPOT & MOTEUR D'EXPIRATION MIKHMON
    buffer.writeln('# ================================================================');
    buffer.writeln('# 8. PROFILS HOTSPOT & MOTEUR D\'EXPIRATION AUTONOME (Mikhmon Engine)');
    buffer.writeln('# ================================================================');
    buffer.writeln(':do { /ip hotspot user profile set [ find default=yes ] shared-users=1 } on-error={}');
    buffer.writeln(':do {');
    buffer.writeln('    /ip hotspot user profile add name="famille" address-pool="nafa-pool" shared-users=5 parent-queue=none');
    buffer.writeln('    :log info "[Nafa 8/13] Profil permanent \'famille\' créé pour le gérant."');
    buffer.writeln('} on-error={ :log info "[Nafa 8/13] Profil permanent \'famille\' déjà présent." }');

    for (var i = 0; i < effectiveProfils.length; i++) {
      final p = effectiveProfils[i];
      final slug = _slugify(p.nom);
      final timeout = _formatRouterOSTime(p.duree);
      final intervalStr = _formatRouterOSInterval(p.duree);
      final prixStr = p.prix.toStringAsFixed(0);
      final baseSecs = 135 + (i * 7);
      final monitorInterval = '${baseSecs ~/ 60}m${(baseSecs % 60).toString().padLeft(2, '0')}s';

      buffer.writeln(':do {');
      buffer.writeln('    /ip hotspot user profile add name="$slug" address-pool="nafa-pool" rate-limit="${p.debit}" session-timeout=$timeout shared-users=1 keepalive-timeout=2m status-autorefresh=1m parent-queue=none on-login=":put (\\",remc,$prixStr,$intervalStr,$prixStr,,Disable,\\"); {:local comment [ /ip hotspot user get [/ip hotspot user find where name=\\"\\\$user\\"] comment]; :local ucode [:pic \\\$comment 0 2]; :if (\\\$ucode = \\"vc\\" or \\\$ucode = \\"up\\" or \\\$comment = \\"\\") do={ :local date [ /system clock get date ];:local year [ :pick \\\$date 0 4 ];:local month [ :pick \\\$date 5 7 ]; /sys sch add name=\\"\\\$user\\" disable=no start-date=\\\$date interval=\\"$intervalStr\\"; :delay 2s; :local exp [ /sys sch get [ /sys sch find where name=\\"\\\$user\\" ] next-run]; :local getxp [len \\\$exp]; :if (\\\$getxp = 15) do={ :local d [:pic \\\$exp 0 6]; :local t [:pic \\\$exp 7 16]; :local s (\\"/\\"); :local exp (\\"\\\$d\\\$s\\\$year \\\$t\\"); /ip hotspot user set comment=\\"\\\$exp\\" [find where name=\\"\\\$user\\"];}; :if (\\\$getxp = 8) do={ /ip hotspot user set comment=\\"\\\$date \\\$exp\\" [find where name=\\"\\\$user\\"];}; :if (\\\$getxp > 15) do={ /ip hotspot user set comment=\\"\\\$exp\\" [find where name=\\"\\\$user\\"];};:delay 2s; /sys sch remove [find where name=\\"\\\$user\\"]; :local mac \\\$"mac-address"; :local time [/system clock get time ]; /system script add name=\\"\\\$date-|-\\\$time-|-\\\$user-|-$prixStr-|-\\\$address-|-\\\$mac-|-$intervalStr-|-$slug-|-\\\$comment\\" owner=\\"\\\$month\\\$year\\" source=\\"\\\$date\\" comment=\\"nafa-mikhmon\\"}}"');
      buffer.writeln('    :log info "[Nafa 8/13] Profil Hotspot \'$slug\' créé [Débit: ${p.debit}, Validité: $intervalStr]."');
      buffer.writeln('} on-error={');
      buffer.writeln('    /ip hotspot user profile set [find name="$slug"] rate-limit="${p.debit}" session-timeout=$timeout');
      buffer.writeln('    :log info "[Nafa 8/13] Profil Hotspot \'$slug\' mis à jour."');
      buffer.writeln('}');
      buffer.writeln(':do {');
      buffer.writeln('    /system scheduler add name="$slug" interval=$monitorInterval comment="Monitor Profile $slug" start-time=startup on-event=":local dateint do={:local montharray ( \\"01\\",\\"02\\",\\"03\\",\\"04\\",\\"05\\",\\"06\\",\\"07\\",\\"08\\",\\"09\\",\\"10\\",\\"11\\",\\"12\\" );:local days [ :pick \\\$d 8 10 ];:local month [ :pick \\\$d 5 7 ];:local year [ :pick \\\$d 0 4 ];:local monthint ([ :find \\\$montharray \\\$month]);:local month (\\\$monthint + 1);:if ( [len \\\$month] = 1) do={:local zero (\\"0\\");:return [:tonum (\\"\\\$year\\\$zero\\\$month\\\$days\\")];} else={:return [:tonum (\\"\\\$year\\\$month\\\$days\\")];}}; :local timeint do={ :local hours [ :pick \\\$t 0 2 ]; :local minutes [ :pick \\\$t 3 5 ]; :return (\\\$hours * 60 + \\\$minutes) ; }; :local date [ /system clock get date ]; :local time [ /system clock get time ]; :local today [\\\$dateint d=\\\$date] ; :local curtime [\\\$timeint t=\\\$time] ; :foreach i in [ /ip hotspot user find where profile=\\"$slug\\" ] do={ :local comment [ /ip hotspot user get \\\$i comment]; :local name [ /ip hotspot user get \\\$i name]; :local gettime [:pic \\\$comment 11 19]; :if ([:pic \\\$comment 4] = \\"-\\" and [:pic \\\$comment 7] = \\"-\\") do={:local expd [\\\$dateint d=\\\$comment] ; :local expt [\\\$timeint t=\\\$gettime] ; :if ((\\\$expd < \\\$today and \\\$expt < \\\$curtime) or (\\\$expd < \\\$today and \\\$expt > \\\$curtime) or (\\\$expd = \\\$today and \\\$expt < \\\$curtime)) do={ [ /ip hotspot user remove \\\$i ]; [ /ip hotspot active remove [find where user=\\\$name] ];}}}" policy=ftp,reboot,read,write,policy,test,password,sniff,sensitive,romon');
      buffer.writeln('    :log info "[Nafa 8/13] Scheduler de purge automatique activé pour \'$slug\' (intervalle: $monitorInterval)."');
      buffer.writeln('} on-error={ :log info "[Nafa 8/13] Scheduler de purge pour \'$slug\' déjà existant." }');
    }
    buffer.writeln();

    // 9. UTILISATEUR API DÉDIÉ
    buffer.writeln('# ================================================================');
    buffer.writeln('# 9. UTILISATEUR API DÉDIÉ (Droits restreints pour plateforme Nafa)');
    buffer.writeln('# ================================================================');
    buffer.writeln('/ip service set api disabled=no port=8728');
    buffer.writeln(':log info "[Nafa 9/13] Service API RouterOS activé sur le port 8728."');
    buffer.writeln(':do {');
    buffer.writeln('    /user group add name="nafa-api-group" policy="api,read,write,test" comment="Groupe restreint pour API backend Nafa"');
    buffer.writeln('    :log info "[Nafa 9/13] Groupe nafa-api-group créé avec droits restreints (api,read,write,test)."');
    buffer.writeln('} on-error={ :log info "[Nafa 9/13] Groupe nafa-api-group déjà existant." }');
    buffer.writeln(':do {');
    buffer.writeln('    /user add name="nafa_api" group="nafa-api-group" password="$apiPass" comment="Compte API backend Nafa"');
    buffer.writeln('    :log info "[Nafa 9/13] Utilisateur API dédié \'nafa_api\' créé avec succès."');
    buffer.writeln('} on-error={');
    buffer.writeln('    /user set [find name="nafa_api"] password="$apiPass" group="nafa-api-group"');
    buffer.writeln('    :log info "[Nafa 9/13] Utilisateur API dédié \'nafa_api\' mis à jour."');
    buffer.writeln('}');
    buffer.writeln();

    // 10. WALLED GARDEN
    buffer.writeln('# ================================================================');
    buffer.writeln('# 10. WALLED GARDEN (Accès domaine client avant authentification)');
    buffer.writeln('# ================================================================');
    buffer.writeln(':do {');
    buffer.writeln('    /ip hotspot walled-garden add dst-host="client.nafawifi.com" action=allow comment="Accès Portail Espace Client Nafa avant auth"');
    buffer.writeln('    :log info "[Nafa 10/13] Walled Garden configuré pour client.nafawifi.com."');
    buffer.writeln('} on-error={ :log info "[Nafa 10/13] Règle Walled Garden déjà existante." }');
    buffer.writeln(':do {');
    buffer.writeln('    /ip hotspot walled-garden add dst-host="*.nafawifi.com" action=allow comment="Accès sous-domaines Nafa"');
    buffer.writeln('} on-error={}');
    buffer.writeln(':do {');
    buffer.writeln('    /ip hotspot walled-garden add dst-host="sirapay.cloud" action=allow comment="Accès paiement SiraPay avant auth"');
    buffer.writeln('} on-error={}');
    buffer.writeln(':do {');
    buffer.writeln('    /ip hotspot walled-garden add dst-host="*.sirapay.cloud" action=allow comment="Accès sous-domaines paiement SiraPay (pay.sirapay.cloud)"');
    buffer.writeln('} on-error={}');
    buffer.writeln();

    // 11. CLIENT WIREGUARD
    buffer.writeln('# ================================================================');
    buffer.writeln('# 11. CLIENT WIREGUARD (Tunnel VPN sécurisé vers hub central)');
    buffer.writeln('# ================================================================');
    buffer.writeln(':do {');
    buffer.writeln('    /interface wireguard add name=wg-nafa listen-port=13231 private-key="$clientPrivKey" comment="Tunnel Nafa Wifi Zone vers serveur central"');
    buffer.writeln('    :log info "[Nafa 11/13] Interface WireGuard wg-nafa initialisée."');
    buffer.writeln('} on-error={');
    buffer.writeln('    /interface wireguard set [find name="wg-nafa"] private-key="$clientPrivKey"');
    buffer.writeln('    :log info "[Nafa 11/13] Interface WireGuard wg-nafa mise à jour."');
    buffer.writeln('}');
    buffer.writeln(':do {');
    buffer.writeln('    /ip address add address=10.99.$octet.2/30 interface=wg-nafa comment="IP tunnel VPN Nafa"');
    buffer.writeln('    :log info "[Nafa 11/13] Adresse IP VPN 10.99.$octet.2/30 assignée à wg-nafa."');
    buffer.writeln('} on-error={ :log info "[Nafa 11/13] Adresse IP VPN déjà assignée." }');
    const centralWgServerPublicKey = 'h6l48arjSfnS7v7cCmbHgcZ8Oxpp233ztFfJCydFZSE=';
    const centralWgServerHost = 'vpn.nafawifi.com';
    const centralWgServerPort = 51820;

    buffer.writeln(':do {');
    buffer.writeln('    /interface wireguard peers add interface=wg-nafa public-key="$centralWgServerPublicKey" endpoint-address="$centralWgServerHost" endpoint-port=$centralWgServerPort allowed-address=10.99.0.0/16 persistent-keepalive=25s comment="Peer Nafa Central Hub"');
    buffer.writeln('    :log info "[Nafa 11/13] Peer Serveur central WireGuard connecté ($centralWgServerHost:$centralWgServerPort)."');
    buffer.writeln('} on-error={');
    buffer.writeln('    /interface wireguard peers set [find interface="wg-nafa"] public-key="$centralWgServerPublicKey" endpoint-address="$centralWgServerHost" endpoint-port=$centralWgServerPort allowed-address=10.99.0.0/16');
    buffer.writeln('    :log info "[Nafa 11/13] Peer Serveur central WireGuard mis à jour."');
    buffer.writeln('}');
    buffer.writeln();

    // 12. INSTALLATION DU PORTAIL CAPTIF
    final loginTemplateUrl = 'http://10.99.$octet.1:3000/onboarding/login-template/${widget.siteId}';
    final targetRedirectUrl = 'https://client.nafawifi.com/?hotspotId=\$(hotspot-id)&mac=\$(mac-esc)&linkLoginOnly=\$(link-login-only)&linkOrig=\$(link-orig-esc)&siteId=${widget.siteId}';
    final inlineHtml = '<!DOCTYPE html><html><head><meta http-equiv=\\"refresh\\" content=\\"0; url=$targetRedirectUrl\\"><title>Nafa WiFi</title></head><body style=\\"background:#0B0F19;color:#fff;text-align:center;padding:50px;font-family:sans-serif\\"><h1>Redirection Nafa WiFi...</h1><p><a href=\\"$targetRedirectUrl\\" style=\\"color:#10B981\\">Cliquez ici si vous n\'etes pas redirige</a></p></body></html>';

    buffer.writeln('# ================================================================');
    buffer.writeln('# 12. INSTALLATION DU PORTAIL CAPTIF PERSONNALISÉ (hotspot/login.html)');
    buffer.writeln('# ================================================================');
    buffer.writeln(':log info "[Nafa 12/13] Installation de la page captive de redirection vers l\'espace client..."');
    buffer.writeln(':do {');
    buffer.writeln('    /tool fetch mode=http url="$loginTemplateUrl" dst-path="hotspot/login.html" keep-result=yes');
    buffer.writeln('    :log info "[Nafa 12/13] Page captive \'hotspot/login.html\' installée avec succès depuis le serveur central."');
    buffer.writeln('} on-error={');
    buffer.writeln('    :log warning "[Nafa 12/13] Téléchargement distant de login.html non abouti, écriture locale directe..."');
    buffer.writeln('    :do {');
    buffer.writeln('        /file add name="hotspot/login.html" contents="$inlineHtml"');
    buffer.writeln('        :log info "[Nafa 12/13] Page captive locale installée dans hotspot/login.html."');
    buffer.writeln('    } on-error={');
    buffer.writeln('        :log warning "[Nafa 12/13] Le fichier hotspot/login.html est déjà présent."');
    buffer.writeln('    }');
    buffer.writeln('}');
    buffer.writeln();

    // 13. CHECK-IN WEBHOOK
    buffer.writeln('# ================================================================');
    buffer.writeln('# 13. CHECK-IN WEBHOOK & HEARTBEAT (Validation de mise en service)');
    buffer.writeln('# ================================================================');
    buffer.writeln(':do { /system script remove [find name="nafa-checkin"] } on-error={}');
    buffer.writeln('/system script add name="nafa-checkin" dont-require-permissions=yes source={');
    buffer.writeln('    :log info "[Nafa 13/13] Envoi du signal de check-in au serveur central..."');
    buffer.writeln('    :do {');
    buffer.writeln('        /tool fetch mode=http url="$checkinUrl" http-method=post http-data="{\\"token\\":\\"$onboardingToken\\",\\"siteId\\":\\"${widget.siteId}\\"}" http-header-field="Content-Type: application/json" keep-result=no');
    buffer.writeln('        :log info "[Nafa 13/13] Check-in transmis avec succès au serveur central."');
    buffer.writeln('    } on-error={');
    buffer.writeln('        :log warning "[Nafa 13/13] Échec transmission check-in vers $checkinUrl. Vérifier la liaison WireGuard ou Internet."');
    buffer.writeln('    }');
    buffer.writeln('}');
    buffer.writeln(':do {');
    buffer.writeln('    /system scheduler add name="nafa-heartbeat" interval=5m on-event="nafa-checkin" start-time=startup comment="Heartbeat Nafa Wifi Zone"');
    buffer.writeln('    :log info "[Nafa 13/13] Scheduler heartbeat activé (synchronisation toutes les 5 minutes)."');
    buffer.writeln('} on-error={ :log info "[Nafa 13/13] Scheduler heartbeat déjà configuré." }');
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
      final response = await auth.apiClient.get(
        Endpoints.scriptOnboarding(widget.siteId, customLanIp: widget.customLanIp),
      );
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
              padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 500 ? 14.0 : 20.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Badge d'indication du mode de réseau (Option 1 auto ou Option 3 personnalisée)
                  Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: widget.customLanIp != null && widget.customLanIp!.isNotEmpty
                          ? AppColors.secondary.withValues(alpha: 0.12)
                          : AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: widget.customLanIp != null && widget.customLanIp!.isNotEmpty
                            ? AppColors.secondary.withValues(alpha: 0.35)
                            : AppColors.primary.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          widget.customLanIp != null && widget.customLanIp!.isNotEmpty
                              ? Icons.tune
                              : Icons.auto_awesome,
                          size: 20,
                          color: widget.customLanIp != null && widget.customLanIp!.isNotEmpty
                              ? AppColors.secondary
                              : AppColors.primary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            widget.customLanIp != null && widget.customLanIp!.isNotEmpty
                                ? 'Option 3 active : IP Personnalisée ${widget.customLanIp}/24 (Passerelle, DHCP & Mangle ajustés)'
                                : 'Option 1 active : Attribution Automatique 10.${widget.subnetOctet ?? 10}.1.1/24 (Sous-réseau isolé)',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: widget.customLanIp != null && widget.customLanIp!.isNotEmpty
                                  ? AppColors.secondary
                                  : AppColors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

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
                  MediaQuery.sizeOf(context).width < 520
                      ? Column(
                          children: [
                            SizedBox(
                              width: double.infinity,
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
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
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
                        )
                      : Row(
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
