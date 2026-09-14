# ================================================================
# SCRIPT D'ONBOARDING AUTOMATIQUE — PLATEFORME NAFA WIFI ZONE
# Site : {{siteNom}} (ID: {{siteId}})
# Date de génération : {{generatedDate}}
# ================================================================

:log info "=== Début de configuration Nafa WiFi Zone pour {{siteNom}} ==="

# 1. Activation de l'API RouterOS pour le pilotage à distance
/ip service set api disabled=no port=8728
:log info "[Nafa] Service API RouterOS activé sur le port 8728."

# 2. Configuration de l'interface WireGuard
:do {
    /interface wireguard add name=wg-nafa listen-port=13231 private-key="{{clientPrivateKey}}" comment="Tunnel Nafa Wifi Zone vers serveur central"
    :log info "[Nafa] Interface Wireguard wg-nafa créée."
} on-error={
    :log warning "[Nafa] L'interface wg-nafa existe déjà ou erreur lors de la création."
}

# 3. Attribution de l'adresse IP du tunnel
:do {
    /ip address add address={{tunnelIp}} interface=wg-nafa comment="IP tunnel Nafa Wifi Zone"
    :log info "[Nafa] Adresse IP {{tunnelIp}} assignée à wg-nafa."
} on-error={
    :log warning "[Nafa] Adresse IP déjà attribuée."
}

# 4. Ajout du Peer Serveur Central WireGuard
:do {
    /interface wireguard peers add interface=wg-nafa public-key="{{serverPublicKey}}" endpoint-address="{{serverEndpointHost}}" endpoint-port={{serverEndpointPort}} allowed-address={{allowedAddress}} persistent-keepalive=25s comment="Peer Nafa Central Hub"
    :log info "[Nafa] Peer Serveur central ajouté."
} on-error={
    :log warning "[Nafa] Le peer existe déjà."
}

# 5. Profils Hotspot pour les tickets Nafa Wifi Zone
:do {
    /ip hotspot user profile add name="nafa-default" keepalive-timeout=2m shared-users=1 status-autorefresh=1m
    :log info "[Nafa] Profil Hotspot nafa-default créé."
} on-error={
    :log info "[Nafa] Profil Hotspot déjà présent."
}

# 6. Script de Check-in (Envoi de webhook au serveur central pour valider l'onboarding)
/system script add name="nafa-checkin" dont-require-permissions=yes source={
    :log info "[Nafa] Envoi du signal de check-in..."
    :do {
        /tool fetch mode=http url="{{backendCheckinUrl}}" http-method=post http-data="{\"token\":\"{{onboardingToken}}\",\"siteId\":\"{{siteId}}\"}" http-header-field="Content-Type: application/json" keep-result=no
        :log info "[Nafa] Check-in transmis avec succès au serveur central."
    } on-error={
        :log warning "[Nafa] Échec transmission check-in. Vérifier la connexion Internet."
    }
}

# 7. Planificateur (Scheduler) pour synchronisation toutes les 5 minutes
:do {
    /system scheduler add name="nafa-heartbeat" interval=5m on-event="nafa-checkin" start-time=startup comment="Heartbeat Nafa Wifi Zone"
    :log info "[Nafa] Scheduler heartbeat activé."
} on-error={
    :log info "[Nafa] Scheduler heartbeat déjà configuré."
}

# 8. Exécution immédiate du premier Check-in
/system script run nafa-checkin

:log info "=== Configuration Nafa WiFi Zone terminée avec succès ! ==="
