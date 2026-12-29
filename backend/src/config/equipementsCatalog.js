/**
 * Catalogue des equipements reseau les plus repandus dans les WiFi zones au Burkina Faso.
 *
 * methode :
 *  - AUTO_CAPSMAN : point d'acces MikroTik. Un court script le passe en mode CAP ; le routeur
 *                   (controleur CAPsMAN installe par le script d'onboarding) lui pousse ensuite
 *                   SSID, canal et pont automatiquement. Zero reglage manuel.
 *  - SCRIPT_ROUTEROS : antenne MikroTik de lien point-a-point, configuree par script genere.
 *  - FICHE : equipement d'une autre marque (pas d'API ouverte).
 *            autoConfig 'SSH_AIROS' (Ubiquiti airOS) ou 'SSH_OPENWRT' (firmwares bases sur OpenWrt :
 *            Wavlink, NC-link...) : la plateforme le configure elle-meme en SSH a travers le
 *            routeur du site ; la fiche reste en secours. La plateforme calcule toutes
 *            les valeurs (IP, SSID, cle, mode) et produit une fiche pas-a-pas ; cote routeur,
 *            l'IP de gestion est automatiquement exemptee du portail captif.
 *
 * acces : valeurs d'usine habituelles (a verifier sur l'etiquette de l'appareil).
 */
