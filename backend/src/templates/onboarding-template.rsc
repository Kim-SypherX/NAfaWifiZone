# ================================================================
# SCRIPT D'ONBOARDING AUTOMATIQUE — PLATEFORME NAFA WIFI ZONE
# Site : {{{siteNom}}} (ID: {{{siteId}}})
# Adresse : {{{siteAdresse}}}
# Date de génération : {{{generatedDate}}}
# Architecture : RouterOS 6.x / 7.x (RB951, hEX, hAP, RB4011, etc.)
# ================================================================

:log info "=== [Nafa] Début de configuration automatique pour {{{siteNom}}} ==="

# ================================================================
# 1. CRÉATION DU BRIDGE HOTSPOT (bridge1) & REGROUPEMENT DES PORTS
# ================================================================
:do {
    /interface bridge add name=bridge1 port-cost-mode=short comment="Bridge Hotspot Principal Nafa"
    :log info "[Nafa 1/13] Bridge 'bridge1' initialisé."
} on-error={
    :log info "[Nafa 1/13] Bridge 'bridge1' déjà existant."
}

# Ajout protégé des ports LAN et sans-fil au bridge (supporte tous les modèles de routeurs)
:do { /interface bridge port add bridge=bridge1 interface=ether2 internal-path-cost=10 path-cost=10 comment="LAN ether2" } on-error={}
:do { /interface bridge port add bridge=bridge1 interface=ether3 internal-path-cost=10 path-cost=10 comment="LAN ether3" } on-error={}
:do { /interface bridge port add bridge=bridge1 interface=ether4 internal-path-cost=10 path-cost=10 comment="LAN ether4" } on-error={}
:do { /interface bridge port add bridge=bridge1 interface=ether5 internal-path-cost=10 path-cost=10 comment="LAN ether5" } on-error={}
:do { /interface bridge port add bridge=bridge1 interface=wlan1 internal-path-cost=10 path-cost=10 comment="WiFi integre" } on-error={}
:log info "[Nafa 1/13] Ports LAN et sans-fil associés au bridge1."

# Listes d'interfaces standardisées WAN / LAN
:do { /interface list add name=WAN } on-error={}
:do { /interface list add name=LAN } on-error={}
:do { /interface list member add interface=ether1 list=WAN } on-error={}
:do { /interface list member add interface=bridge1 list=LAN } on-error={}

# ================================================================
# 2. CONFIGURATION WAN (Accès Internet automatique sur ether1)
# ================================================================
:do {
    /ip dhcp-client add interface=ether1 disabled=no comment="Client DHCP WAN ether1 (Modem/Box)"
    :log info "[Nafa 2/13] Client DHCP WAN configuré sur ether1."
} on-error={
    :log info "[Nafa 2/13] Client DHCP WAN déjà présent sur ether1."
}

# ================================================================
# 3. POINT D'ACCÈS SANS-FIL INTÉGRÉ (wlan1)
# ================================================================
# Les commandes radio passent par :parse : sur un routeur sans WiFi (hEX) ou avec le
# nouveau pilote "wifi" (hAP ax), un menu absent ne bloque plus l'import du script.
:do {
    :local cmd [:parse "/interface wireless set [ find default-name=wlan1 ] band=2ghz-b/g/n disabled=no frequency=auto mode=ap-bridge ssid=\"{{{wifiSsid}}}\" wireless-protocol=802.11"]
    $cmd
    :log info "[Nafa 3/13] Radio wlan1 (pilote wireless) : SSID '{{{wifiSsid}}}'."
} on-error={
    :log info "[Nafa 3/13] Pas de radio 'wireless' integree."
}
:do {
    :local cmd [:parse "/interface wifi set [ find default-name~\"wifi\" ] disabled=no configuration.mode=ap configuration.ssid=\"{{{wifiSsid}}}\" security.authentication-types=\"\""]
    $cmd
    :local port [:parse "/interface bridge port add bridge=bridge1 interface=wifi1 comment=\"WiFi integre (wifi)\""]
    :do { $port } on-error={}
    :local port2 [:parse "/interface bridge port add bridge=bridge1 interface=wifi2 comment=\"WiFi 5GHz integre (wifi)\""]
    :do { $port2 } on-error={}
    :log info "[Nafa 3/13] Radios WiFi 6 (pilote wifi) : SSID '{{{wifiSsid}}}'."
} on-error={}

