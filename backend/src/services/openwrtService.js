const { connecter, executer, genererMotDePasse } = require('./ubiquitiService');

/**
 * Configuration automatique des antennes dont le firmware est base sur OpenWrt
 * (Wavlink, NC-link, Comfast et la plupart des CPE exterieurs chinois).
 *
 * OpenWrt range ses reglages dans UCI : la plateforme se connecte en SSH (compte root),
 * lit "uci show wireless", envoie un lot de commandes a "uci batch" sur l'entree standard
 * (aucune valeur ne passe par le shell), enregistre, change le mot de passe root et redemarre.
 *
 * Le firmware est verifie a la connexion : si la commande uci n'existe pas, rien n'est
 * modifie et l'utilisateur est renvoye vers la fiche manuelle. Les firmwares constructeur
 * varient (SSH parfois desactive, mot de passe root different de celui de l'interface web) :
 * voir A_VERIFIER.
 */

const LOGIN_NAFA = 'root';
const PAYS = 'BF';

const A_VERIFIER = [
  'Firmware OpenWrt constructeur : vérifiez dans l\'interface web de l\'antenne que le SSID et l\'adresse IP affichés sont bien ceux de la fiche.',
];

const MESSAGE_AUTH = 'Accès SSH refusé par l\'antenne. Essayez le mot de passe de son interface web dans « Antenne déjà configurée ? » (identifiant root). '
  + 'Si son firmware n\'ouvre pas le SSH, suivez la fiche manuelle.';

const ssidValide = (v) => typeof v === 'string' && v.length > 0 && !/[\x00-\x1f\x7f]/.test(v) && Buffer.byteLength(v) <= 32;
const CLE_OK = /^[A-Za-z0-9]{8,63}$/;
const IP_OK = /^(25[0-5]|2[0-4]\d|1?\d?\d)(\.(25[0-5]|2[0-4]\d|1?\d?\d)){3}$/;
const SECTION_OK = /^[A-Za-z0-9_]+$/;

function erreur(message, code, status = 422) {
  return Object.assign(new Error(message), { code, status });
}

/** Valeur entre apostrophes pour uci batch ('L'\''Escale'). */
function q(v) {
  return `'${String(v).replace(/'/g, '\'\\\'\'')}'`;
}

// ------------------------------------------------------------------
// Lecture de "uci show wireless"
// ------------------------------------------------------------------

function parseUci(texte) {
  const sections = new Map(); // nom -> { type, options: Map }
  String(texte || '').split(/\r?\n/).forEach((ligne) => {
    const m = ligne.match(/^[a-z_]+\.([A-Za-z0-9_]+)(?:\.([A-Za-z0-9_]+))?=(.*)$/);
    if (!m) return;
    const [, nom, option, brut] = m;
    const valeur = brut.replace(/^'(.*)'$/, '$1');
    if (!sections.has(nom)) sections.set(nom, { type: null, options: new Map() });
    if (option) sections.get(nom).options.set(option, valeur);
    else sections.get(nom).type = valeur;
  });
  return sections;
}

function bandeRadio(options) {
  const band = options.get('band');
  if (band) return band.startsWith('5') ? '5g' : band.startsWith('6') ? '6g' : '2g';
  if (options.get('hwmode') === '11a') return '5g';
  const canal = parseInt(options.get('channel'), 10);
  if (canal > 14) return '5g';
  return '2g';
}

/** Radios et premiere interface WiFi de chacune. */
function lireRadios(texte) {
  const sections = parseUci(texte);
  const radios = [];
  for (const [nom, s] of sections) {
    if (s.type === 'wifi-device' && SECTION_OK.test(nom)) radios.push({ nom, bande: bandeRadio(s.options), ifaces: [] });
  }
  for (const [nom, s] of sections) {
    if (s.type !== 'wifi-iface' || !SECTION_OK.test(nom)) continue;
    const radio = radios.find((r) => r.nom === s.options.get('device'));
    if (radio) radio.ifaces.push(nom);
  }
  return radios;
}

// ------------------------------------------------------------------
// Reglages a appliquer
// ------------------------------------------------------------------