const CATALOGUE = [
  // ---------- MikroTik : routeurs hotspot ----------
  { cle: 'mikrotik-hap-lite', marque: 'MikroTik', modele: 'hAP lite (RB941-2nD)', type: 'ROUTEUR', bande: '2.4 GHz', methode: 'SCRIPT_ONBOARDING', os: 'routeros', note: 'Le plus vendu pour les petites zones. 4 ports 100 Mb, WiFi 2.4 GHz.' },
  { cle: 'mikrotik-hap-ac-lite', marque: 'MikroTik', modele: 'hAP ac lite', type: 'ROUTEUR', bande: '2.4 + 5 GHz', methode: 'SCRIPT_ONBOARDING', os: 'routeros', note: 'Double bande, bon pour 30 a 50 clients.' },
  { cle: 'mikrotik-hap-ac2', marque: 'MikroTik', modele: 'hAP ac²', type: 'ROUTEUR', bande: '2.4 + 5 GHz', methode: 'SCRIPT_ONBOARDING', os: 'routeros', note: 'Ports gigabit, CPU 4 coeurs : zones de 50 a 100 clients.' },
  { cle: 'mikrotik-hap-ax2', marque: 'MikroTik', modele: 'hAP ax² / ax³', type: 'ROUTEUR', bande: '2.4 + 5 GHz (WiFi 6)', methode: 'SCRIPT_ONBOARDING', os: 'routeros-wifi', note: 'WiFi 6, pilote "wifi" de RouterOS 7 (pris en charge par le script).' },
  { cle: 'mikrotik-hex', marque: 'MikroTik', modele: 'hEX (RB750Gr3)', type: 'ROUTEUR', bande: 'Sans WiFi', methode: 'SCRIPT_ONBOARDING', os: 'routeros', note: 'Routeur filaire : a combiner avec des antennes / points d\'acces.' },
  { cle: 'mikrotik-rb951', marque: 'MikroTik', modele: 'RB951Ui-2HnD', type: 'ROUTEUR', bande: '2.4 GHz', methode: 'SCRIPT_ONBOARDING', os: 'routeros', note: 'Ancien mais tres repandu, RouterOS 7 requis pour WireGuard.' },
  { cle: 'mikrotik-rb750r2', marque: 'MikroTik', modele: 'hEX lite (RB750r2)', type: 'ROUTEUR', bande: 'Sans WiFi', methode: 'SCRIPT_ONBOARDING', os: 'routeros', note: 'RouterBOARD filaire d\'entree de gamme : a combiner avec des points d\'acces.' },
  { cle: 'mikrotik-rb760igs', marque: 'MikroTik', modele: 'hEX S (RB760iGS)', type: 'ROUTEUR', bande: 'Sans WiFi', methode: 'SCRIPT_ONBOARDING', os: 'routeros', note: 'Ports gigabit + SFP, sortie PoE sur ether5 pour alimenter une antenne.' },
  { cle: 'mikrotik-rb2011', marque: 'MikroTik', modele: 'RB2011UiAS-2HnD', type: 'ROUTEUR', bande: '2.4 GHz', methode: 'SCRIPT_ONBOARDING', os: 'routeros', note: '10 ports : pratique pour brancher plusieurs antennes sur la meme zone.' },
  { cle: 'mikrotik-rb3011', marque: 'MikroTik', modele: 'RB3011UiAS', type: 'ROUTEUR', bande: 'Sans WiFi', methode: 'SCRIPT_ONBOARDING', os: 'routeros', note: '10 ports gigabit, pour les zones avec beaucoup d\'antennes.' },
  { cle: 'mikrotik-rb4011', marque: 'MikroTik', modele: 'RB4011iGS+', type: 'ROUTEUR', bande: 'Sans WiFi (ou 5 GHz selon version)', methode: 'SCRIPT_ONBOARDING', os: 'routeros', note: 'CPU 4 coeurs : grosses zones (plusieurs centaines de clients).' },
  { cle: 'mikrotik-rb5009', marque: 'MikroTik', modele: 'RB5009UG+S+IN', type: 'ROUTEUR', bande: 'Sans WiFi', methode: 'SCRIPT_ONBOARDING', os: 'routeros', note: 'Haut de gamme, port 2.5 Gb + SFP+.' },

  // ---------- MikroTik : points d'acces (CAPsMAN) ----------
  { cle: 'mikrotik-cap-lite', marque: 'MikroTik', modele: 'cAP lite', type: 'AP_INTERIEUR', bande: '2.4 GHz', methode: 'AUTO_CAPSMAN', os: 'routeros', acces: { ip: '192.168.88.1', login: 'admin', motDePasse: '(vide ou etiquette)' }, note: 'Plafonnier interieur, ideal maquis / boutique.' },
  { cle: 'mikrotik-cap-ac', marque: 'MikroTik', modele: 'cAP ac', type: 'AP_INTERIEUR', bande: '2.4 + 5 GHz', methode: 'AUTO_CAPSMAN', os: 'routeros', acces: { ip: '192.168.88.1', login: 'admin', motDePasse: '(vide ou etiquette)' } },
  { cle: 'mikrotik-wap', marque: 'MikroTik', modele: 'wAP / wAP ac', type: 'AP_EXTERIEUR', bande: '2.4 / 5 GHz', methode: 'AUTO_CAPSMAN', os: 'routeros', acces: { ip: '192.168.88.1', login: 'admin', motDePasse: '(vide ou etiquette)' }, note: 'Etanche, pour couvrir une cour ou une rue.' },
  { cle: 'mikrotik-hap-lite-ap', marque: 'MikroTik', modele: 'hAP lite utilise en point d\'acces', type: 'AP_INTERIEUR', bande: '2.4 GHz', methode: 'AUTO_CAPSMAN', os: 'routeros', acces: { ip: '192.168.88.1', login: 'admin', motDePasse: '(vide ou etiquette)' }, note: 'Solution economique pour etendre la zone.' },
  { cle: 'mikrotik-rb-ap', marque: 'MikroTik', modele: 'RouterBOARD avec WiFi utilise en point d\'acces (RB951, RB2011-2HnD, RB941...)', type: 'AP_INTERIEUR', bande: '2.4 GHz', methode: 'AUTO_CAPSMAN', os: 'routeros', acces: { ip: '192.168.88.1', login: 'admin', motDePasse: '(vide ou etiquette)' }, note: 'Recycle un ancien routeur RB en point d\'acces pilote par le routeur du site.' },

  // ---------- MikroTik : liens point-a-point ----------
  { cle: 'mikrotik-sxt-lite5', marque: 'MikroTik', modele: 'SXT Lite5', type: 'PTP', bande: '5 GHz', methode: 'SCRIPT_ROUTEROS', os: 'routeros', portee: 'jusqu\'a 3 km', acces: { ip: '192.168.88.1', login: 'admin', motDePasse: '(vide ou etiquette)' } },
  { cle: 'mikrotik-lhg5', marque: 'MikroTik', modele: 'LHG 5 / LHG XL 5', type: 'PTP', bande: '5 GHz', methode: 'SCRIPT_ROUTEROS', os: 'routeros', portee: 'jusqu\'a 10 km', acces: { ip: '192.168.88.1', login: 'admin', motDePasse: '(vide ou etiquette)' } },
  { cle: 'mikrotik-groove', marque: 'MikroTik', modele: 'Groove 52', type: 'AP_EXTERIEUR', bande: '2.4 + 5 GHz', methode: 'AUTO_CAPSMAN', os: 'routeros', acces: { ip: '192.168.88.1', login: 'admin', motDePasse: '(vide ou etiquette)' } },

  // ---------- Ubiquiti ----------
  { cle: 'ubnt-nanostation-m2', marque: 'Ubiquiti', modele: 'NanoStation M2 / loco M2', type: 'AP_EXTERIEUR', bande: '2.4 GHz', methode: 'FICHE', autoConfig: 'SSH_AIROS', os: 'airos', acces: { ip: '192.168.1.20', login: 'ubnt', motDePasse: 'ubnt' }, note: 'Tres repandue pour arroser un quartier en 2.4 GHz.' },
  { cle: 'ubnt-nanostation-m5', marque: 'Ubiquiti', modele: 'NanoStation M5 / loco M5', type: 'PTP', bande: '5 GHz', methode: 'FICHE', autoConfig: 'SSH_AIROS', os: 'airos', portee: 'jusqu\'a 5 km', acces: { ip: '192.168.1.20', login: 'ubnt', motDePasse: 'ubnt' } },
  // Les modeles "M" tournent sous airOS 6, les modeles "AC" sous airOS 8 : ecrans differents
  { cle: 'ubnt-litebeam-m5', marque: 'Ubiquiti', modele: 'LiteBeam M5', type: 'PTP', bande: '5 GHz', methode: 'FICHE', autoConfig: 'SSH_AIROS', os: 'airos', portee: 'jusqu\'a 10 km', acces: { ip: '192.168.1.20', login: 'ubnt', motDePasse: 'ubnt' }, note: 'airOS 6 (generation M).' },
  { cle: 'ubnt-litebeam-5ac', marque: 'Ubiquiti', modele: 'LiteBeam 5AC (Gen2 / LR / LBE-5AC-23)', type: 'PTP', bande: '5 GHz', methode: 'FICHE', autoConfig: 'SSH_AIROS', os: 'airos8', portee: 'jusqu\'a 15 km', acces: { ip: '192.168.1.20', login: 'ubnt', motDePasse: 'ubnt' }, note: 'airOS 8 (generation AC).' },
  { cle: 'ubnt-nanobeam-5ac', marque: 'Ubiquiti', modele: 'NanoBeam 5AC', type: 'PTP', bande: '5 GHz', methode: 'FICHE', autoConfig: 'SSH_AIROS', os: 'airos8', portee: 'jusqu\'a 15 km', acces: { ip: '192.168.1.20', login: 'ubnt', motDePasse: 'ubnt' }, note: 'airOS 8 (generation AC).' },
  { cle: 'ubnt-liteap-ac', marque: 'Ubiquiti', modele: 'LiteAP AC / LiteAP GPS (LAP-120, LAP-GPS)', type: 'PTP', bande: '5 GHz', methode: 'FICHE', autoConfig: 'SSH_AIROS', os: 'airos8', portee: 'secteur 120°, jusqu\'a 10 km', acces: { ip: '192.168.1.20', login: 'ubnt', motDePasse: 'ubnt' }, note: 'airOS 8. Station de base : un LiteAP emetteur peut servir plusieurs LiteBeam / NanoBeam recepteurs.' },
  { cle: 'ubnt-unifi-ac-lite', marque: 'Ubiquiti', modele: 'UniFi AP AC Lite / LR / U6 Lite', type: 'AP_INTERIEUR', bande: '2.4 + 5 GHz', methode: 'FICHE', os: 'unifi', acces: { ip: 'DHCP', login: 'application UniFi', motDePasse: '-' } },

  // ---------- TP-Link ----------
  { cle: 'tplink-cpe210', marque: 'TP-Link', modele: 'CPE210 / CPE220', type: 'AP_EXTERIEUR', bande: '2.4 GHz', methode: 'FICHE', os: 'pharos', acces: { ip: '192.168.0.254', login: 'admin', motDePasse: 'admin' }, note: 'Alternative economique a la NanoStation M2.' },
  { cle: 'tplink-cpe510', marque: 'TP-Link', modele: 'CPE510 / CPE605', type: 'PTP', bande: '5 GHz', methode: 'FICHE', os: 'pharos', portee: 'jusqu\'a 10 km', acces: { ip: '192.168.0.254', login: 'admin', motDePasse: 'admin' } },
  { cle: 'tplink-eap-outdoor', marque: 'TP-Link', modele: 'EAP110 / EAP225 Outdoor', type: 'AP_EXTERIEUR', bande: '2.4 / 5 GHz', methode: 'FICHE', os: 'omada', acces: { ip: 'DHCP (ou 192.168.0.254)', login: 'admin', motDePasse: 'admin' } },
  { cle: 'tplink-wr841n', marque: 'TP-Link', modele: 'TL-WR840N / WR841N (en point d\'acces)', type: 'AP_INTERIEUR', bande: '2.4 GHz', methode: 'FICHE', os: 'tplink', acces: { ip: '192.168.0.1', login: 'admin', motDePasse: 'admin' }, note: 'Routeur domestique transforme en simple point d\'acces.' },

  // ---------- Wavlink (firmware base sur OpenWrt) ----------
  { cle: 'wavlink-aerial', marque: 'Wavlink', modele: 'AERIAL HD2 / HD4 / HD6 (point d\'acces exterieur)', type: 'AP_EXTERIEUR', bande: '2.4 + 5 GHz', methode: 'FICHE', autoConfig: 'SSH_OPENWRT', os: 'openwrt', acces: { ip: '192.168.10.1', login: 'admin', motDePasse: 'admin' }, note: 'Configuration automatique si le SSH de l\'antenne est ouvert ; sinon fiche manuelle.' },
  { cle: 'wavlink-cpe', marque: 'Wavlink', modele: 'CPE / pont exterieur 5 GHz', type: 'PTP', bande: '5 GHz', methode: 'FICHE', autoConfig: 'SSH_OPENWRT', os: 'openwrt', portee: 'jusqu\'a 5 km', acces: { ip: '192.168.10.1', login: 'admin', motDePasse: 'admin' }, note: 'Configuration automatique si le SSH de l\'antenne est ouvert ; sinon fiche manuelle.' },

  // ---------- NC-link (firmware base sur OpenWrt) ----------
  { cle: 'nclink-ap', marque: 'NC-link', modele: 'Point d\'acces exterieur', type: 'AP_EXTERIEUR', bande: '2.4 / 5 GHz', methode: 'FICHE', autoConfig: 'SSH_OPENWRT', os: 'openwrt', acces: { ip: 'voir etiquette', login: 'admin', motDePasse: 'admin' }, note: 'Adresse d\'usine variable selon le modele : la saisir dans « Antenne deja configuree ? ».' },
  { cle: 'nclink-cpe', marque: 'NC-link', modele: 'CPE / pont exterieur 5 GHz', type: 'PTP', bande: '5 GHz', methode: 'FICHE', autoConfig: 'SSH_OPENWRT', os: 'openwrt', portee: 'jusqu\'a 5 km', acces: { ip: 'voir etiquette', login: 'admin', motDePasse: 'admin' }, note: 'Adresse d\'usine variable selon le modele : la saisir dans « Antenne deja configuree ? ».' },

  // ---------- Grandstream (GWN) ----------
  // Pas d'acces SSH en ecriture : la premiere borne devient "Maitre" et pousse ensuite
  // elle-meme le SSID aux autres bornes GWN du reseau (appairage).
  { cle: 'grandstream-gwn-interieur', marque: 'Grandstream', modele: 'GWN7602 / GWN7605 / GWN7615 / GWN7625', type: 'AP_INTERIEUR', bande: '2.4 + 5 GHz', methode: 'FICHE', os: 'gwn', acces: { ip: 'DHCP', login: 'admin (mot de passe sur l\'etiquette)', motDePasse: 'etiquette' }, note: 'Une borne Maitre configure automatiquement les autres bornes GWN par appairage.' },
  { cle: 'grandstream-gwn-exterieur', marque: 'Grandstream', modele: 'GWN7605LR / GWN7630LR / GWN7660LR', type: 'AP_EXTERIEUR', bande: '2.4 + 5 GHz', methode: 'FICHE', os: 'gwn', acces: { ip: 'DHCP', login: 'admin (mot de passe sur l\'etiquette)', motDePasse: 'etiquette' }, note: 'Exterieur longue portee. Une borne Maitre configure les autres par appairage.' },

  // ---------- Tenda / Comfast ----------
  { cle: 'tenda-o3', marque: 'Tenda', modele: 'O3 / O1 / O6', type: 'PTP', bande: '2.4 / 5 GHz', methode: 'FICHE', os: 'tenda', portee: 'jusqu\'a 5 km', acces: { ip: '192.168.2.1', login: 'admin', motDePasse: 'admin' } },
  { cle: 'comfast-e314n', marque: 'Comfast', modele: 'CF-E314N / CF-E312A', type: 'AP_EXTERIEUR', bande: '2.4 / 5 GHz', methode: 'FICHE', os: 'comfast', acces: { ip: '192.168.10.1', login: 'admin', motDePasse: 'admin' }, note: 'Bon marche, tres present sur les marches de Ouagadougou et Bobo.' },
];

const ROLES = {
  AP_HOTSPOT: 'Point d\'acces du hotspot (diffuse le WiFi du site)',
  PTP_EMETTEUR: 'Lien radio - cote site principal (emetteur)',
  PTP_RECEPTEUR: 'Lien radio - cote site distant (recepteur)',
};

function findModele(cle) {
  return CATALOGUE.find((m) => m.cle === cle) || null;
}

module.exports = { CATALOGUE, ROLES, findModele };
