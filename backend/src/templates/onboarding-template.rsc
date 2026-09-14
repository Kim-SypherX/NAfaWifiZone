# ================================================================
# SCRIPT D'ONBOARDING AUTOMATIQUE — PLATEFORME NAFA WIFI ZONE
# Site : {{{siteNom}}} (ID: {{{siteId}}})
# Adresse : {{{siteAdresse}}}
# Date de génération : {{{generatedDate}}}
# ================================================================

:log info "=== [Nafa] Début de configuration automatique pour {{{siteNom}}} ==="

# ================================================================
# 1. ADRESSAGE LAN (Interface ether2)
# ================================================================
:do {
    /ip address add address={{{lanIp}}} interface=ether2 comment="Adresse LAN Hotspot Nafa ({{{siteNom}}})"
    :log info "[Nafa 1/9] Adresse IP LAN {{{lanIp}}} assignée à ether2."
} on-error={
    :log warning "[Nafa 1/9] L'adresse LAN {{{lanIp}}} est déjà présente sur ether2."
}

# ================================================================
# 2. POOL IP + DHCP SERVER
# ================================================================
:do {
    /ip pool add name="nafa-pool" ranges={{{lanPool}}} comment="Pool IP Hotspot Nafa"
    :log info "[Nafa 2/9] Pool IP nafa-pool ({{{lanPool}}}) créé."
} on-error={
    :log warning "[Nafa 2/9] Le pool nafa-pool existe déjà."
}

:do {
    /ip dhcp-server add name="dhcp-nafa" interface=ether2 address-pool="nafa-pool" lease-time=1h disabled=no comment="Serveur DHCP Hotspot Nafa"
    :log info "[Nafa 2/9] Serveur DHCP dhcp-nafa configuré sur ether2."
} on-error={
    :log warning "[Nafa 2/9] Le serveur DHCP dhcp-nafa existe déjà."
}

:do {
    /ip dhcp-server network add address={{{lanNetwork}}} gateway={{{lanGateway}}} dns-server=8.8.8.8,1.1.1.1 comment="Réseau clients Hotspot Nafa"
    :log info "[Nafa 2/9] Réseau DHCP {{{lanNetwork}}} configuré (Gateway: {{{lanGateway}}}, DNS: 8.8.8.8, 1.1.1.1)."
} on-error={
    :log warning "[Nafa 2/9] Le réseau DHCP {{{lanNetwork}}} est déjà configuré."
}

# ================================================================
# 3. NAT (Masquerade WAN sur ether1)
# ================================================================
:do {
    /ip firewall nat add chain=srcnat out-interface=ether1 action=masquerade comment="Masquerade WAN ether1 Nafa"
    :log info "[Nafa 3/9] Règle NAT Masquerade activée sur ether1."
} on-error={
    :log warning "[Nafa 3/9] Règle NAT Masquerade déjà présente."
}

# ================================================================
# 4. UTILISATEUR API DÉDIÉ (Droits restreints)
# ================================================================
/ip service set api disabled=no port=8728
:log info "[Nafa 4/9] Service API RouterOS activé sur le port 8728."

:do {
    /user group add name="nafa-api-group" policy="api,read,write,test" comment="Groupe restreint pour API backend Nafa"
    :log info "[Nafa 4/9] Groupe nafa-api-group créé avec droits restreints (api,read,write,test)."
} on-error={
    :log info "[Nafa 4/9] Groupe nafa-api-group déjà existant."
}

:do {
    /user add name="{{{apiUser}}}" group="nafa-api-group" password="{{{apiPassword}}}" comment="Compte API backend Nafa"
    :log info "[Nafa 4/9] Utilisateur API dédié '{{{apiUser}}}' créé avec succès."
} on-error={
    /user set [find name="{{{apiUser}}}"] password="{{{apiPassword}}}" group="nafa-api-group"
    :log info "[Nafa 4/9] Utilisateur API dédié '{{{apiUser}}}' mis à jour."
}

