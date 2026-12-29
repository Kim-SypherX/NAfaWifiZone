require('dotenv').config();

const wgConfig = require('./wireguard');

/**
 * Configuration du serveur RADIUS central (FreeRADIUS + rlm_rest).
 *
 * RADIUS_ENABLED=false (defaut) : comportement historique, chaque ticket est pousse
 *   comme utilisateur hotspot local sur le routeur de sa station uniquement.
 * RADIUS_ENABLED=true : les tickets sont verifies par FreeRADIUS aupres de ce backend
 *   et deviennent valables sur toutes les stations actives du meme proprietaire.
 */
module.exports = {
  enabled: String(process.env.RADIUS_ENABLED || 'false').toLowerCase() === 'true',

  // Secret partage routeur <-> FreeRADIUS (clients.conf et /radius des MikroTik)
  sharedSecret: process.env.RADIUS_SECRET || '',

  // Jeton d'appel FreeRADIUS -> backend (endpoints /radius/*)
  apiToken: process.env.RADIUS_API_TOKEN || '',

  // Adresse du serveur RADIUS vue depuis les routeurs. Par defaut : l'IP tunnel
  // du serveur pour la station (10.99.X.1), deja utilisee par le check-in.
  serverIp: process.env.RADIUS_SERVER_IP || '',

  // Intervalle des mises a jour de comptabilite envoyees par les routeurs
  interimSeconds: parseInt(process.env.RADIUS_INTERIM_SECONDS, 10) || 300,

  // Une session sans mise a jour depuis ce delai est consideree comme morte
  staleSessionSeconds: parseInt(process.env.RADIUS_STALE_SECONDS, 10) || 900,

  // Prefixe des IP tunnel : 10.99.X.2 -> station dont subnetOctet = X
  subnetBase: wgConfig.subnetBase,
};
