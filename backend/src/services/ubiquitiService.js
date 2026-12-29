const crypto = require('crypto');
const { Client } = require('ssh2');
const { md5crypt } = require('./md5crypt');

/**
 * Configuration automatique des antennes Ubiquiti airOS (generation M = airOS 6, AC = airOS 8).
 *
 * airOS garde tous ses reglages dans un seul fichier texte, /tmp/system.cfg (cle=valeur),
 * recopie en flash par "cfgmtd -w -p /etc/". Le serveur s'y connecte en SSH (identifiants
 * d'usine ubnt/ubnt), modifie les cles utiles, enregistre puis redemarre l'antenne.
 *
 * Seules les cles necessaires sont touchees : le reste du fichier (pilote, calibrage radio,
 * reglages propres au modele) est conserve tel quel. Les noms de cles viennent de fichiers
 * system.cfg airOS 6 et 8 publics ; a confirmer sur un premier appareil reel (voir A_VERIFIER).
 */

const PAYS_BURKINA = '854'; // code pays ISO 3166 numerique utilise par airOS
const LOGIN_NAFA = 'nafa';

// Points non encore confirmes sur un appareil reel : affiches a l'utilisateur et dans les logs
const A_VERIFIER = [
  'airOS 8 : l\'option "PtP Mode" n\'est pas reglee automatiquement (le lien fonctionne en point-multipoint, a peine moins rapide).',
];

// SSID : tout caractere imprimable (accents compris), 32 octets max, jamais de retour a la ligne
const ssidValide = (v) => typeof v === 'string' && v.length > 0 && !/[\x00-\x1f\x7f]/.test(v) && Buffer.byteLength(v) <= 32;
const CLE_OK = /^[A-Za-z0-9]{8,63}$/;
const IP_OK = /^(25[0-5]|2[0-4]\d|1?\d?\d)(\.(25[0-5]|2[0-4]\d|1?\d?\d)){3}$/;

function erreur(message, code, status = 422) {
  return Object.assign(new Error(message), { code, status });
}

// ------------------------------------------------------------------
// Lecture / ecriture du system.cfg
// ------------------------------------------------------------------

function parseCfg(texte) {
  const cfg = new Map();
  String(texte || '').split(/\r?\n/).forEach((ligne) => {
    const i = ligne.indexOf('=');
    if (i > 0) cfg.set(ligne.slice(0, i).trim(), ligne.slice(i + 1));
  });
  return cfg;
}

function serialiserCfg(cfg) {
  return `${[...cfg.entries()].sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0)).map(([k, v]) => `${k}=${v}`).join('\n')}\n`;
}

/** Index N de la premiere entree "<prefixe>.N.devname=<devname>" */
function indexPour(cfg, prefixe, devname) {
  for (const [k, v] of cfg) {
    const m = k.match(new RegExp(`^${prefixe.replace('.', '\\.')}\\.(\\d+)\\.devname$`));
    if (m && v === devname) return m[1];
  }
  return null;
}

/** Version du firmware ("XW.v6.3.6.33330..." -> {majeure: 6, texte}) */
function lireVersion(texte) {
  const t = String(texte || '').trim();
  const m = t.match(/v(\d+)\.(\d+)/);
  return { texte: t.slice(0, 80), majeure: m ? parseInt(m[1], 10) : null };
}

// ------------------------------------------------------------------
// Reglages a appliquer
// ------------------------------------------------------------------

/**
 * @param {'AP_OUVERT'|'AP_LIEN'|'STATION_LIEN'} mode
 * @param {{ssid, cle?, ip, masque, passerelle, dns?, nom?}} valeurs
 * @param {Map} existant system.cfg actuel de l'antenne
 * @returns {{cfg: Map, changements: string[]}}
 */
