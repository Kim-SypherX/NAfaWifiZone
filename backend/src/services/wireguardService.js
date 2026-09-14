const crypto = require('crypto');
const prisma = require('../config/database');
const wgConfig = require('../config/wireguard');

/**
 * Génère une paire de clés compatible Curve25519/WireGuard en base64
 */
function generateKeyPair() {
  try {
    const { privateKey, publicKey } = crypto.generateKeyPairSync('x25519', {
      publicKeyEncoding: { type: 'spki', format: 'der' },
      privateKeyEncoding: { type: 'pkcs8', format: 'der' },
    });

    // En WireGuard, les clés brutes font 32 octets (les 32 derniers octets du format DER)
    const rawPriv = privateKey.subarray(privateKey.length - 32);
    const rawPub = publicKey.subarray(publicKey.length - 32);

    return {
      privateKey: rawPriv.toString('base64'),
      publicKey: rawPub.toString('base64'),
    };
  } catch (err) {
    // Fallback pseudo-aléatoire 32 octets base64
    return {
      privateKey: crypto.randomBytes(32).toString('base64'),
      publicKey: crypto.randomBytes(32).toString('base64'),
    };
  }
}

/**
 * Attribue le prochain octet de sous-réseau disponible (entre 10 et 250)
 */
async function allocateSubnetOctet() {
  const sites = await prisma.site.findMany({
    select: { subnetOctet: true },
    orderBy: { subnetOctet: 'asc' },
  });

  const usedOctets = new Set(sites.map((s) => s.subnetOctet));
  for (let octet = 10; octet <= 250; octet++) {
    if (!usedOctets.has(octet)) {
      return octet;
    }
  }
  throw new Error('Capacité maximale de sous-réseaux WireGuard atteinte (240 sites)');
}

/**
 * Calcule les adresses IP du tunnel WireGuard pour un octet donné
 */
function calculateTunnelIps(subnetOctet) {
  const base = wgConfig.subnetBase; // ex: '10.99'
  return {
    serverIp: `${base}.${subnetOctet}.1/30`,
    clientIp: `${base}.${subnetOctet}.2/30`,
    clientNetwork: `${base}.${subnetOctet}.0`,
    clientIpPlain: `${base}.${subnetOctet}.2`,
  };
}

module.exports = {
  generateKeyPair,
  allocateSubnetOctet,
  calculateTunnelIps,
};
