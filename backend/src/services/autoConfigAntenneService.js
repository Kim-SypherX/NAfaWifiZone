const { findModele } = require('../config/equipementsCatalog');
const equipementService = require('./equipementService');
const passageDefaut = require('./passageAntenneService');
const ubiquitiDefaut = require('./ubiquitiService');
const openwrtDefaut = require('./openwrtService');
const { RouterOSAPI } = require('node-routeros');

/**
 * Configuration automatique d'une antenne depuis la plateforme :
 *   1. ouvre un passage temporaire sur le routeur du site (API RouterOS, via le tunnel) ;
 *   2. se connecte a l'antenne en SSH et ecrit sa configuration avec le pilote du modele :
 *      SSH_AIROS (Ubiquiti, ubiquitiService) ou SSH_OPENWRT (Wavlink, NC-link..., openwrtService) ;
 *   3. referme le passage, quoi qu'il arrive.
 *
 * Pour un lien radio, les deux antennes se configurent l'une apres l'autre sur le routeur
 * du site principal, AVANT la pose : cote = EMETTEUR puis RECEPTEUR.
 */

const enCours = new Set(); // un seul passage ouvert a la fois par routeur

function erreur(message, code, status = 409) {
  return Object.assign(new Error(message), { code, status });
}

function routerHost(site) {
  return site.mikrotikHost || (site.tunnelIp ? site.tunnelIp.split('/')[0] : null);
}

async function connexionRouteurDefaut(site) {
  const host = routerHost(site);
  if (!host) throw erreur('Le routeur de ce site n\'est pas encore relié à la plateforme.', 'ROUTEUR_ABSENT');
  const conn = new RouterOSAPI({
    host,
    port: parseInt(site.mikrotikPort || 8728, 10),
    user: site.mikrotikUser || 'nafa_api',
    password: site.mikrotikPassword || '',
    timeout: 8,
  });
  try {
    await conn.connect();
  } catch (e) {
    throw erreur(`Routeur du site injoignable (${e.message}).`, 'ROUTEUR_INJOIGNABLE', 504);
  }
  return conn;
}

const PILOTES = { SSH_AIROS: ubiquitiDefaut, SSH_OPENWRT: openwrtDefaut };

function estAutoConfigurable(modele) {
  return Boolean(modele && PILOTES[modele.autoConfig]);
}

/** Mode (point d'acces ouvert, emetteur ou recepteur du lien) et valeurs a ecrire. */
function reglagesPour({ equipement, site, lienSite, cote }) {
  const { valeurs } = equipementService.buildConfiguration({ equipement, site, lienSite });
  if (equipement.role === 'AP_HOTSPOT') {
    return { mode: 'AP_OUVERT', ipFinale: valeurs.ip, valeurs: { ssid: valeurs.ssid, ip: valeurs.ip, masque: valeurs.masque, passerelle: valeurs.passerelle, nom: equipement.nom } };
  }
  if (!['EMETTEUR', 'RECEPTEUR'].includes(cote)) {
    throw erreur('Précisez quelle antenne du lien est branchée : EMETTEUR ou RECEPTEUR.', 'COTE_REQUIS', 400);
  }
  const emetteur = cote === 'EMETTEUR';
  const ip = emetteur ? valeurs.ip : valeurs.ipAutreExtremite;
  return {
    mode: emetteur ? 'AP_LIEN' : 'STATION_LIEN',
    ipFinale: ip,
    valeurs: {
      ssid: valeurs.ssid,
      cle: valeurs.cle,
      ip,
      masque: valeurs.masque,
      passerelle: valeurs.passerelle,
      nom: `${equipement.nom}-${emetteur ? 'E' : 'R'}`,
    },
  };
}

/**
 * @returns {Promise<{cote, mode, ipFinale, firmware, airos, login, motDePasse, source, changements, aVerifier}>}
 */
