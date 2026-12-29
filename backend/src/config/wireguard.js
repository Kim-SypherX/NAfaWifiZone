require('dotenv').config();

const rawHost = process.env.WG_SERVER_HOST || (process.env.WIREGUARD_SERVER_ENDPOINT ? process.env.WIREGUARD_SERVER_ENDPOINT.split(':')[0] : null);
const rawPort = process.env.WG_SERVER_PORT || (process.env.WIREGUARD_SERVER_ENDPOINT ? process.env.WIREGUARD_SERVER_ENDPOINT.split(':')[1] : null);
const rawPublicKey = process.env.WG_SERVER_PUBLIC_KEY || process.env.WIREGUARD_SERVER_PUBLIC_KEY;

// Toujours privilégier le domaine public ou l'IP publique, jamais une IP privée locale (ex: 192.168.x.x)
const isPrivateIp = (ip) => !ip || ip === '127.0.0.1' || ip.startsWith('192.168.') || ip.startsWith('10.');
const serverHost = (!rawHost || isPrivateIp(rawHost)) ? 'vpn.nafawifi.com' : rawHost;
const serverPort = rawPort || '51820';

// Clé publique fixe du serveur central WireGuard (32 octets base64, Curve25519)
const FALLBACK_CENTRAL_PUBLIC_KEY = 'h6l48arjSfnS7v7cCmbHgcZ8Oxpp233ztFfJCydFZSE=';
const serverPublicKey = (rawPublicKey && !rawPublicKey.includes('PLACEHOLDER') && rawPublicKey.length >= 40)
  ? rawPublicKey
  : FALLBACK_CENTRAL_PUBLIC_KEY;

module.exports = {
  serverHost,
  serverPort,
  serverEndpoint: `${serverHost}:${serverPort}`,
  serverPublicKey,
  subnetBase: process.env.WIREGUARD_SUBNET_BASE || '10.99',
  allowedSubnet: `${process.env.WIREGUARD_SUBNET_BASE || '10.99'}.0.0/16`,
};
