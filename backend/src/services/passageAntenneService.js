/**
 * Passage temporaire, sur le routeur MikroTik du site, entre le serveur Nafa et une antenne
 * branchee sur l'un de ses ports.
 *
 *   serveur Nafa --(tunnel WireGuard)--> routeur:22220 --(dst-nat)--> antenne:22
 *
 * Toutes les regles portent le commentaire NAFA-CFG et sont retirees par fermer(), meme
 * apres une erreur. Les fonctions recoivent une connexion API RouterOS deja ouverte
 * (objet avec write(chemin, params)) pour rester testables.
 */

const MARQUE = 'NAFA-CFG';
const PORT_ECOUTE = 22220;
const IP_USINE_UBIQUITI = '192.168.1.20';
// Adresse prise par le routeur pour joindre l'antenne en usine, dans le meme /24 qu'elle
// (on evite .1 et .254, souvent utilisees par les box Internet)
function ipsLocales(ipUsine) {
  const base = ipUsine.split('.').slice(0, 3).join('.');
  return ['249', '248', '247'].map((d) => `${base}.${d}`).filter((ip) => ip !== ipUsine);
}

// Prefixes MAC (OUI) attribues a Ubiquiti
const OUI_UBIQUITI = new Set([
  '00:15:6D', '00:27:22', '04:18:D6', '0C:EA:14', '18:E8:29', '1C:6A:1B', '24:5A:4C', '24:A4:3C',
  '28:70:4E', '44:D9:E7', '60:22:32', '68:72:51', '68:D7:9A', '6C:63:F8', '70:A7:41', '74:83:C2',
  '74:AC:B9', '78:45:58', '78:8A:20', '80:2A:A8', '84:78:48', '94:2A:6F', '9C:05:D6', 'AC:8B:A9',
  'B4:FB:E4', 'D0:21:F9', 'D8:B3:70', 'DC:9F:DB', 'E0:63:DA', 'E4:38:83', 'F0:9F:C2', 'F4:92:BF',
  'F4:E2:C6', 'FC:EC:DA',
]);

const IP_OK = /^(25[0-5]|2[0-4]\d|1?\d?\d)(\.(25[0-5]|2[0-4]\d|1?\d?\d)){3}$/;
const PORT_OK = /^(ether|sfp)\d{1,2}$/;

function erreur(message, code, status = 409) {
  return Object.assign(new Error(message), { code, status });
}

function estUbiquiti(mac) {
  return OUI_UBIQUITI.has(String(mac || '').toUpperCase().slice(0, 8));
}

async function retirerMarques(conn, chemin) {
  try {
    const lignes = await conn.write(`${chemin}/print`, [`?comment=${MARQUE}`]);
    for (const l of lignes || []) await conn.write(`${chemin}/remove`, [`=.id=${l['.id']}`]);
  } catch (_) {
    // Menu absent (pas de hotspot) : rien a retirer
  }
}

/** Retire toutes les regles temporaires. */
async function fermer(conn) {
  await retirerMarques(conn, '/ip/firewall/nat');
  await retirerMarques(conn, '/ip/hotspot/ip-binding');
  await retirerMarques(conn, '/ip/address');
}

/** Interface ou poser l'adresse temporaire : le bridge si le port en fait partie. */
async function interfacePour(conn, port) {
  if (!port) return null;
  if (!PORT_OK.test(port)) throw erreur('Port invalide (ex : ether3).', 'PORT_INVALIDE', 400);
  const membres = await conn.write('/interface/bridge/port/print', [`?interface=${port}`]);
  return membres && membres[0] ? membres[0].bridge : port;
}

/**
 * Trouve l'antenne : IP donnee, sinon bail DHCP d'un appareil de la marque (airOS 8 en usine
 * demande une adresse ; seule Ubiquiti est reconnaissable par sa MAC), sinon adresse d'usine
 * du modele (192.168.1.20 pour airOS 6).
 */
async function trouverCible(conn, { ipActuelle, ipsConnues = [], ipUsine = IP_USINE_UBIQUITI, detecterMac = estUbiquiti, marque = 'Ubiquiti' }) {
  if (ipActuelle) {
    if (!IP_OK.test(ipActuelle)) throw erreur('Adresse IP actuelle de l\'antenne invalide.', 'IP_INVALIDE', 400);
    return { ip: ipActuelle, source: 'MANUELLE' };
  }
  if (detecterMac) {
    const baux = (await conn.write('/ip/dhcp-server/lease/print')) || [];
    const neuves = baux.filter((b) => (b.status === 'bound') && detecterMac(b['mac-address']) && !ipsConnues.includes(b.address));
    if (neuves.length > 1) {
      throw erreur(
        `Plusieurs antennes ${marque} neuves sont branchées (${neuves.map((b) => b.address).join(', ')}). Laissez-en une seule pendant la configuration.`,
        'PLUSIEURS_ANTENNES',
      );
    }
    if (neuves.length === 1) return { ip: neuves[0].address, mac: neuves[0]['mac-address'], source: 'DHCP' };
  }
  if (!IP_OK.test(ipUsine || '')) {
    throw erreur('Adresse d\'usine de cette antenne inconnue : indiquez son adresse IP actuelle (étiquette ou notice) dans « Antenne déjà configurée ? ».', 'IP_REQUISE', 400);
  }
  return { ip: ipUsine, source: 'USINE' };
}

