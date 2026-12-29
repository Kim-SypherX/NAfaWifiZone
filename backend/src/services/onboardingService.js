const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const handlebars = require('handlebars');
const wgConfig = require('../config/wireguard');
const radiusConfig = require('../config/radius');
const { calculateTunnelIps, generateKeyPair } = require('./wireguardService');

const templatePath = path.join(__dirname, '../templates/onboarding-template.rsc');
let compiledTemplate = null;

function getCompiledTemplate() {
  if (!compiledTemplate) {
    const templateSource = fs.readFileSync(templatePath, 'utf8');
    compiledTemplate = handlebars.compile(templateSource);
  }
  return compiledTemplate;
}

/**
 * Convertit une chaîne de caractères en slug compatible RouterOS
 * Ex: "Pass 1 Heure" -> "pass-1-heure"
 */
function slugify(text) {
  if (!text) return 'profil-default';
  return text
    .toString()
    .toLowerCase()
    .trim()
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '');
}

/**
 * Convertit une durée en minutes au format RouterOS
 * Ex: 60 min -> 1h00m00s, 180 min -> 3h00m00s, 1440 min -> 1d00h00m00s, 43200 min -> 30d00h00m00s
 */
function formatRouterOSTime(minutes) {
  const m = parseInt(minutes, 10) || 60;
  const days = Math.floor(m / 1440);
  const hours = Math.floor((m % 1440) / 60);
  const mins = m % 60;
  const secs = 0;

  if (days > 0) {
    return `${days}d${String(hours).padStart(2, '0')}h${String(mins).padStart(2, '0')}m${String(secs).padStart(2, '0')}s`;
  }
  return `${hours}h${String(mins).padStart(2, '0')}m${String(secs).padStart(2, '0')}s`;
}

/**
 * Convertit une durée en minutes en intervalle RouterOS
 * Ex: 60 min -> 1h, 180 min -> 3h, 600 min -> 10h, 1440 min -> 24h, 10080 min -> 7d, 43200 min -> 30d
 */
function formatRouterOSInterval(minutes) {
  const m = parseInt(minutes, 10) || 60;
  if (m >= 2880 && m % 1440 === 0) {
    const days = m / 1440;
    return `${days}d`;
  }
  if (m >= 60 && m % 60 === 0) {
    const hours = m / 60;
    return `${hours}h`;
  }
  return `${m}m`;
}

/**
 * Détermine l'URL de check-in joignable depuis le routeur MikroTik
 * Règle impérative : JAMAIS localhost ni 127.0.0.1
 */
function resolveBackendCheckinUrl(serverTunnelIp, appUrl) {
  if (process.env.PUBLIC_API_URL && !process.env.PUBLIC_API_URL.includes('localhost')) {
    return `${process.env.PUBLIC_API_URL.replace(/\/$/, '')}/onboarding/checkin`;
  }
  if (appUrl && !appUrl.includes('localhost') && !appUrl.includes('127.0.0.1')) {
    return `${appUrl.replace(/\/$/, '')}/onboarding/checkin`;
  }
  // En local/développement : joignable de façon garantie à travers le tunnel WireGuard
  return `http://${serverTunnelIp}:3000/onboarding/checkin`;
}

/**
 * Détermine l'URL de téléchargement de la page de login captive personnalisée
 */
function resolveBackendLoginTemplateUrl(serverTunnelIp, appUrl, siteId) {
  if (process.env.PUBLIC_API_URL && !process.env.PUBLIC_API_URL.includes('localhost')) {
    return `${process.env.PUBLIC_API_URL.replace(/\/$/, '')}/onboarding/login-template/${siteId}`;
  }
  if (appUrl && !appUrl.includes('localhost') && !appUrl.includes('127.0.0.1')) {
    return `${appUrl.replace(/\/$/, '')}/onboarding/login-template/${siteId}`;
  }
  return `http://${serverTunnelIp}:3000/onboarding/login-template/${siteId}`;
}