/**
 * @param {Array<{nom, bande, ifaces}>} radios
 * @param {'AP_OUVERT'|'AP_LIEN'|'STATION_LIEN'} mode
 * @returns {{commandes: string[], radiosUtilisees: string[]}}
 */
function commandesUci(radios, { mode, valeurs }) {
  if (!ssidValide(valeurs.ssid)) throw erreur('SSID invalide.', 'SSID_INVALIDE');
  if (mode !== 'AP_OUVERT' && !CLE_OK.test(valeurs.cle || '')) throw erreur('Clé du lien invalide.', 'CLE_INVALIDE');
  for (const champ of ['ip', 'masque', 'passerelle']) {
    if (!IP_OK.test(valeurs[champ] || '')) throw erreur(`Adresse ${champ} invalide.`, 'IP_INVALIDE');
  }
  if (!radios.length) throw erreur('Aucune radio WiFi trouvée dans la configuration de l\'antenne.', 'CFG_INCONNU');

  const c = [];
  // ----- Reseau : pont LAN en IP fixe, jamais de serveur DHCP (c'est le routeur qui distribue) -----
  c.push(
    'set network.lan.proto=\'static\'',
    `set network.lan.ipaddr=${q(valeurs.ip)}`,
    `set network.lan.netmask=${q(valeurs.masque)}`,
    `set network.lan.gateway=${q(valeurs.passerelle)}`,
    'delete network.lan.dns',
    `add_list network.lan.dns=${q(valeurs.dns || valeurs.passerelle)}`,
    'set dhcp.lan.ignore=\'1\'',
  );
  if (valeurs.nom) c.push(`set system.@system[0].hostname=${q(String(valeurs.nom).replace(/[^A-Za-z0-9-]/g, '-').slice(0, 30))}`);

  // ----- Radios -----
  // Point d'acces hotspot : toutes les radios diffusent le SSID ouvert.
  // Lien : une seule radio (5 GHz de preference), les autres sont coupees pour ne pas
  // laisser un WiFi d'usine ouvert sur le lien.
  const lien = mode !== 'AP_OUVERT';
  const choisie = lien ? (radios.find((r) => r.bande === '5g') || radios[0]) : null;
  const utilisees = lien ? [choisie] : radios;

  radios.forEach((radio) => {
    const active = utilisees.includes(radio);
    if (!active) {
      radio.ifaces.forEach((i) => c.push(`set wireless.${i}.disabled='1'`));
      return;
    }
    c.push(`set wireless.${radio.nom}.disabled='0'`, `set wireless.${radio.nom}.country='${PAYS}'`);
    let iface = radio.ifaces[0];
    if (!iface) {
      iface = `nafa_${radio.nom}`;
      c.push(`set wireless.${iface}=wifi-iface`, `set wireless.${iface}.device='${radio.nom}'`);
    }
    // Interfaces supplementaires (WiFi invite d'usine...) : coupees
    radio.ifaces.slice(1).forEach((i) => c.push(`set wireless.${i}.disabled='1'`));
    c.push(
      `set wireless.${iface}.disabled='0'`,
      `set wireless.${iface}.network='lan'`,
      `set wireless.${iface}.mode='${mode === 'STATION_LIEN' ? 'sta' : 'ap'}'`,
      `set wireless.${iface}.ssid=${q(valeurs.ssid)}`,
      `set wireless.${iface}.hidden='0'`,
    );
    if (lien) {
      // Pont transparent (WDS / 4 adresses) entre les deux antennes, WPA2-AES
      c.push(
        `set wireless.${iface}.encryption='psk2+ccmp'`,
        `set wireless.${iface}.key=${q(valeurs.cle)}`,
        `set wireless.${iface}.wds='1'`,
        `delete wireless.${iface}.isolate`,
      );
    } else {
      // Reseau ouvert : c'est le portail captif Nafa qui controle l'acces
      c.push(
        `set wireless.${iface}.encryption='none'`,
        `delete wireless.${iface}.key`,
        `delete wireless.${iface}.wds`,
        `set wireless.${iface}.isolate='1'`,
      );
    }
  });

  // L'acces SSH doit rester ouvert pour les prochaines mises a jour par la plateforme
  c.push('set dropbear.@dropbear[0].PasswordAuth=\'on\'');
  return { commandes: c, radiosUtilisees: utilisees.map((r) => r.nom) };
}