function appliquerReglages(existant, { mode, valeurs, motDePasseHash }) {
  if (!ssidValide(valeurs.ssid)) throw erreur('SSID invalide pour airOS.', 'SSID_INVALIDE');
  if (mode !== 'AP_OUVERT' && !CLE_OK.test(valeurs.cle || '')) throw erreur('Clé du lien invalide.', 'CLE_INVALIDE');
  for (const champ of ['ip', 'masque', 'passerelle']) {
    if (!IP_OK.test(valeurs[champ] || '')) throw erreur(`Adresse ${champ} invalide.`, 'IP_INVALIDE');
  }

  const cfg = new Map(existant);
  const changements = [];
  const set = (k, v) => {
    const val = String(v);
    if (cfg.get(k) !== val) changements.push(k);
    cfg.set(k, val);
  };

  // Le fichier doit etre reconnu : sans pont br0 ni interface radio, on ne touche a rien
  const wifi = cfg.get('wireless.1.devname');
  if (!wifi) throw erreur('Fichier de configuration airOS non reconnu (wireless.1.devname absent).', 'CFG_INCONNU');
  const driver = cfg.get('wpasupplicant.device.1.driver') || cfg.get('aaa.1.driver') || 'madwifi';

  // ----- Reseau : pont transparent, IP de gestion fixe -----
  set('netmode', 'bridge');
  set('bridge.status', 'enabled');
  const ni = indexPour(cfg, 'netconf', 'br0');
  if (!ni) throw erreur('Pont br0 introuvable dans la configuration : passez l\'antenne en mode Bridge ou faites un reset.', 'CFG_INCONNU');
  set(`netconf.${ni}.ip`, valeurs.ip);
  set(`netconf.${ni}.netmask`, valeurs.masque);
  set(`netconf.${ni}.status`, 'enabled');
  const di = indexPour(cfg, 'dhcpc', 'br0');
  if (di) set(`dhcpc.${di}.status`, 'disabled');
  const ri = indexPour(cfg, 'route', 'br0') || '1';
  set(`route.${ri}.devname`, 'br0');
  set(`route.${ri}.gateway`, valeurs.passerelle);
  set(`route.${ri}.ip`, '0.0.0.0');
  set(`route.${ri}.netmask`, '0');
  set(`route.${ri}.status`, 'enabled');
  set('route.status', 'enabled');
  set('resolv.status', 'enabled');
  set('resolv.nameserver.status', 'enabled');
  set('resolv.nameserver.1.ip', valeurs.dns || valeurs.passerelle);
  set('resolv.nameserver.1.status', 'enabled');
  if (valeurs.nom) set('resolv.host.1.name', String(valeurs.nom).replace(/[^A-Za-z0-9-]/g, '-').slice(0, 30));

  // ----- Radio -----
  set('radio.countrycode', PAYS_BURKINA);
  set('radio.1.countrycode', PAYS_BURKINA);
  set('radio.1.mode', mode === 'STATION_LIEN' ? 'managed' : 'master');
  set('wireless.1.ssid', valeurs.ssid);
  set('wireless.1.hide_ssid', 'disabled');
  // Lien : pont transparent (WDS) + airMAX. Point d'acces hotspot : airMAX coupe, sinon les
  // telephones ne voient pas le reseau.
  set('wireless.1.wds.status', mode === 'AP_OUVERT' ? 'disabled' : 'enabled');
  set('radio.1.polling', mode === 'AP_OUVERT' ? 'disabled' : 'enabled');

  // ----- Securite -----
  if (mode === 'AP_OUVERT') {
    // Reseau ouvert : c'est le portail captif Nafa qui controle l'acces
    set('aaa.status', 'disabled');
    set('aaa.1.status', 'disabled');
    set('wpasupplicant.status', 'disabled');
    set('wireless.1.security.type', 'none');
  } else if (mode === 'AP_LIEN') {
    set('aaa.status', 'enabled');
    set('aaa.1.status', 'enabled');
    set('aaa.1.devname', wifi);
    set('aaa.1.br.devname', 'br0');
    set('aaa.1.driver', driver);
    set('aaa.1.ssid', valeurs.ssid);
    set('aaa.1.wpa.mode', '2');
    set('aaa.1.wpa.psk', valeurs.cle);
    set('aaa.1.wpa.1.pairwise', 'CCMP');
    set('aaa.1.wpa.key.1.mgmt', 'WPA-PSK');
    set('wpasupplicant.status', 'disabled');
    set('wireless.1.security.type', 'wpa2');
  } else {
    set('aaa.status', 'disabled');
    set('aaa.1.status', 'disabled');
    set('wpasupplicant.status', 'enabled');
    set('wpasupplicant.device.1.status', 'enabled');
    set('wpasupplicant.device.1.devname', wifi);
    set('wpasupplicant.device.1.driver', driver);
    set('wpasupplicant.device.1.profile', 'AUTO');
    set('wpasupplicant.profile.1.name', 'AUTO');
    set('wpasupplicant.profile.1.network.1.ssid', valeurs.ssid);
    set('wpasupplicant.profile.1.network.1.psk', valeurs.cle);
    set('wpasupplicant.profile.1.network.1.key_mgmt.1.name', 'WPA-PSK');
    set('wpasupplicant.profile.1.network.1.pairwise.1.name', 'CCMP');
    set('wpasupplicant.profile.1.network.1.proto.1.name', 'RSN');
    set('wireless.1.security.type', 'wpa2');
  }

  // ----- Compte d'administration : on remplace ubnt/ubnt -----
  if (motDePasseHash) {
    set('users.status', 'enabled');
    set('users.1.status', 'enabled');
    set('users.1.name', LOGIN_NAFA);
    set('users.1.password', motDePasseHash);
  }
  // L'acces SSH doit rester ouvert pour les prochaines mises a jour par la plateforme
  set('sshd.status', 'enabled');

  return { cfg, changements };
}

function genererMotDePasse() {
  const chars = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  return [...crypto.randomBytes(14)].map((b) => chars[b % chars.length]).join('');
}

// ------------------------------------------------------------------
// SSH
// ------------------------------------------------------------------