/**
 * Génère le contenu HTML complet de la page captive de redirection login.html
 * Transmet $(hotspot-id), $(mac-esc), $(link-login-only), $(link-orig-esc) à l'espace client
 */
function generateCaptiveLoginHtml(site, clientAppUrl = process.env.CLIENT_APP_URL || 'https://client.nafawifi.com') {
  const siteNom = site.nom || 'Nafa WiFi Zone';
  const siteId = site.id || 'site-nafa';
  const targetRedirectUrl = `${clientAppUrl}/?hotspotId=$(hotspot-id)&mac=$(mac-esc)&linkLoginOnly=$(link-login-only)&linkOrig=$(link-orig-esc)&siteId=${siteId}`;

  return `<!DOCTYPE html>
<html lang="fr">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Connexion — ${siteNom}</title>
    <meta http-equiv="refresh" content="0; url=${targetRedirectUrl}">
    <style>
        body {
            background-color: #0B0F19;
            color: #FFFFFF;
            font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
            display: flex;
            align-items: center;
            justify-content: center;
            min-height: 100vh;
            margin: 0;
            padding: 20px;
            box-sizing: border-box;
            text-align: center;
        }
        .card {
            background: #151D2F;
            border: 1px solid #1E293B;
            border-radius: 20px;
            padding: 32px 24px;
            max-width: 400px;
            width: 100%;
            box-shadow: 0 10px 30px rgba(0,0,0,0.5);
        }
        .spinner {
            border: 3px solid rgba(16, 185, 129, 0.2);
            border-top: 3px solid #10B981;
            border-radius: 50%;
            width: 44px;
            height: 44px;
            animation: spin 1s linear infinite;
            margin: 0 auto 20px auto;
        }
        @keyframes spin { 0% { transform: rotate(0deg); } 100% { transform: rotate(360deg); } }
        h1 { font-size: 20px; color: #10B981; margin: 0 0 10px 0; font-weight: 700; }
        p { font-size: 14px; color: #94A3B8; margin: 0 0 24px 0; line-height: 1.5; }
        .btn {
            display: inline-block;
            background: #10B981;
            color: #FFFFFF;
            text-decoration: none;
            padding: 12px 24px;
            border-radius: 12px;
            font-weight: 600;
            font-size: 14px;
        }
    </style>
    <script type="text/javascript">
        window.location.replace("${targetRedirectUrl}");
    </script>
</head>
<body>
    <div class="card">
        <div class="spinner"></div>
        <h1>Nafa WiFi Zone</h1>
        <p>Redirection vers le portail de connexion de <strong>${siteNom}</strong>...</p>
        <a class="btn" href="${targetRedirectUrl}">Accéder à Internet</a>
    </div>
</body>
</html>`;
}

/**
 * Plan d'adressage LAN d'un site : passerelle, pool DHCP clients et plage
 * reservee aux equipements (antennes / points d'acces) hors du pool, exemptee
 * du portail captif par le script d'onboarding.
 */
function computeLanPlan(site) {
  const subnetOctet = site.subnetOctet || 10;
  let lanPrefix = `10.${subnetOctet}.1`;
  let gwLast = 1;
  let poolStart = 10;

  const customLan = (site.customLanIp || site.lanIp || '').trim();
  if (customLan) {
    const cleanIp = customLan.split('/')[0].trim();
    const parts = cleanIp.split('.');
    if (parts.length === 4 && parts.every((p) => p !== '' && !isNaN(p) && parseInt(p, 10) >= 0 && parseInt(p, 10) <= 255)) {
      lanPrefix = `${parts[0]}.${parts[1]}.${parts[2]}`;
      gwLast = parseInt(parts[3], 10);
      poolStart = gwLast < 10 ? 10 : (gwLast + 5 < 250 ? gwLast + 5 : 2);
    }
  }

  const lanGateway = `${lanPrefix}.${gwLast}`;
  const equipementIps = [];
  for (let host = gwLast + 1; host < poolStart && equipementIps.length < 8; host++) {
    equipementIps.push(`${lanPrefix}.${host}`);
  }

  return {
    lanPrefix,
    lanGateway,
    lanPool: `${lanPrefix}.${poolStart}-${lanPrefix}.254`,
    lanNetwork: `${lanPrefix}.0/24`,
    lanNetworkAddress: `${lanPrefix}.0`,
    lanIp: `${lanGateway}/24`,
    equipementIps,
  };
}