/**
 * Ouvre le passage.
 * @param {object} conn connexion API RouterOS ouverte
 * @param {{port?, ipActuelle?, ipsConnues?, viaTunnel: boolean, adresseRouteur: string}} options
 * @returns {Promise<{ip, mac?, source, portEcoute}>}
 */
async function ouvrir(conn, { port, ipActuelle, ipsConnues = [], viaTunnel = true, adresseRouteur, ipUsine, detecterMac, marque }) {
  await fermer(conn); // restes d'une tentative precedente

  const cible = await trouverCible(conn, { ipActuelle, ipsConnues, ipUsine, detecterMac, marque });

  if (cible.source === 'USINE') {
    const iface = await interfacePour(conn, port);
    if (!iface) {
      throw erreur('Antenne non détectée par DHCP : indiquez le port du routeur où elle est branchée (ex : ether3).', 'PORT_REQUIS', 400);
    }
    const adresses = ((await conn.write('/ip/address/print')) || []).map((a) => String(a.address || '').split('/')[0]);
    const routes = ((await conn.write('/ip/route/print')) || []).map((r) => r.gateway);
    if (adresses.includes(cible.ip) || routes.includes(cible.ip)) {
      throw erreur(`L'adresse ${cible.ip} est déjà utilisée sur ce routeur (box Internet ?) : configuration automatique impossible ici.`, 'CONFLIT_IP');
    }
    const locale = ipsLocales(cible.ip).find((ip) => !adresses.includes(ip) && !routes.includes(ip));
    if (!locale) throw erreur('Aucune adresse temporaire libre sur le routeur.', 'CONFLIT_IP');
    // Adresse point-a-point : seule la route vers l'antenne est creee, sans toucher au reste
    // du /24 (souvent le reseau de la box Internet sur ether1)
    await conn.write('/ip/address/add', [`=address=${locale}/32`, `=network=${cible.ip}`, `=interface=${iface}`, `=comment=${MARQUE}`]);
  }

  // Sans exemption, le portail captif intercepterait les reponses de l'antenne
  try {
    await conn.write('/ip/hotspot/ip-binding/add', [`=address=${cible.ip}`, '=type=bypassed', `=comment=${MARQUE}`]);
    if (cible.mac) await conn.write('/ip/hotspot/ip-binding/add', [`=mac-address=${cible.mac}`, '=type=bypassed', `=comment=${MARQUE}`]);
  } catch (_) {
    // Pas de hotspot sur ce routeur
  }

  const nat = (await conn.write('/ip/firewall/nat/print')) || [];
  const avant = nat[0] ? [`=place-before=${nat[0]['.id']}`] : [];
  await conn.write('/ip/firewall/nat/add', [
    '=chain=dstnat',
    viaTunnel ? '=in-interface=wg-nafa' : `=dst-address=${adresseRouteur}`,
    '=protocol=tcp',
    `=dst-port=${PORT_ECOUTE}`,
    '=action=dst-nat',
    `=to-addresses=${cible.ip}`,
    '=to-ports=22',
    `=comment=${MARQUE}`,
    ...avant,
  ]);
  await conn.write('/ip/firewall/nat/add', [
    '=chain=srcnat',
    `=dst-address=${cible.ip}`,
    '=protocol=tcp',
    '=dst-port=22',
    '=action=masquerade',
    `=comment=${MARQUE}`,
    ...avant,
  ]);

  return { ...cible, portEcoute: PORT_ECOUTE };
}

/** Ping depuis le routeur (verification apres redemarrage de l'antenne). */
async function pingDepuisRouteur(conn, ip, count = 3) {
  if (!IP_OK.test(ip || '')) return { joignable: false };
  const reponses = (await conn.write('/ping', [`=address=${ip}`, `=count=${count}`])) || [];
  const recus = reponses.reduce((m, r) => Math.max(m, parseInt(r.received, 10) || 0), 0);
  return { joignable: recus > 0, recus, envoyes: count };
}

module.exports = {
  MARQUE,
  PORT_ECOUTE,
  IP_USINE_UBIQUITI,
  estUbiquiti,
  ouvrir,
  fermer,
  pingDepuisRouteur,
};