# ================================================================
# 4. ADRESSAGE LAN & POOL DHCP SUR bridge1
# ================================================================
:do {
    /ip address add address={{{lanIp}}} network={{{lanNetworkAddress}}} interface=bridge1 comment="Adresse LAN Hotspot Nafa ({{{siteNom}}})"
    :log info "[Nafa 4/13] Adresse IP LAN {{{lanIp}}} assignée à bridge1."
} on-error={
    :log warning "[Nafa 4/13] L'adresse LAN {{{lanIp}}} est déjà présente sur bridge1."
}

:do {
    /ip pool add name="nafa-pool" ranges={{{lanPool}}} comment="Pool IP Hotspot Nafa"
    :log info "[Nafa 4/13] Pool IP nafa-pool ({{{lanPool}}}) créé."
} on-error={
    :log warning "[Nafa 4/13] Le pool nafa-pool existe déjà."
}

:do {
    /ip dhcp-server add name="dhcp-nafa" interface=bridge1 address-pool="nafa-pool" add-arp=yes always-broadcast=yes lease-time=1h disabled=no comment="Serveur DHCP Hotspot Nafa"
    :log info "[Nafa 4/13] Serveur DHCP dhcp-nafa configuré sur bridge1."
} on-error={
    :log warning "[Nafa 4/13] Le serveur DHCP dhcp-nafa existe déjà."
}

:do {
    /ip dhcp-server network add address={{{lanNetwork}}} gateway={{{lanGateway}}} dns-server={{{lanGateway}}},8.8.8.8,1.1.1.1 comment="Réseau clients Hotspot Nafa"
    :log info "[Nafa 4/13] Réseau DHCP {{{lanNetwork}}} configuré (Gateway: {{{lanGateway}}}, DNS: {{{lanGateway}}}, 8.8.8.8, 1.1.1.1)."
} on-error={
    :log warning "[Nafa 4/13] Le réseau DHCP {{{lanNetwork}}} est déjà configuré."
}

:do {
    /ip dns set servers=8.8.8.8,1.1.1.1,8.8.4.4
} on-error={}

# ================================================================
# 5. SÉCURITÉ PARE-FEU : ANTI-PARTAGE TETHERING (TTL=1) & NAT
# ================================================================
:do {
    /ip firewall filter add action=passthrough chain=unused-hs-chain comment="place hotspot rules here" disabled=yes
} on-error={}

:do {
    /ip firewall mangle add action=change-ttl chain=postrouting new-ttl=set:1 out-interface=bridge1 passthrough=yes comment="Anti-partage Hotspot Nafa (TTL=1)"
    :log info "[Nafa 5/13] Règle Mangle Anti-partage de connexion (TTL=1) activée."
} on-error={
    :log info "[Nafa 5/13] Règle Mangle TTL déjà présente."
}

:do {
    /ip firewall nat add action=passthrough chain=unused-hs-chain comment="place hotspot rules here" disabled=yes
} on-error={}

:do {
    /ip firewall nat add chain=srcnat out-interface=ether1 action=masquerade comment="Masquerade WAN ether1 Nafa"
    :log info "[Nafa 5/13] Règle NAT Masquerade activée sur ether1."
} on-error={
    :log warning "[Nafa 5/13] Règle NAT Masquerade WAN déjà présente."
}

:do {
    /ip firewall nat add chain=srcnat src-address={{{lanNetwork}}} action=masquerade comment="Masquerade réseau Hotspot Nafa"
    :log info "[Nafa 5/13] Règle NAT Masquerade activée pour le réseau hotspot {{{lanNetwork}}}."
} on-error={}

# ================================================================
# 6. HORLOGE SYSTÈME & JOURNALISATION SUR DISQUE
# ================================================================
:do {
    /system clock set time-zone-name="{{{timeZone}}}"
    :log info "[Nafa 6/13] Fuseau horaire configuré sur {{{timeZone}}}."
} on-error={}

:do {
    /system logging add action=disk prefix="->" topics=hotspot,info,debug
} on-error={}

:do {
    /system note set show-at-login=no
} on-error={}