/**
 * Génère le script .rsc complet pour un site spécifique
 * Respecte strictement les 9 blocs ordonnés :
 * 1. Adressage LAN
 * 2. Pool IP + DHCP Server
 * 3. NAT Masquerade
 * 4. Utilisateur API dédié
 * 5. Profils Hotspot (un par formule)
 * 6. Serveur Hotspot
 * 7. Walled Garden
 * 8. Client WireGuard
 *    + Installation page captive login.html
 * 9. Check-in Webhook & Heartbeat
 */
function generateOnboardingScript(site, appUrl = process.env.APP_URL || 'http://localhost:3000') {
  const template = getCompiledTemplate();
  const subnetOctet = site.subnetOctet || 10;
  const tunnelIps = calculateTunnelIps(subnetOctet);
  const serverTunnelIp = tunnelIps.serverIp.split('/')[0]; // Ex: 10.99.10.1

  // Clé publique fixe du serveur central (vérification stricte de validité)
  const serverPublicKey = wgConfig.serverPublicKey;
  if (!serverPublicKey || serverPublicKey.includes('PLACEHOLDER') || serverPublicKey.length < 40) {
    throw new Error('Configuration WireGuard invalide : WG_SERVER_PUBLIC_KEY contient un placeholder ou est invalide.');
  }

  // Hôte public ou domaine (jamais une IP locale privée)
  const serverEndpointHost = wgConfig.serverHost;
  const serverEndpointPort = wgConfig.serverPort || 51820;

  const {
    lanPrefix, lanGateway, lanPool, lanNetwork, lanIp, equipementIps,
  } = computeLanPlan(site);

  // Compte API dédié (jamais l'admin par défaut)
  const apiUser = site.mikrotikUser && site.mikrotikUser !== 'admin' ? site.mikrotikUser : 'nafa_api';
  const apiPassword = site.mikrotikPassword && site.mikrotikPassword.trim() !== ''
    ? site.mikrotikPassword
    : crypto.randomBytes(8).toString('hex');

  // Traitement dynamique de CHAQUE formule tarifaire saisie avec moteur d'expiration Mikhmon
  const rawProfils = site.profils && site.profils.length > 0 ? site.profils : [
    { nom: 'Pass 1 Heure', duree: 60, debit: '2M/2M', prix: 100 },
    { nom: 'Pass 3 Heures', duree: 180, debit: '3M/3M', prix: 250 },
    { nom: 'Pass 24 Heures', duree: 1440, debit: '5M/5M', prix: 500 },
    { nom: 'Pass 1 Mois', duree: 43200, debit: '10M/10M', prix: 10000 },
  ];

  const formattedProfils = rawProfils.map((p, idx) => {
    const baseSecs = 135 + (idx * 7); // ~2m15s, 2m22s, etc. (décalé pour éviter pic CPU)
    const m = Math.floor(baseSecs / 60);
    const s = baseSecs % 60;
    const monitorInterval = `${m}m${String(s).padStart(2, '0')}s`;

    return {
      nom: p.nom,
      slug: slugify(p.nom),
      debit: p.debit || '2M/2M',
      prix: p.prix,
      duree: p.duree,
      sessionTimeout: formatRouterOSTime(p.duree),
      intervalStr: formatRouterOSInterval(p.duree),
      monitorInterval,
    };
  });

  // Clé privée WireGuard garantie dynamique et unique (jamais de placeholder statique)
  let clientPrivateKey = site.wireguardPrivateKey;
  if (!clientPrivateKey || clientPrivateKey.includes('EXAMPLE') || clientPrivateKey.includes('PLACEHOLDER') || clientPrivateKey.length < 40) {
    const keys = generateKeyPair();
    clientPrivateKey = keys.privateKey;
  }

  // URL du webhook de check-in (pas de localhost)
  const backendCheckinUrl = resolveBackendCheckinUrl(serverTunnelIp, appUrl);

  // URL de récupération du template de login pour le routeur
  const backendLoginTemplateUrl = resolveBackendLoginTemplateUrl(serverTunnelIp, appUrl, site.id || `site-${subnetOctet}`);

  // Page de login captive inline de secours (compacte avec guillemets échappés pour RouterOS)
  const clientAppUrl = process.env.CLIENT_APP_URL || 'https://client.nafawifi.com';
  const rawHtml = generateCaptiveLoginHtml(site, clientAppUrl);
  const inlineLoginHtml = rawHtml.replace(/"/g, '\\"').replace(/\r?\n/g, '');

  // Domaine Walled Garden (espace client joignable avant authentification)
  const walledGardenDomain = process.env.WALLED_GARDEN_DOMAIN || 'client.nafawifi.com';
  const siteSlug = slugify(site.nom || 'site-nafa');
  const dnsName = `${siteSlug}.wifi`;

  const context = {
    siteId: site.id || `site-${subnetOctet}`,
    siteNom: site.nom || 'Nafa WiFi Zone',
    siteAdresse: site.adresse || 'Point d\'accès Hotspot',
    subnetOctet,
    generatedDate: new Date().toISOString(),
    timeZone: site.timezone || 'Africa/Ouagadougou',

    // 1. LAN & BRIDGE
    lanPrefix,
    lanIp,
    lanNetworkAddress: `${lanPrefix}.0`,

    // 2. POOL & DHCP
    lanPool,
    lanGateway,
    lanNetwork,

    // 4. API DÉDIÉ
    apiUser,
    apiPassword,

    // 5. PROFILS
    profils: formattedProfils,

    // 6. SERVEUR HOTSPOT
    dnsName,

    // 6b. EQUIPEMENTS (antennes / points d'acces) : IP de gestion exemptees du portail
    equipementIps,
    wifiSsid: (site.ssid || site.nom || 'Nafa WiFi').replace(/[\r\n"$\[\]{};\\]/g, ' ').trim().slice(0, 32),

    // 7. WALLED GARDEN
    walledGardenDomain,
    walledGardenWildcard: '.nafawifi.com',

    // 8. WIREGUARD
    clientPrivateKey,
    tunnelIp: tunnelIps.clientIp,
    tunnelNetwork: tunnelIps.clientNetwork,
    serverPublicKey,
    serverEndpointHost,
    serverEndpointPort,
    allowedAddress: wgConfig.allowedSubnet,

    // 8b. RADIUS central (tickets partages entre stations)
    radiusEnabled: radiusConfig.enabled && Boolean(radiusConfig.sharedSecret),
    radiusServerIp: radiusConfig.serverIp || serverTunnelIp,
    radiusSecret: radiusConfig.sharedSecret,
    radiusSrcAddress: tunnelIps.clientIpPlain,

    // INSTALLATION PAGE CAPTIVE
    backendLoginTemplateUrl,
    inlineLoginHtml,

    // 9. CHECK-IN
    backendCheckinUrl,
    onboardingToken: site.onboardingToken || crypto.randomBytes(16).toString('hex'),
  };

  return template(context);
}

module.exports = {
  computeLanPlan,
  generateOnboardingScript,
  generateCaptiveLoginHtml,
  slugify,
  formatRouterOSTime,
  formatRouterOSInterval,
  resolveBackendCheckinUrl,
  resolveBackendLoginTemplateUrl,
};
