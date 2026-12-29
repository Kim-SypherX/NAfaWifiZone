const dgram = require('dgram');
const os = require('os');

/**
 * Service de découverte automatique du serveur Nafa WiFi Zone sur le réseau local (Wi-Fi).
 * Écoute les requêtes de découverte UDP sur le port 3555 et répond avec les informations du serveur.
 */

const DISCOVERY_PORT = 3555;
const DISCOVERY_REQUEST_TAG = 'NAFA_DISCOVER_SERVER';

/**
 * Récupère toutes les adresses IPv4 locales non internes (Wi-Fi, Ethernet, etc.)
 */
function getLocalIps() {
  const interfaces = os.networkInterfaces();
  const ips = [];

  for (const name of Object.keys(interfaces)) {
    for (const net of interfaces[name]) {
      if (net.family === 'IPv4' && !net.internal) {
        ips.push({
          interface: name,
          ip: net.address,
        });
      }
    }
  }

  return ips;
}

function startDiscoveryService(httpPort = 3000) {
  const socket = dgram.createSocket({ type: 'udp4', reuseAddr: true });

  socket.on('error', (err) => {
    console.warn('[DiscoveryService] Erreur UDP:', err.message);
  });

  socket.on('message', (msg, rinfo) => {
    const messageStr = msg.toString().trim();
    if (messageStr.includes(DISCOVERY_REQUEST_TAG) || messageStr.includes('NAFA_DISCOVERY')) {
      const availableIps = getLocalIps();
      const responsePayload = JSON.stringify({
        service: 'nafa-wifi-backend',
        name: 'Nafa WiFi Zone Server',
        port: httpPort,
        ips: availableIps.map((item) => item.ip),
        details: availableIps,
        timestamp: Date.now(),
      });

      const responseBuffer = Buffer.from(responsePayload);
      socket.send(responseBuffer, 0, responseBuffer.length, rinfo.port, rinfo.address, (err) => {
        if (err) {
          console.warn('[DiscoveryService] Échec de réponse au client:', err.message);
        } else {
          console.log(`[DiscoveryService] Réponse envoyée au client mobile: ${rinfo.address}:${rinfo.port}`);
        }
      });
    }
  });

  socket.on('listening', () => {
    const address = socket.address();
    console.log(`[DiscoveryService] Découverte UDP active sur 0.0.0.0:${address.port}`);
    console.log(`[DiscoveryService] IPs Wi-Fi / Réseau local détectées :`, getLocalIps().map((i) => `${i.interface}: ${i.ip}`).join(', '));
  });

  try {
    socket.bind(DISCOVERY_PORT, '0.0.0.0');
  } catch (err) {
    console.warn('[DiscoveryService] Impossible d\'écouter sur le port UDP 3555:', err.message);
  }

  return socket;
}

module.exports = {
  startDiscoveryService,
  getLocalIps,
};