// ------------------------------------------------------------------
// SSH
// ------------------------------------------------------------------

function lireVersion(texte) {
  const t = String(texte || '');
  const desc = t.match(/DISTRIB_DESCRIPTION='?([^'\n]*)/);
  const id = t.match(/DISTRIB_ID='?([^'\n]*)/);
  return ((desc && desc[1]) || (id && id[1]) || 'OpenWrt').trim().slice(0, 80);
}

/**
 * Configure une antenne OpenWrt joignable en SSH.
 * @returns {Promise<{firmware, changements: string[], radios: string[], login, motDePasse}>}
 */
async function configurer({ host, port = 22, login = 'root', motDePasse = '', mode, valeurs, nouveauMotDePasse = genererMotDePasse(), redemarrer = true }) {
  const conn = await connecter({ host, port, login, motDePasse, messageAuth: MESSAGE_AUTH });
  try {
    const detect = await executer(conn, 'cat /etc/openwrt_release 2>/dev/null; command -v uci');
    if (!/\/uci\s*$/m.test(detect.out)) {
      throw erreur('Cette antenne n\'utilise pas un firmware OpenWrt (commande uci absente) : suivez la fiche manuelle.', 'FIRMWARE');
    }
    const firmware = lireVersion(detect.out);

    const lu = await executer(conn, 'uci show wireless');
    if (lu.code !== 0) throw erreur('Impossible de lire la configuration WiFi (uci show wireless).', 'CFG_INCONNU');
    const { commandes, radiosUtilisees } = commandesUci(lireRadios(lu.out), { mode, valeurs });

    // Sauvegarde, puis lot de commandes sur stdin : aucune valeur n'est interpretee par le shell
    const ecrit = await executer(
      conn,
      'mkdir -p /tmp/avant-nafa && cp /etc/config/network /etc/config/wireless /etc/config/dhcp /tmp/avant-nafa/ 2>/dev/null; uci batch && uci commit && echo NAFA_OK',
      `${commandes.join('\n')}\n`,
    );
    if (!ecrit.out.includes('NAFA_OK')) {
      throw erreur(`Échec de l'enregistrement sur l'antenne : ${(ecrit.err || ecrit.out).trim().slice(0, 200)}`, 'ECRITURE');
    }

    // Nouveau mot de passe root (passwd de busybox lit les deux saisies sur stdin)
    const mdp = await executer(conn, 'passwd root >/dev/null 2>&1 && echo NAFA_PW', `${nouveauMotDePasse}\n${nouveauMotDePasse}\n`);
    const change = mdp.out.includes('NAFA_PW');

    if (redemarrer) {
      await executer(conn, '(sleep 1; reboot) >/dev/null 2>&1 &', null, 5000).catch(() => {});
    }
    return { firmware, changements: commandes, radios: radiosUtilisees, login: change ? LOGIN_NAFA : login, motDePasse: change ? nouveauMotDePasse : motDePasse };
  } finally {
    conn.end();
  }
}

/** Identifiants a essayer sur une antenne neuve : root avec le mot de passe web d'usine, puis vide. */
function identifiantsUsine(modele) {
  const web = modele && modele.acces && modele.acces.motDePasse;
  const essais = [];
  if (web && /^[\x21-\x7e]+$/.test(web)) essais.push({ login: 'root', motDePasse: web });
  essais.push({ login: 'root', motDePasse: 'admin' }, { login: 'root', motDePasse: '' });
  if (web && /^[\x21-\x7e]+$/.test(web)) essais.push({ login: 'admin', motDePasse: web });
  const vus = new Set();
  return essais.filter((e) => { const k = `${e.login}:${e.motDePasse}`; if (vus.has(k)) return false; vus.add(k); return true; });
}

function aVerifier() {
  return A_VERIFIER;
}

module.exports = {
  NOM: 'OpenWrt',
  LOGIN_NAFA,
  A_VERIFIER,
  q,
  parseUci,
  lireRadios,
  commandesUci,
  identifiantsUsine,
  aVerifier,
  configurer,
};