# ================================================================
# 7. SERVEUR HOTSPOT (Portail Captif sur bridge1)
# ================================================================
:do {
    /ip hotspot profile set [ find default=yes ] html-directory=hotspot login-by=cookie,http-chap,http-pap,mac-cookie
    /ip hotspot profile add name="nafa-hs-profile" hotspot-address={{{lanGateway}}} dns-name="{{{dnsName}}}" html-directory="hotspot" login-by=cookie,http-chap,http-pap,mac-cookie
    :log info "[Nafa 7/13] Profil serveur Hotspot nafa-hs-profile créé (IP: {{{lanGateway}}}, DNS: {{{dnsName}}})."
} on-error={
    /ip hotspot profile set [find name="nafa-hs-profile"] hotspot-address={{{lanGateway}}} dns-name="{{{dnsName}}}"
    :log info "[Nafa 7/13] Profil serveur Hotspot nafa-hs-profile actualisé."
}

:do {
    /ip hotspot add name="nafa-hotspot" interface=bridge1 address-pool="nafa-pool" profile="nafa-hs-profile" addresses-per-mac=1 disabled=no
    :log info "[Nafa 7/13] Serveur Hotspot nafa-hotspot activé avec succès sur bridge1."
} on-error={
    :log info "[Nafa 7/13] Serveur Hotspot nafa-hotspot déjà présent sur bridge1."
}

