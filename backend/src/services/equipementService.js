const crypto = require('crypto');
const { findModele, ROLES } = require('../config/equipementsCatalog');
const { computeLanPlan, slugify } = require('./onboardingService');

/**
 * Configuration automatique des antennes / points d'acces / liens radio.
 *
 * Adressage :
 *  - AP_HOTSPOT : IP de gestion prise dans la plage reservee du LAN (ex: 10.X.1.2 a .9),
 *    hors pool DHCP et exemptee du portail captif par le script d'onboarding.
 *  - Lien point-a-point n (0..31) depuis un site principal : sous-reseau dedie
 *    172.16.<octet>.(8n)/29 sur un port du routeur sorti du bridge hotspot.
 *      .1 routeur principal  .2 antenne emettrice  .3 antenne receptrice  .4-.6 routeur distant (DHCP)
 *    Le site distant recoit Internet par ce lien ; son propre routeur garde son tunnel
 *    WireGuard et son hotspot : les tickets restent valables partout (RADIUS du proprietaire).
 */

const DEFAULT_LINK_PORT = 'ether4'; // present sur hAP lite (4 ports) comme sur hEX (5 ports)

function linkPlan(site, linkIndex) {
  const octet = site.subnetOctet || 10;
  const base = (linkIndex % 32) * 8;
  const prefix = `172.16.${octet}`;
  return {
    reseau: `${prefix}.${base}/29`,
    reseauAdresse: `${prefix}.${base}`,
    passerelle: `${prefix}.${base + 1}`,
    ipEmetteur: `${prefix}.${base + 2}`,
    ipRecepteur: `${prefix}.${base + 3}`,
    poolDistant: `${prefix}.${base + 4}-${prefix}.${base + 6}`,
    masque: '255.255.255.248',
    suffixe: linkIndex,
  };
}

function generateLinkKey() {
  // 20 caracteres sans ambiguite, a saisir a l'identique des deux cotes
  const chars = '23456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz';
  const bytes = crypto.randomBytes(20);
  return [...bytes].map((b) => chars[b % chars.length]).join('');
}

function linkSsid(site, linkIndex) {
  return `NAFA-LIEN-${(site.subnetOctet || 10)}-${linkIndex}`;
}

/**
 * Choisit l'IP de gestion d'un nouvel equipement.
 * @param {object} site
 * @param {object[]} existants equipements deja enregistres sur le site
 * @param {string} role
 */
function allocateIp(site, existants, role) {
  if (role === 'AP_HOTSPOT') {
    const used = new Set(existants.map((e) => e.ipGestion));
    const libre = computeLanPlan(site).equipementIps.find((ip) => !used.has(ip));
    if (!libre) {
      const e = new Error('Plus d\'IP de gestion libre sur ce site (8 equipements maximum par site).');
      e.status = 409;
      throw e;
    }
    return { ipGestion: libre, linkIndex: null };
  }
  // Liens : index = nombre de liens deja crees depuis ce site
  const liens = existants.filter((e) => e.role === 'PTP_EMETTEUR');
  const usedIdx = new Set(liens.map((e) => linkIndexOf(site, e.ipGestion)));
  let idx = 0;
  while (usedIdx.has(idx) && idx < 32) idx++;
  if (idx >= 32) {
    const e = new Error('Nombre maximum de liens radio atteint pour ce site.');
    e.status = 409;
    throw e;
  }
  return { ipGestion: linkPlan(site, idx).ipEmetteur, linkIndex: idx };
}

function linkIndexOf(site, ipEmetteur) {
  const last = parseInt(String(ipEmetteur || '').split('.')[3], 10);
  return Number.isNaN(last) ? -1 : Math.floor(last / 8);
}

// ------------------------------------------------------------------
// Scripts RouterOS
// ------------------------------------------------------------------