async function autoConfigurer(
  { equipement, site, lienSite = null, cote = null, port = null, login = null, motDePasse = null, ipActuelle = null, ipsConnues = [] },
  { connexionRouteur = connexionRouteurDefaut, passage = passageDefaut, ubiquiti = ubiquitiDefaut, openwrt = openwrtDefaut } = {},
) {
  const modele = findModele(equipement.modele);
  if (!estAutoConfigurable(modele)) {
    throw erreur(`${modele ? modele.modele : equipement.modele} ne se configure pas automatiquement : suivez la fiche.`, 'NON_AUTOMATIQUE', 400);
  }
  const pilote = modele.autoConfig === 'SSH_OPENWRT' ? openwrt : ubiquiti;
  const reglages = reglagesPour({ equipement, site, lienSite, cote });
  const coteFinal = equipement.role === 'AP_HOTSPOT' ? 'AP' : cote;

  if (enCours.has(site.id)) throw erreur('Une antenne est déjà en cours de configuration sur ce routeur. Patientez.', 'OCCUPE');
  enCours.add(site.id);
  const conn = await connexionRouteur(site).catch((e) => { enCours.delete(site.id); throw e; });
  try {
    const host = routerHost(site);
    const cible = await passage.ouvrir(conn, {
      port,
      ipActuelle,
      ipsConnues,
      viaTunnel: !site.mikrotikHost && Boolean(site.tunnelIp),
      adresseRouteur: host,
      ipUsine: modele.acces && modele.acces.ip,
      detecterMac: modele.autoConfig === 'SSH_AIROS' ? passage.estUbiquiti : null,
      marque: modele.marque,
    });

    // Antenne neuve : identifiants d'usine du pilote. Deja passee par Nafa : compte et mot de
    // passe enregistres, essayes ensuite.
    const dejaConnu = equipement.adminMotDePasse
      ? [{ login: equipement.adminLogin || pilote.LOGIN_NAFA, motDePasse: equipement.adminMotDePasse }]
      : [];
    const essais = login
      ? [{ login, motDePasse: motDePasse || '' }]
      : [...pilote.identifiantsUsine(modele), ...dejaConnu];

    let resultat = null;
    let derniere = null;
    for (const essai of essais) {
      try {
        resultat = await pilote.configurer({
          host,
          port: cible.portEcoute,
          login: essai.login,
          motDePasse: essai.motDePasse,
          mode: reglages.mode,
          valeurs: reglages.valeurs,
          // Les deux antennes d'un lien partagent le meme mot de passe d'administration
          nouveauMotDePasse: equipement.adminMotDePasse || undefined,
        });
        break;
      } catch (e) {
        derniere = e;
        if (e.code !== 'AUTH_ANTENNE') throw e;
      }
    }
    if (!resultat) throw derniere;

    return {
      cote: coteFinal,
      mode: reglages.mode,
      ipFinale: reglages.ipFinale,
      pilote: pilote.NOM,
      firmware: resultat.firmware,
      airos: resultat.airos,
      login: resultat.login,
      motDePasse: resultat.motDePasse,
      source: cible.source,
      ipTrouvee: cible.ip,
      changements: resultat.changements.length,
      aVerifier: pilote.aVerifier(resultat),
    };
  } finally {
    await passage.fermer(conn).catch((e) => console.warn('[AutoConfig] Nettoyage du routeur incomplet :', e.message));
    try { await conn.close(); } catch (_) {}
    enCours.delete(site.id);
  }
}

/** Verifie depuis le routeur que l'antenne repond a sa nouvelle adresse. */
async function verifier({ site, ip }, { connexionRouteur = connexionRouteurDefaut, passage = passageDefaut } = {}) {
  const conn = await connexionRouteur(site);
  try {
    return await passage.pingDepuisRouteur(conn, ip);
  } finally {
    try { await conn.close(); } catch (_) {}
  }
}

module.exports = { estAutoConfigurable, reglagesPour, autoConfigurer, verifier };
