const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const handlebars = require('handlebars');
const wgConfig = require('../config/wireguard');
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
 * 9. Check-in Webhook & Heartbeat
 */
function generateOnboardingScript(site, appUrl = process.env.APP_URL || 'http://localhost:3000') {
  const template = getCompiledTemplate();
  const subnetOctet = site.subnetOctet || 10;
  const tunnelIps = calculateTunnelIps(subnetOctet);
  const serverTunnelIp = tunnelIps.serverIp.split('/')[0]; // Ex: 10.99.10.1

  const [serverHost, serverPort] = wgConfig.serverEndpoint.split(':');

  // Adressage LAN et DHCP basé sur le sous-réseau alloué
  const lanPrefix = `10.${subnetOctet}.1`;
  const lanIp = `${lanPrefix}.1/24`;
  const lanPool = `${lanPrefix}.10-${lanPrefix}.254`;
  const lanGateway = `${lanPrefix}.1`;
  const lanNetwork = `${lanPrefix}.0/24`;

  // Compte API dédié (jamais l'admin par défaut)
  const apiUser = site.mikrotikUser && site.mikrotikUser !== 'admin' ? site.mikrotikUser : 'nafa_api';
  const apiPassword = site.mikrotikPassword && site.mikrotikPassword.trim() !== ''
    ? site.mikrotikPassword
    : crypto.randomBytes(8).toString('hex');

  // Traitement dynamique de CHAQUE formule tarifaire saisie
  const rawProfils = site.profils && site.profils.length > 0 ? site.profils : [
    { nom: 'Pass 1 Heure', duree: 60, debit: '2M/2M', prix: 100 },
    { nom: 'Pass 3 Heures', duree: 180, debit: '3M/3M', prix: 250 },
    { nom: 'Pass 24 Heures', duree: 1440, debit: '5M/5M', prix: 500 },
    { nom: 'Pass 1 Mois', duree: 43200, debit: '10M/10M', prix: 10000 },
  ];

  const formattedProfils = rawProfils.map((p) => ({
    nom: p.nom,
    slug: slugify(p.nom),
    debit: p.debit || '2M/2M',
    prix: p.prix,
    duree: p.duree,
    sessionTimeout: formatRouterOSTime(p.duree),
  }));

  // Clé privée WireGuard garantie dynamique et unique (jamais de placeholder statique)
  let clientPrivateKey = site.wireguardPrivateKey;
  if (!clientPrivateKey || clientPrivateKey.includes('EXAMPLE') || clientPrivateKey.length < 40) {
    const keys = generateKeyPair();
    clientPrivateKey = keys.privateKey;
  }

  // URL du webhook de check-in (pas de localhost)
  const backendCheckinUrl = resolveBackendCheckinUrl(serverTunnelIp, appUrl);

  // Domaine Walled Garden (espace client joignable avant authentification)
  const walledGardenDomain = process.env.WALLED_GARDEN_DOMAIN || 'client.nafawifi.com';
  const siteSlug = slugify(site.nom || 'site-nafa');
  const dnsName = `${siteSlug}.nafa.lan`;

  const context = {
    siteId: site.id || `site-${subnetOctet}`,
    siteNom: site.nom || 'Nafa WiFi Zone',
    siteAdresse: site.adresse || 'Point d\'accès Hotspot',
    subnetOctet,
    generatedDate: new Date().toISOString(),

    // 1. LAN
    lanPrefix,
    lanIp,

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

    // 7. WALLED GARDEN
    walledGardenDomain,
    walledGardenWildcard: '.nafawifi.com',

    // 8. WIREGUARD
    clientPrivateKey,
    tunnelIp: tunnelIps.clientIp,
    tunnelNetwork: tunnelIps.clientNetwork,
    serverPublicKey: wgConfig.serverPublicKey,
    serverEndpointHost: serverHost || '127.0.0.1',
    serverEndpointPort: serverPort || 51820,
    allowedAddress: wgConfig.allowedSubnet,

    // 9. CHECK-IN
    backendCheckinUrl,
    onboardingToken: site.onboardingToken || crypto.randomBytes(16).toString('hex'),
  };

  return template(context);
}

module.exports = {
  generateOnboardingScript,
  slugify,
  formatRouterOSTime,
  resolveBackendCheckinUrl,
};