// Texte libre (noms) insere dans un script : ni retour a la ligne, ni guillemet, ni $ / [ ]
function safe(text) {
  return String(text || '').replace(/[\r\n"$\[\]{};\\]/g, ' ').trim().slice(0, 60);
}

function parsed(cmd) {
  return `:do { :local c [:parse "${cmd.replace(/"/g, '\\"')}"]; $c } on-error={}`;
}

function capScript({ site, equipement, lan }) {
  const identity = `NAFA-AP-${slugify(equipement.nom)}`.slice(0, 40);
  return [
    `# Nafa WiFi Zone - Point d'acces "${safe(equipement.nom)}" (${safe(site.nom)})`,
    '# A coller dans le Terminal du point d\'acces (WinBox > New Terminal),',
    '# apres "System > Reset Configuration > No Default Configuration".',
    `/system identity set name="${identity}"`,
    '/interface bridge add name=bridge1 comment="Nafa uplink"',
    '/interface bridge port add bridge=bridge1 interface=ether1',
    `/ip address add address=${equipement.ipGestion}/24 interface=bridge1 comment="Gestion Nafa"`,
    `/ip route add gateway=${lan.lanGateway}`,
    `/ip dns set servers=${lan.lanGateway}`,
    '# Mode CAP : le routeur du site pousse automatiquement SSID et canal',
    parsed(`/interface wireless cap set enabled=yes interfaces=wlan1,wlan2 discovery-interfaces=bridge1 bridge=bridge1 caps-man-addresses=${lan.lanGateway}`),
    parsed(`/interface wireless cap set enabled=yes interfaces=wlan1 discovery-interfaces=bridge1 bridge=bridge1 caps-man-addresses=${lan.lanGateway}`),
    parsed('/interface wifi set [find] configuration.manager=capsman'),
    parsed(`/interface wifi cap set enabled=yes discovery-interfaces=bridge1 caps-man-addresses=${lan.lanGateway}`),
    ':log info "Nafa : point d\'acces en mode CAP, en attente du routeur du site."',
  ].join('\n');
}

function ptpAntennaScript({ site, equipement, plan, side, cle, ssid }) {
  const isAp = side === 'EMETTEUR';
  const ip = isAp ? plan.ipEmetteur : plan.ipRecepteur;
  return [
    `# Nafa WiFi Zone - Lien radio ${isAp ? 'EMETTEUR (site principal)' : 'RECEPTEUR (site distant)'}`,
    `# Site principal : ${safe(site.nom)} - Antenne : ${safe(equipement.nom)}`,
    '# A coller dans le Terminal apres "System > Reset Configuration > No Default Configuration".',
    `/system identity set name="${ssid}-${isAp ? 'A' : 'B'}"`,
    '/interface bridge add name=bridge-lien',
    '/interface bridge port add bridge=bridge-lien interface=ether1',
    '/interface bridge port add bridge=bridge-lien interface=wlan1',
    `/interface wireless security-profiles add name=nafa-lien mode=dynamic-keys authentication-types=wpa2-psk unicast-ciphers=aes-ccm group-ciphers=aes-ccm wpa2-pre-shared-key="${cle}"`,
    `/interface wireless set [find default-name=wlan1] disabled=no mode=${isAp ? 'bridge' : 'station-bridge'} ssid="${ssid}" band=5ghz-a/n channel-width=20/40mhz-XX frequency=auto wireless-protocol=802.11 security-profile=nafa-lien${isAp ? ' wds-mode=dynamic wds-default-bridge=bridge-lien' : ''}`,
    `/ip address add address=${ip}/29 interface=bridge-lien comment="Gestion lien Nafa"`,
    `/ip route add gateway=${plan.passerelle}`,
    `/ip dns set servers=${plan.passerelle}`,
    `:log info "Nafa : antenne de lien ${isAp ? 'emettrice' : 'receptrice'} configuree (${ip})."`,
  ].join('\n');
}

function mainRouterLinkScript({ site, plan, port, lienSite }) {
  const n = plan.suffixe;
  return [
    `# Nafa WiFi Zone - Port de lien radio sur le routeur de ${safe(site.nom)}`,
    `# Vers : ${lienSite ? safe(lienSite.nom) : 'site distant'} - port ${port} reserve au lien (hors portail captif)`,
    `:do { /interface bridge port remove [find interface=${port}] } on-error={}`,
    `/ip address add address=${plan.passerelle}/29 interface=${port} comment="Nafa lien ${n}"`,
    `/ip pool add name=nafa-lien-${n} ranges=${plan.poolDistant}`,
    `/ip dhcp-server add name=dhcp-lien-${n} interface=${port} address-pool=nafa-lien-${n} lease-time=1d disabled=no`,
    `/ip dhcp-server network add address=${plan.reseau} gateway=${plan.passerelle} dns-server=8.8.8.8,1.1.1.1 comment="Nafa lien ${n}"`,
    `/ip firewall nat add chain=srcnat src-address=${plan.reseau} out-interface=ether1 action=masquerade comment="Nafa lien ${n}"`,
    `:log info "Nafa : port ${port} dedie au lien radio ${n}."`,
  ].join('\n');
}

// ------------------------------------------------------------------
// Fiches pas-a-pas (equipements sans API ouverte)
// ------------------------------------------------------------------

const VOCABULAIRE = {
  airos: {
    ap: 'Onglet WIRELESS : Wireless Mode = "Access Point". Onglet Ubiquiti (logo) : DESACTIVER airMAX (sinon les telephones ne voient pas le reseau).',
    ptpAp: 'Onglet WIRELESS : Wireless Mode = "Access Point" + WDS active. Onglet Ubiquiti : airMAX ACTIVE.',
    ptpSta: 'Onglet WIRELESS : Wireless Mode = "Station" + WDS active, bouton "Select..." pour choisir le SSID du lien. airMAX ACTIVE.',
    reseau: 'Onglet NETWORK : Network Mode = "Bridge", Management IP Address = "Static".',
  },
  // airOS 8 (LiteBeam 5AC, NanoBeam 5AC) : pas de case WDS (toujours actif), pas d'onglet airMAX,
  // le lien point-a-point se choisit par l'option "PtP Mode"
  airos8: {
    premiereConnexion: 'A la premiere connexion, airOS 8 impose : Country = "Burkina Faso", accepter les conditions, puis choisir un nouvel identifiant et mot de passe (notez-les).',
    ap: 'Settings > Wireless : Wireless Mode = "Access Point", PtP Mode DESACTIVE (point-multipoint).',
    ptpAp: 'Settings > Wireless : Wireless Mode = "Access Point", activer "PtP Mode". Channel Width = 20 MHz pour commencer (40 MHz une fois le lien stable). Pas de case WDS : il est toujours actif sur airOS 8.',
    ptpSta: 'Settings > Wireless : Wireless Mode = "Station", activer "PtP Mode", puis bouton "Select" a cote de SSID et choisir le SSID du lien dans la liste.',
    securite: 'Meme page, section Wireless Security : Security = "WPA2 Personal", Preshared Key = la cle ci-dessous. Cliquer "Save Changes".',
    reseau: 'Settings > Network : Network Mode = "Bridge", Management IP Address = "Static". Cliquer "Save Changes".',
  },
  pharos: {
    ap: 'Quick Setup > Operation Mode = "Access Point". Onglet Wireless : DESACTIVER MAXtream.',
    ptpAp: 'Quick Setup > Operation Mode = "Access Point", WDS active, MAXtream ACTIVE.',
    ptpSta: 'Quick Setup > Operation Mode = "Client", WDS active, "Survey" pour choisir le SSID du lien, MAXtream ACTIVE.',
    reseau: 'Onglet Network : IP statique (pas de DHCP), serveur DHCP de l\'antenne DESACTIVE.',
  },
  unifi: {
    ap: 'Application UniFi (mode autonome) : creer un reseau WiFi ouvert, sans VLAN, sans portail invite UniFi.',
    reseau: 'Reglages de l\'appareil > IP : Statique.',
  },
  omada: {
    ap: 'Mode autonome (Standalone) : SSID ouvert, pas de portail Omada, isolation des clients activee.',
    reseau: 'System > IP Settings : Static.',
  },
  tplink: {
    ap: 'Sans fil : SSID ouvert (sans mot de passe). DHCP > DESACTIVER le serveur DHCP. Brancher le cable sur un port LAN jaune, JAMAIS sur le port WAN bleu.',
    reseau: 'Reseau > LAN : remplacer l\'IP par l\'IP de gestion ci-dessous.',
  },
  tenda: {
    ap: 'Mode de fonctionnement = "AP". SSID ouvert.',
    ptpAp: 'Mode = "AP" (pont), chiffrement WPA2-AES.',
    ptpSta: 'Mode = "Client" / "Station", scanner puis choisir le SSID du lien.',
    reseau: 'IP statique, serveur DHCP desactive.',
  },
  // Wavlink, NC-link : interfaces web differentes selon le modele, memes reglages
  openwrt: {
    ap: 'Mode de fonctionnement = "AP" / "Point d\'acces" (pas "Routeur", pas "Repeteur"). SSID ouvert (aucun mot de passe), isolation des clients activee. Serveur DHCP DESACTIVE.',
    ptpAp: 'Mode = "AP" / "Bridge AP" avec WDS active. Chiffrement WPA2-PSK (AES).',
    ptpSta: 'Mode = "Client" / "Station" / "Bridge Client" avec WDS active, bouton "Scanner" pour choisir le SSID du lien.',
    reseau: 'Reseau / LAN : IP statique, serveur DHCP DESACTIVE.',
  },
  gwn: {
    premiereConnexion: 'L\'IP de la borne apparait dans les baux DHCP du routeur (IP > DHCP Server > Leases, nom "GWN..." ou MAC commencant par 00:0B:82). Mot de passe d\'usine sur l\'etiquette. Assistant de premiere connexion : choisir le role "Maitre" (Master) et le pays "Burkina Faso".',
    ap: 'Groupes SSID (SSIDs) > Ajouter : Securite = "Ouvert", portail captif GWN DESACTIVE, VLAN desactive, "Isolation client" activee. Bornes GWN supplementaires : les brancher sur le meme reseau, puis Points d\'acces > "Decouvrir" > "Appairer" : elles recoivent le meme SSID automatiquement.',
    reseau: 'Points d\'acces > (cette borne) > Configurer > IPv4 : Statique.',
  },
  comfast: {
    ap: 'Mode de fonctionnement = "AP" (Point d\'acces). SSID ouvert, serveur DHCP desactive.',
    ptpAp: 'Mode = "AP" + WDS, chiffrement WPA2-AES.',
    ptpSta: 'Mode = "Client"/"WDS Station", scanner puis choisir le SSID du lien.',
    reseau: 'Reseau > LAN : IP statique, DHCP desactive.',
  },
};

function accesUsine(modele) {
  const a = modele.acces;
  if (!a) return 'Consulter l\'etiquette de l\'appareil.';
  if (a.ip === 'DHCP') return `Adressage automatique (DHCP) - acces via ${a.login}.`;
  return `Adresse d'usine ${a.ip} - identifiant "${a.login}" / mot de passe "${a.motDePasse}" (verifier l'etiquette).`;
}

function pcIpFor(modele) {
  const ip = modele.acces?.ip;
  if (!ip || !/^\d+\.\d+\.\d+\.\d+$/.test(ip)) return null;
  const p = ip.split('.');
  return `${p[0]}.${p[1]}.${p[2]}.${p[3] === '50' ? '51' : '50'}`;
}

function ficheEtapes({ modele, role, valeurs }) {
  const v = VOCABULAIRE[modele.os] || {};
  const pcIp = pcIpFor(modele);
  const etapes = [
    { titre: 'Reinitialiser l\'antenne', detail: 'Appareil sous tension, maintenir le bouton Reset 10 secondes.' },
    {
      titre: 'Se connecter a l\'interface',
      detail: `${accesUsine(modele)}${pcIp ? ` Donner a votre PC l'IP fixe ${pcIp} / 255.255.255.0, puis ouvrir ${modele.os === 'airos8' ? 'https' : 'http'}://${modele.acces.ip}` : ''}`,
    },
  ];
  if (v.premiereConnexion) etapes.push({ titre: 'Premiere connexion', detail: v.premiereConnexion });

  if (role === 'AP_HOTSPOT') {
    etapes.push({ titre: 'Mode sans fil', detail: v.ap || 'Mode Point d\'acces (AP), en pont (bridge).' });
    etapes.push({ titre: 'Reseau WiFi', detail: `SSID : "${valeurs.ssid}" - securite : AUCUNE (le portail captif Nafa controle l'acces). Largeur de canal 20 MHz, canal automatique.` });
  } else if (role === 'PTP_EMETTEUR') {
    etapes.push({ titre: 'Mode sans fil', detail: v.ptpAp || 'Mode Point d\'acces + WDS (pont transparent).' });
    etapes.push({ titre: 'Lien chiffre', detail: `SSID du lien : "${valeurs.ssid}" - securite WPA2-AES - cle : ${valeurs.cle}${v.securite ? `. ${v.securite}` : ''}` });
  } else {
    etapes.push({ titre: 'Mode sans fil', detail: v.ptpSta || 'Mode Station/Client + WDS (pont transparent).' });
    etapes.push({ titre: 'Lien chiffre', detail: `Se connecter au SSID "${valeurs.ssid}" - WPA2-AES - cle : ${valeurs.cle}${v.securite ? `. ${v.securite}` : ''}` });
  }

  etapes.push({
    titre: 'Adresse de gestion',
    detail: `${v.reseau || 'Mode reseau pont (bridge), IP statique.'} IP : ${valeurs.ip} - masque : ${valeurs.masque} - passerelle : ${valeurs.passerelle} - DNS : ${valeurs.passerelle}.`,
  });
  etapes.push({ titre: 'Securiser', detail: 'Changer le mot de passe d\'administration de l\'antenne, puis enregistrer / appliquer.' });
  etapes.push({ titre: 'Brancher', detail: valeurs.branchement });
  return etapes;
}

/**
 * Construit la configuration complete d'un equipement.
 * @returns {{methode, modele, role, roleLibelle, valeurs, etapes, scripts}}
 */
function buildConfiguration({ equipement, site, lienSite = null, port }) {
  // Le port finit dans un script RouterOS : liste blanche stricte
  port = /^(ether|sfp)\d{1,2}$/.test(String(port || '')) ? String(port) : DEFAULT_LINK_PORT;
  const modele = findModele(equipement.modele);
  if (!modele) {
    const e = new Error(`Modele inconnu : ${equipement.modele}`);
    e.status = 400;
    throw e;
  }
  const lan = computeLanPlan(site);
  const role = equipement.role;
  const scripts = [];
  let valeurs;

  if (role === 'AP_HOTSPOT') {
    valeurs = {
      ssid: equipement.ssid || (site.ssid || site.nom),
      ip: equipement.ipGestion,
      masque: '255.255.255.0',
      passerelle: lan.lanGateway,
      branchement: 'Relier l\'antenne (via son injecteur PoE) a un port LAN du routeur du site (ether2 a ether4) ou a un switch branche dessus.',
    };
    if (modele.os === 'routeros' || modele.os === 'routeros-wifi') {
      scripts.push({ nom: `nafa-ap-${slugify(equipement.nom)}.rsc`, cible: equipement.nom, contenu: capScript({ site, equipement, lan }) });
    }
  } else {
    const plan = linkPlan(site, linkIndexOf(site, equipement.ipGestion));
    const emetteur = role === 'PTP_EMETTEUR';
    valeurs = {
      ssid: linkSsid(site, plan.suffixe),
      cle: equipement.lienCle,
      ip: emetteur ? plan.ipEmetteur : plan.ipRecepteur,
      ipAutreExtremite: emetteur ? plan.ipRecepteur : plan.ipEmetteur,
      masque: plan.masque,
      passerelle: plan.passerelle,
      portRouteur: port,
      branchement: emetteur
        ? `Antenne EMETTRICE : relier son PoE au port ${port} du routeur de ${site.nom}, orientee vers ${lienSite ? lienSite.nom : 'le site distant'}.`
        : `Antenne RECEPTRICE : relier son PoE au port ether1 (WAN / Internet) du routeur de ${lienSite ? lienSite.nom : 'du site distant'}.`,
    };
    scripts.push({
      nom: `nafa-routeur-lien-${plan.suffixe}.rsc`,
      cible: `Routeur de ${site.nom}`,
      contenu: mainRouterLinkScript({ site, plan, port, lienSite }),
    });
    if (modele.os === 'routeros') {
      ['EMETTEUR', 'RECEPTEUR'].forEach((side) => scripts.push({
        nom: `nafa-lien-${plan.suffixe}-${side.toLowerCase()}.rsc`,
        cible: side === 'EMETTEUR' ? `Antenne emettrice (${site.nom})` : `Antenne receptrice (${lienSite ? lienSite.nom : 'site distant'})`,
        contenu: ptpAntennaScript({ site, equipement, plan, side, cle: equipement.lienCle, ssid: valeurs.ssid }),
      }));
    }
  }

  const methode = modele.methode;
  const sections = [];
  if (methode === 'AUTO_CAPSMAN') {
    sections.push({
      titre: `Point d'acces ${equipement.nom}`,
      etapes: [
        { titre: 'Reinitialiser sans configuration', detail: 'WinBox > onglet Neighbors > se connecter par l\'adresse MAC. System > Reset Configuration > cocher "No Default Configuration".' },
        { titre: 'Coller le script', detail: `Ouvrir New Terminal et coller le script "${scripts[0].nom}".` },
        { titre: 'Brancher', detail: valeurs.branchement },
        { titre: 'C\'est tout', detail: `Le routeur du site detecte l'antenne et lui pousse automatiquement le SSID "${valeurs.ssid}". Elle apparait dans CAPsMAN > Remote CAP.` },
      ],
    });
  } else if (role === 'AP_HOTSPOT') {
    sections.push({ titre: `Point d'acces ${equipement.nom}`, etapes: ficheEtapes({ modele, role, valeurs }) });
  } else {
    sections.push({
      titre: `Routeur de ${site.nom}`,
      etapes: [{ titre: 'Liberer le port du lien', detail: `Coller le script "${scripts[0].nom}" dans le Terminal (WinBox > New Terminal). Le port ${port} sort du portail captif et distribue Internet au site distant.` }],
    });
    const distant = lienSite ? lienSite.nom : 'site distant';
    const recepteurValeurs = {
      ...valeurs,
      ip: valeurs.ipAutreExtremite,
      branchement: `Relier le PoE de l'antenne receptrice au port ether1 (WAN / Internet) du routeur de ${distant}.`,
    };
    if (methode === 'SCRIPT_ROUTEROS') {
      sections.push({
        titre: `Antenne emettrice (${site.nom})`,
        etapes: [
          { titre: 'Reset sans configuration', detail: 'System > Reset Configuration > "No Default Configuration", puis reconnexion WinBox par MAC.' },
          { titre: 'Coller le script', detail: `Script "${scripts[1].nom}".` },
          { titre: 'Brancher', detail: valeurs.branchement },
        ],
      });
      sections.push({
        titre: `Antenne receptrice (${distant})`,
        etapes: [
          { titre: 'Reset sans configuration', detail: 'Meme procedure.' },
          { titre: 'Coller le script', detail: `Script "${scripts[2].nom}".` },
          { titre: 'Brancher', detail: recepteurValeurs.branchement },
          { titre: 'Aligner', detail: 'Orienter les antennes l\'une vers l\'autre ; viser un signal meilleur que -65 dBm (Wireless > Registration).' },
        ],
      });
    } else {
      sections.push({ titre: `Antenne emettrice (${site.nom})`, etapes: ficheEtapes({ modele, role: 'PTP_EMETTEUR', valeurs }) });
      sections.push({ titre: `Antenne receptrice (${distant})`, etapes: ficheEtapes({ modele, role: 'PTP_RECEPTEUR', valeurs: recepteurValeurs }) });
    }
    sections.push({
      titre: 'Resultat',
      etapes: [{ titre: 'Sites relies', detail: `${distant} recoit Internet par le lien et garde son propre hotspot. Avec le RADIUS central, les tickets du proprietaire sont valables sur les deux sites.` }],
    });
  }

  if (modele.autoConfig === 'SSH_AIROS' || modele.autoConfig === 'SSH_OPENWRT') {
    const lien = role !== 'AP_HOTSPOT';
    const ipConnue = /^\d+\.\d+\.\d+\.\d+$/.test(modele.acces?.ip || '');
    sections.unshift({
      titre: 'Configuration automatique (recommandee)',
      etapes: [
        { titre: 'Brancher sur le routeur', detail: `Antenne neuve ou remise a zero (Reset 10 s), reliee par son PoE a un port libre du routeur de ${site.nom} (ex : ether3).` },
        ...(modele.autoConfig === 'SSH_OPENWRT' ? [{
          titre: 'Acces SSH',
          detail: `La plateforme se connecte en SSH (compte root, mot de passe de l'interface web ; "${modele.acces?.motDePasse || 'admin'}" en usine). `
            + (ipConnue ? '' : 'Indiquer l\'adresse IP actuelle de l\'antenne (etiquette) dans "Antenne deja configuree ?". ')
            + 'Si le firmware de l\'antenne n\'ouvre pas le SSH, la plateforme le signale sans rien modifier : suivre alors la fiche ci-dessous.',
        }] : []),
        { titre: 'Lancer', detail: lien
          ? 'Cliquer "Configurer automatiquement" et choisir "Antenne emettrice". Une fois terminee, la debrancher, brancher la receptrice au meme endroit et choisir "Antenne receptrice".'
          : 'Cliquer "Configurer automatiquement". La plateforme ecrit les reglages et l\'antenne redemarre (1 min).' },
        { titre: 'Poser', detail: lien ? 'Installer les deux antennes et les brancher comme indique plus bas (etape "Brancher" de chaque antenne), puis les aligner.' : valeurs.branchement },
        { titre: 'En cas d\'echec', detail: 'Les etapes manuelles ci-dessous donnent exactement les memes reglages.' },
      ],
    });
  }

  return {
    methode,
    autoConfig: modele.autoConfig || null,
    modele,
    role,
    roleLibelle: ROLES[role] || role,
    valeurs,
    sections,
    scripts,
  };
}

module.exports = {
  DEFAULT_LINK_PORT,
  linkPlan,
  generateLinkKey,
  allocateIp,
  buildConfiguration,
};