# ================================================================
# 7b. ANTENNES & POINTS D'ACCES : gestion hors portail + controleur CAPsMAN
# ================================================================
# Plage d'IP reservee aux equipements (hors pool DHCP) : jamais bloquee par le portail captif
{{#each equipementIps}}
:do { /ip hotspot ip-binding add address={{{this}}} type=bypassed comment="Nafa equipement {{{this}}}" } on-error={}
{{/each}}
:log info "[Nafa 7b/13] IP de gestion des antennes exemptees du portail captif."

# Controleur CAPsMAN : tout point d'acces MikroTik passe en mode CAP recoit automatiquement
# le SSID du site et rejoint le bridge hotspot (aucun reglage manuel sur l'antenne).
:do {
    :local c1 [:parse "/caps-man channel add name=nafa-2g band=2ghz-b/g/n control-channel-width=20mhz"]
    :do { $c1 } on-error={}
    :local c2 [:parse "/caps-man datapath add name=nafa-dp bridge=bridge1 local-forwarding=no client-to-client-forwarding=no"]
    :do { $c2 } on-error={}
    :local c3 [:parse "/caps-man configuration add name=nafa-cfg mode=ap ssid=\"{{{wifiSsid}}}\" channel=nafa-2g datapath=nafa-dp"]
    :do { $c3 } on-error={}
    :local c4 [:parse "/caps-man provisioning add action=create-dynamic-enabled master-configuration=nafa-cfg comment=\"Nafa auto\""]
    :do { $c4 } on-error={}
    :local c5 [:parse "/caps-man manager set enabled=yes"]
    $c5
    :log info "[Nafa 7b/13] Controleur CAPsMAN (pilote wireless) actif."
} on-error={
    :log info "[Nafa 7b/13] CAPsMAN 'wireless' indisponible sur ce routeur."
}
:do {
    :local w1 [:parse "/interface wifi configuration add name=nafa-cfg ssid=\"{{{wifiSsid}}}\" datapath.bridge=bridge1"]
    :do { $w1 } on-error={}
    :local w2 [:parse "/interface wifi provisioning add action=create-dynamic-enabled master-configuration=nafa-cfg comment=\"Nafa auto\""]
    :do { $w2 } on-error={}
    :local w3 [:parse "/interface wifi capsman set enabled=yes interfaces=bridge1 upgrade-policy=none"]
    $w3
    :log info "[Nafa 7b/13] Controleur CAPsMAN (pilote wifi) actif."
} on-error={}

# ================================================================
# 8. PROFILS HOTSPOT & MOTEUR D'EXPIRATION AUTONOME (Mikhmon Engine)
# ================================================================
:do {
    /ip hotspot user profile set [ find default=yes ] shared-users=1
} on-error={}

# Profil d'accès permanent pour le propriétaire / gérant / staff / caméras
:do {
    /ip hotspot user profile add name="famille" address-pool="nafa-pool" shared-users=5 parent-queue=none
    :log info "[Nafa 8/13] Profil permanent 'famille' créé pour le gérant."
} on-error={
    :log info "[Nafa 8/13] Profil permanent 'famille' déjà présent."
}

# Profils tarifaires avec scripts on-login d'horodatage d'expiration
{{#each profils}}
:do {
    /ip hotspot user profile add name="{{{slug}}}" address-pool="nafa-pool" rate-limit="{{{debit}}}" session-timeout={{{sessionTimeout}}} shared-users=1 keepalive-timeout=2m status-autorefresh=1m parent-queue=none on-login=":put (\",remc,{{{prix}}},{{{intervalStr}}},{{{prix}}},,Disable,\"); {:local comment [ /ip hotspot user get [/ip hotspot user find where name=\"\$user\"] comment]; :local ucode [:pic \$comment 0 2]; :if (\$ucode = \"vc\" or \$ucode = \"up\" or \$comment = \"\") do={ :local date [ /system clock get date ];:local year [ :pick \$date 0 4 ];:local month [ :pick \$date 5 7 ]; /sys sch add name=\"\$user\" disable=no start-date=\$date interval=\"{{{intervalStr}}}\"; :delay 2s; :local exp [ /sys sch get [ /sys sch find where name=\"\$user\" ] next-run]; :local getxp [len \$exp]; :if (\$getxp = 15) do={ :local d [:pic \$exp 0 6]; :local t [:pic \$exp 7 16]; :local s (\"/\"); :local exp (\"\$d\$s\$year \$t\"); /ip hotspot user set comment=\"\$exp\" [find where name=\"\$user\"];}; :if (\$getxp = 8) do={ /ip hotspot user set comment=\"\$date \$exp\" [find where name=\"\$user\"];}; :if (\$getxp > 15) do={ /ip hotspot user set comment=\"\$exp\" [find where name=\"\$user\"];};:delay 2s; /sys sch remove [find where name=\"\$user\"]; :local mac \$\"mac-address\"; :local time [/system clock get time ]; /system script add name=\"\$date-|-\$time-|-\$user-|-{{{prix}}}-|-\$address-|-\$mac-|-{{{intervalStr}}}-|-{{{slug}}}-|-\$comment\" owner=\"\$month\$year\" source=\"\$date\" comment=\"nafa-mikhmon\"}}"
    :log info "[Nafa 8/13] Profil Hotspot '{{{slug}}}' créé [Débit: {{{debit}}}, Validité: {{{intervalStr}}}]."
} on-error={
    /ip hotspot user profile set [find name="{{{slug}}}"] rate-limit="{{{debit}}}" session-timeout={{{sessionTimeout}}}
    :log info "[Nafa 8/13] Profil Hotspot '{{{slug}}}' mis à jour."
}

# Tâche de surveillance automatique RouterOS pour le profil {{{slug}}} (purge les tickets expirés)
:do {
    /system scheduler add name="{{{slug}}}" interval={{{monitorInterval}}} comment="Monitor Profile {{{slug}}}" start-time=startup on-event=":local dateint do={:local montharray ( \"01\",\"02\",\"03\",\"04\",\"05\",\"06\",\"07\",\"08\",\"09\",\"10\",\"11\",\"12\" );:local days [ :pick \$d 8 10 ];:local month [ :pick \$d 5 7 ];:local year [ :pick \$d 0 4 ];:local monthint ([ :find \$montharray \$month]);:local month (\$monthint + 1);:if ( [len \$month] = 1) do={:local zero (\"0\");:return [:tonum (\"\$year\$zero\$month\$days\")];} else={:return [:tonum (\"\$year\$month\$days\")];}}; :local timeint do={ :local hours [ :pick \$t 0 2 ]; :local minutes [ :pick \$t 3 5 ]; :return (\$hours * 60 + \$minutes) ; }; :local date [ /system clock get date ]; :local time [ /system clock get time ]; :local today [\$dateint d=\$date] ; :local curtime [\$timeint t=\$time] ; :foreach i in [ /ip hotspot user find where profile=\"{{{slug}}}\" ] do={ :local comment [ /ip hotspot user get \$i comment]; :local name [ /ip hotspot user get \$i name]; :local gettime [:pic \$comment 11 19]; :if ([:pic \$comment 4] = \"-\" and [:pic \$comment 7] = \"-\") do={:local expd [\$dateint d=\$comment] ; :local expt [\$timeint t=\$gettime] ; :if ((\$expd < \$today and \$expt < \$curtime) or (\$expd < \$today and \$expt > \$curtime) or (\$expd = \$today and \$expt < \$curtime)) do={ [ /ip hotspot user remove \$i ]; [ /ip hotspot active remove [find where user=\$name] ];}}}" policy=ftp,reboot,read,write,policy,test,password,sniff,sensitive,romon
    :log info "[Nafa 8/13] Scheduler de purge automatique activé pour '{{{slug}}}' (intervalle: {{{monitorInterval}}})."
} on-error={
    :log info "[Nafa 8/13] Scheduler de purge pour '{{{slug}}}' déjà existant."
}
{{/each}}

# ================================================================
# 9. UTILISATEUR API DÉDIÉ (Droits restreints pour plateforme Nafa)
# ================================================================
/ip service set api disabled=no port=8728
:log info "[Nafa 9/13] Service API RouterOS activé sur le port 8728."

:do {
    /user group add name="nafa-api-group" policy="api,read,write,test" comment="Groupe restreint pour API backend Nafa"
    :log info "[Nafa 9/13] Groupe nafa-api-group créé avec droits restreints (api,read,write,test)."
} on-error={
    :log info "[Nafa 9/13] Groupe nafa-api-group déjà existant."
}

:do {
    /user add name="{{{apiUser}}}" group="nafa-api-group" password="{{{apiPassword}}}" comment="Compte API backend Nafa"
    :log info "[Nafa 9/13] Utilisateur API dédié '{{{apiUser}}}' créé avec succès."
} on-error={
    /user set [find name="{{{apiUser}}}"] password="{{{apiPassword}}}" group="nafa-api-group"
    :log info "[Nafa 9/13] Utilisateur API dédié '{{{apiUser}}}' mis à jour."
}

# ================================================================
# 10. WALLED GARDEN (Accès domaine client avant authentification)
# ================================================================
:do {
    /ip hotspot walled-garden add dst-host="{{{walledGardenDomain}}}" action=allow comment="Accès Portail Espace Client Nafa avant auth"
    :log info "[Nafa 10/13] Walled Garden configuré pour {{{walledGardenDomain}}}."
} on-error={
    :log info "[Nafa 10/13] Règle Walled Garden déjà existante pour {{{walledGardenDomain}}}."
}

:do {
    /ip hotspot walled-garden add dst-host="*{{{walledGardenWildcard}}}" action=allow comment="Accès sous-domaines Nafa"
} on-error={}

:do {
    /ip hotspot walled-garden add dst-host="sirapay.cloud" action=allow comment="Accès page de paiement SiraPay avant auth"
} on-error={}

:do {
    /ip hotspot walled-garden add dst-host="*.sirapay.cloud" action=allow comment="Accès sous-domaines paiement SiraPay (pay.sirapay.cloud)"
    :log info "[Nafa 10/13] Walled Garden configuré pour *.sirapay.cloud."
} on-error={}

:do {
    /ip hotspot walled-garden ip add dst-address=0.0.0.0/0 action=accept disabled=yes comment="Reserved Walled Garden IPs"
} on-error={}

# ================================================================
# 11. CLIENT WIREGUARD (Tunnel VPN sécurisé vers hub central)
# ================================================================
:do {
    /interface wireguard add name=wg-nafa listen-port=13231 private-key="{{{clientPrivateKey}}}" comment="Tunnel Nafa Wifi Zone vers serveur central"
    :log info "[Nafa 11/13] Interface WireGuard wg-nafa initialisée."
} on-error={
    /interface wireguard set [find name="wg-nafa"] private-key="{{{clientPrivateKey}}}"
    :log info "[Nafa 11/13] Interface WireGuard wg-nafa mise à jour."
}

:do {
    /ip address add address={{{tunnelIp}}} interface=wg-nafa comment="IP tunnel VPN Nafa"
    :log info "[Nafa 11/13] Adresse IP VPN {{{tunnelIp}}} assignée à wg-nafa."
} on-error={
    :log info "[Nafa 11/13] Adresse IP VPN déjà assignée à wg-nafa."
}

:do {
    /interface wireguard peers add interface=wg-nafa public-key="{{{serverPublicKey}}}" endpoint-address="{{{serverEndpointHost}}}" endpoint-port={{{serverEndpointPort}}} allowed-address={{{allowedAddress}}} persistent-keepalive=25s comment="Peer Nafa Central Hub"
    :log info "[Nafa 11/13] Peer Serveur central WireGuard connecté ({{{serverEndpointHost}}}:{{{serverEndpointPort}}})."
} on-error={
    /interface wireguard peers set [find interface="wg-nafa"] public-key="{{{serverPublicKey}}}" endpoint-address="{{{serverEndpointHost}}}" endpoint-port={{{serverEndpointPort}}} allowed-address={{{allowedAddress}}}
    :log info "[Nafa 11/13] Peer Serveur central WireGuard mis à jour."
}

{{#if radiusEnabled}}
# ================================================================
# 11b. CLIENT RADIUS (Tickets partagés entre toutes les stations du propriétaire)
# ================================================================
# Le hotspot vérifie d'abord ses utilisateurs locaux (profil famille), puis interroge RADIUS.
:do {
    /radius remove [find comment="Nafa RADIUS central"]
} on-error={}

:do {
    /radius add service=hotspot address={{{radiusServerIp}}} secret="{{{radiusSecret}}}" src-address={{{radiusSrcAddress}}} timeout=3s comment="Nafa RADIUS central"
    :log info "[Nafa 11b/13] Client RADIUS configuré vers {{{radiusServerIp}}} (source {{{radiusSrcAddress}}})."
} on-error={
    :log warning "[Nafa 11b/13] Impossible d'ajouter le client RADIUS."
}

:do {
    /ip hotspot profile set [find name="nafa-hs-profile"] use-radius=yes radius-accounting=yes radius-interim-update=received
    :log info "[Nafa 11b/13] Hotspot nafa-hs-profile : authentification RADIUS activée."
} on-error={
    :log warning "[Nafa 11b/13] Impossible d'activer use-radius sur nafa-hs-profile."
}

{{/if}}
# ================================================================
# 12. INSTALLATION DU PORTAIL CAPTIF PERSONNALISÉ (hotspot/login.html)
# ================================================================
:log info "[Nafa 12/13] Installation de la page captive de redirection vers l'espace client..."
:do {
    /tool fetch mode=http url="{{{backendLoginTemplateUrl}}}" dst-path="hotspot/login.html" keep-result=yes
    :log info "[Nafa 12/13] Page captive 'hotspot/login.html' installée avec succès depuis le serveur central."
} on-error={
    :log warning "[Nafa 12/13] Téléchargement distant de login.html non abouti, écriture locale directe..."
    :do {
        /file add name="hotspot/login.html" contents="{{{inlineLoginHtml}}}"
        :log info "[Nafa 12/13] Page captive locale installée dans hotspot/login.html."
    } on-error={
        :log warning "[Nafa 12/13] Le fichier hotspot/login.html est déjà présent."
    }
}

# ================================================================
# 13. CHECK-IN WEBHOOK & HEARTBEAT (Validation de mise en service)
# ================================================================
:do { /system script remove [find name="nafa-checkin"] } on-error={}
/system script add name="nafa-checkin" dont-require-permissions=yes source={
    :log info "[Nafa 13/13] Envoi du signal de check-in au serveur central..."
    :local board [/system resource get board-name]
    :local ver [/system resource get version]
    :local up [/system resource get uptime]
    :do {
        /tool fetch mode=http url="{{{backendCheckinUrl}}}" http-method=post http-data="{\"token\":\"{{{onboardingToken}}}\",\"siteId\":\"{{{siteId}}}\",\"board\":\"$board\",\"version\":\"$ver\",\"uptime\":\"$up\"}" http-header-field="Content-Type: application/json" keep-result=no
        :log info "[Nafa 13/13] Check-in transmis avec succès au serveur central."
    } on-error={
        :log warning "[Nafa 13/13] Échec transmission check-in vers {{{backendCheckinUrl}}}. Vérifier la liaison WireGuard ou Internet."
    }
}

:do {
    /system scheduler add name="nafa-heartbeat" interval=5m on-event="nafa-checkin" start-time=startup comment="Heartbeat Nafa Wifi Zone"
    :log info "[Nafa 13/13] Scheduler heartbeat activé (synchronisation toutes les 5 minutes)."
} on-error={
    :log info "[Nafa 13/13] Scheduler heartbeat déjà configuré."
}

# Exécution immédiate du premier Check-in pour valider le statut actif
/system script run nafa-checkin

:log info "=== Configuration Nafa WiFi Zone terminée avec succès pour {{{siteNom}}} ! ==="