# ================================================================
# 5. PROFILS HOTSPOT — UN PAR FORMULE SAISIE
# ================================================================
{{#each profils}}
:do {
    /ip hotspot user profile add name="{{{slug}}}" rate-limit="{{{debit}}}" session-timeout={{{sessionTimeout}}} shared-users=1 keepalive-timeout=2m status-autorefresh=1m comment="Formule: {{{nom}}} ({{{prix}}} FCFA)"
    :log info "[Nafa 5/9] Profil Hotspot '{{{slug}}}' créé [Débit: {{{debit}}}, Timeout: {{{sessionTimeout}}}]."
} on-error={
    /ip hotspot user profile set [find name="{{{slug}}}"] rate-limit="{{{debit}}}" session-timeout={{{sessionTimeout}}}
    :log info "[Nafa 5/9] Profil Hotspot '{{{slug}}}' mis à jour."
}
{{/each}}

# ================================================================
# 6. SERVEUR HOTSPOT (Portail Captif sur ether2)
# ================================================================
:do {
    /ip hotspot profile add name="nafa-hs-profile" hotspot-address={{{lanGateway}}} dns-name="{{{dnsName}}}" html-directory="hotspot" login-by=http-chap,http-pap,mac-cookie comment="Profil Portail Captif Nafa"
    :log info "[Nafa 6/9] Profil serveur Hotspot nafa-hs-profile créé (IP: {{{lanGateway}}}, DNS: {{{dnsName}}})."
} on-error={
    /ip hotspot profile set [find name="nafa-hs-profile"] hotspot-address={{{lanGateway}}} dns-name="{{{dnsName}}}"
    :log info "[Nafa 6/9] Profil serveur Hotspot nafa-hs-profile actualisé."
}

:do {
    /ip hotspot add name="nafa-hotspot" interface=ether2 address-pool="nafa-pool" profile="nafa-hs-profile" disabled=no comment="Serveur Hotspot Nafa sur ether2"
    :log info "[Nafa 6/9] Serveur Hotspot nafa-hotspot activé avec succès sur ether2."
} on-error={
    :log info "[Nafa 6/9] Serveur Hotspot nafa-hotspot déjà présent sur ether2."
}

# ================================================================
# 7. WALLED GARDEN (Accès domaine client avant authentification)
# ================================================================
:do {
    /ip hotspot walled-garden add dst-host="{{{walledGardenDomain}}}" action=allow comment="Accès Portail Espace Client Nafa avant auth"
    :log info "[Nafa 7/9] Walled Garden configuré pour {{{walledGardenDomain}}}."
} on-error={
    :log info "[Nafa 7/9] Règle Walled Garden déjà existante pour {{{walledGardenDomain}}}."
}

:do {
    /ip hotspot walled-garden add dst-host="*{{{walledGardenWildcard}}}" action=allow comment="Accès sous-domaines Nafa"
} on-error={}

# ================================================================
# 8. CLIENT WIREGUARD (Tunnel VPN sécurisé vers hub central)
# ================================================================
:do {
    /interface wireguard add name=wg-nafa listen-port=13231 private-key="{{{clientPrivateKey}}}" comment="Tunnel Nafa Wifi Zone vers serveur central"
    :log info "[Nafa 8/9] Interface WireGuard wg-nafa initialisée."
} on-error={
    /interface wireguard set [find name="wg-nafa"] private-key="{{{clientPrivateKey}}}"
    :log info "[Nafa 8/9] Interface WireGuard wg-nafa mise à jour."
}

:do {
    /ip address add address={{{tunnelIp}}} interface=wg-nafa comment="IP tunnel VPN Nafa"
    :log info "[Nafa 8/9] Adresse IP VPN {{{tunnelIp}}} assignée à wg-nafa."
} on-error={
    :log info "[Nafa 8/9] Adresse IP VPN déjà assignée à wg-nafa."
}

:do {
    /interface wireguard peers add interface=wg-nafa public-key="{{{serverPublicKey}}}" endpoint-address="{{{serverEndpointHost}}}" endpoint-port={{{serverEndpointPort}}} allowed-address={{{allowedAddress}}} persistent-keepalive=25s comment="Peer Nafa Central Hub"
    :log info "[Nafa 8/9] Peer Serveur central WireGuard connecté ({{{serverEndpointHost}}}:{{{serverEndpointPort}}})."
} on-error={
    /interface wireguard peers set [find interface="wg-nafa"] public-key="{{{serverPublicKey}}}" endpoint-address="{{{serverEndpointHost}}}" endpoint-port={{{serverEndpointPort}}} allowed-address={{{allowedAddress}}}
    :log info "[Nafa 8/9] Peer Serveur central WireGuard mis à jour."
}

# ================================================================
# 9. CHECK-IN WEBHOOK & HEARTBEAT (Validation de mise en service)
# ================================================================
/system script add name="nafa-checkin" dont-require-permissions=yes source={
    :log info "[Nafa 9/9] Envoi du signal de check-in au serveur central..."
    :do {
        /tool fetch mode=http url="{{{backendCheckinUrl}}}" http-method=post http-data="{\"token\":\"{{{onboardingToken}}}\",\"siteId\":\"{{{siteId}}}\"}" http-header-field="Content-Type: application/json" keep-result=no
        :log info "[Nafa 9/9] Check-in transmis avec succès au serveur central."
    } on-error={
        :log warning "[Nafa 9/9] Échec transmission check-in vers {{{backendCheckinUrl}}}. Vérifier la liaison WireGuard ou Internet."
    }
}

:do {
    /system scheduler add name="nafa-heartbeat" interval=5m on-event="nafa-checkin" start-time=startup comment="Heartbeat Nafa Wifi Zone"
    :log info "[Nafa 9/9] Scheduler heartbeat activé (synchronisation toutes les 5 minutes)."
} on-error={
    :log info "[Nafa 9/9] Scheduler heartbeat déjà configuré."
}

# Exécution immédiate du premier Check-in pour valider le statut actif
/system script run nafa-checkin

:log info "=== Configuration Nafa WiFi Zone terminée avec succès pour {{{siteNom}}} ! ==="