// Le serveur SSH (dropbear) des firmwares airOS 6 ne connait que des algorithmes anciens
const ALGOS_ANCIENS = {
  kex: { append: ['diffie-hellman-group14-sha1', 'diffie-hellman-group1-sha1'] },
  serverHostKey: { append: ['ssh-rsa', 'ssh-dss'] },
  cipher: { append: ['aes128-cbc', 'aes256-cbc', '3des-cbc'] },
  hmac: { append: ['hmac-sha1', 'hmac-md5'] },
};

const MESSAGE_AUTH = 'Identifiant ou mot de passe de l\'antenne refusé. Antenne neuve : ubnt / ubnt (sinon faites un reset de 10 s).';

function connecter({ host, port, login, motDePasse, timeoutMs = 15000, messageAuth = MESSAGE_AUTH }) {
  return new Promise((resolve, reject) => {
    const conn = new Client();
    conn.on('ready', () => resolve(conn));
    conn.on('error', (err) => {
      if (err.level === 'client-authentication') {
        reject(erreur(messageAuth, 'AUTH_ANTENNE', 401));
      } else {
        reject(erreur(`Antenne injoignable en SSH (${err.message}). Vérifiez le branchement et le port choisi.`, 'SSH_INJOIGNABLE', 504));
      }
    });
    conn.connect({
      host,
      port,
      username: login,
      password: motDePasse,
      readyTimeout: timeoutMs,
      algorithms: ALGOS_ANCIENS,
    });
  });
}

/** Execute une commande ; `entree` est envoyee sur stdin (evite tout echappement shell). */
function executer(conn, commande, entree = null, timeoutMs = 20000) {
  return new Promise((resolve, reject) => {
    conn.exec(commande, (err, stream) => {
      if (err) return reject(err);
      let out = '';
      let errOut = '';
      const timer = setTimeout(() => reject(erreur(`Délai dépassé : ${commande}`, 'SSH_DELAI', 504)), timeoutMs);
      stream.on('data', (d) => { out += d; });
      stream.stderr.on('data', (d) => { errOut += d; });
      stream.on('close', (code) => {
        clearTimeout(timer);
        resolve({ code, out, err: errOut });
      });
      if (entree !== null) stream.end(entree);
      else stream.end();
    });
  });
}

/**
 * Configure une antenne airOS joignable en SSH.
 * @returns {Promise<{firmware, changements: string[], login, motDePasse}>}
 */
async function configurer({ host, port = 22, login = 'ubnt', motDePasse = 'ubnt', mode, valeurs, nouveauMotDePasse = genererMotDePasse(), redemarrer = true }) {
  const conn = await connecter({ host, port, login, motDePasse });
  try {
    const version = lireVersion((await executer(conn, 'cat /etc/version')).out);
    if (version.majeure !== null && (version.majeure < 5 || version.majeure > 8)) {
      throw erreur(`Firmware ${version.texte} non pris en charge (airOS 5 à 8).`, 'FIRMWARE');
    }
    const lu = await executer(conn, 'cat /tmp/system.cfg');
    if (lu.code !== 0 || !lu.out.includes('=')) {
      throw erreur('Impossible de lire /tmp/system.cfg : est-ce bien une antenne airOS ?', 'CFG_INCONNU');
    }

    const { cfg, changements } = appliquerReglages(parseCfg(lu.out), {
      mode,
      valeurs,
      motDePasseHash: md5crypt(nouveauMotDePasse),
    });

    // Ecrit a cote, garde une copie de l'ancien fichier, remplace puis enregistre en flash
    const ecrit = await executer(
      conn,
      'cat > /tmp/system.cfg.nafa && cp /tmp/system.cfg /tmp/system.cfg.avant-nafa && mv /tmp/system.cfg.nafa /tmp/system.cfg && cfgmtd -w -p /etc/ && echo NAFA_OK',
      serialiserCfg(cfg),
    );
    if (!ecrit.out.includes('NAFA_OK')) {
      throw erreur(`Échec de l'enregistrement sur l'antenne : ${(ecrit.err || ecrit.out).trim().slice(0, 200)}`, 'ECRITURE');
    }
    if (redemarrer) {
      // La connexion tombe pendant le redemarrage : ce n'est pas une erreur
      await executer(conn, '(sleep 1; reboot) >/dev/null 2>&1 &', null, 5000).catch(() => {});
    }
    return { firmware: version.texte || null, airos: version.majeure, changements, login: LOGIN_NAFA, motDePasse: nouveauMotDePasse };
  } finally {
    conn.end();
  }
}

/** Identifiants a essayer sur une antenne neuve. */
function identifiantsUsine() {
  return [{ login: 'ubnt', motDePasse: 'ubnt' }];
}

/** Points a verifier a la main apres la configuration. */
function aVerifier(resultat) {
  return resultat.airos === 8 ? A_VERIFIER : [];
}

module.exports = {
  NOM: 'airOS',
  A_VERIFIER,
  identifiantsUsine,
  aVerifier,
  connecter,
  executer,
  LOGIN_NAFA,
  PAYS_BURKINA,
  parseCfg,
  serialiserCfg,
  appliquerReglages,
  lireVersion,
  genererMotDePasse,
  configurer,
};
