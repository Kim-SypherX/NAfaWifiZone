const assert = require('assert');
const { Server, utils } = require('ssh2');
const { md5crypt } = require('./src/services/md5crypt');
const ubiquiti = require('./src/services/ubiquitiService');
const passage = require('./src/services/passageAntenneService');
const autoConfig = require('./src/services/autoConfigAntenneService');
const openwrt = require('./src/services/openwrtService');

/**
 * Tests de la configuration automatique Ubiquiti, sans materiel :
 *  - une fausse antenne airOS (serveur SSH qui se comporte comme dropbear sur airOS) ;
 *  - un faux routeur MikroTik (API RouterOS en memoire).
 */

// system.cfg d'usine typique d'une antenne airOS 6 (mode Station, IP 192.168.1.20)
const CFG_USINE = `aaa.status=disabled
bridge.1.devname=br0
bridge.1.port.1.devname=eth0
bridge.1.port.2.devname=ath0
bridge.status=enabled
dhcpc.1.devname=br0
dhcpc.1.status=disabled
netconf.1.devname=eth0
netconf.1.ip=0.0.0.0
netconf.1.status=enabled
netconf.2.devname=ath0
netconf.2.ip=0.0.0.0
netconf.2.status=enabled
netconf.3.devname=br0
netconf.3.ip=192.168.1.20
netconf.3.netmask=255.255.255.0
netconf.3.status=enabled
netmode=bridge
radio.1.mode=managed
radio.1.polling=enabled
radio.countrycode=840
route.1.devname=br0
route.1.gateway=192.168.1.1
route.1.ip=0.0.0.0
route.1.netmask=0
route.1.status=enabled
users.1.name=ubnt
users.1.password=$1$Ab3.xY9z$7Z2uWKgvnLAQqrDuEpd9d.
users.status=enabled
wireless.1.devname=ath0
wireless.1.ssid=ubnt
wpasupplicant.device.1.driver=madwifi
wpasupplicant.status=disabled
`;

// ------------------------------------------------------------------
// Fausse antenne airOS
// ------------------------------------------------------------------
function demarrerAntenne({ version = 'XW.v6.3.6.33330.210818.1940', cfg = CFG_USINE, login = 'ubnt', motDePasse = 'ubnt' } = {}) {
  const etat = { cfg, enregistre: null, redemarree: false, commandes: [] };
  const server = new Server({ hostKeys: [utils.generateKeyPairSync('ed25519').private] }, (client) => {
    client.on('authentication', (ctx) => {
      if (ctx.method === 'password' && ctx.username === login && ctx.password === motDePasse) ctx.accept();
      else ctx.reject(['password']);
    }).on('ready', () => {
      client.on('session', (acceptSession) => {
        const session = acceptSession();
        session.on('exec', (accept, reject, info) => {
          const stream = accept();
          const cmd = info.command;
          etat.commandes.push(cmd);
          const repondre = (out, code = 0) => { stream.write(out); stream.exit(code); stream.end(); };
          if (cmd === 'cat /etc/version') return repondre(`${version}\n`);
          if (cmd === 'cat /tmp/system.cfg') return repondre(etat.cfg);
          if (cmd.startsWith('cat > /tmp/system.cfg.nafa')) {
            let recu = '';
            stream.on('data', (d) => { recu += d; });
            stream.on('end', () => {
              etat.cfg = recu;
              etat.enregistre = recu; // cfgmtd -w -p /etc/
              repondre('NAFA_OK\n');
            });
            return undefined;
          }
          if (cmd.includes('reboot')) { etat.redemarree = true; return repondre(''); }
          return repondre('', 127);
        });
      });
    });
  });
  return new Promise((resolve) => server.listen(0, '127.0.0.1', () => resolve({ server, port: server.address().port, etat })));
}


// ------------------------------------------------------------------
// Fausse antenne OpenWrt (Wavlink / NC-link) : dropbear + uci
// ------------------------------------------------------------------
const UCI_USINE = `wireless.radio0=wifi-device
wireless.radio0.type='mac80211'
wireless.radio0.band='2g'
wireless.radio0.channel='1'
wireless.default_radio0=wifi-iface
wireless.default_radio0.device='radio0'
wireless.default_radio0.network='lan'
wireless.default_radio0.mode='ap'
wireless.default_radio0.ssid='WAVLINK-2.4G'
wireless.default_radio0.encryption='none'
wireless.cfg043579=wifi-iface
wireless.cfg043579.device='radio0'
wireless.cfg043579.ssid='WAVLINK-Guest'
wireless.radio1=wifi-device
wireless.radio1.type='mac80211'
wireless.radio1.hwmode='11a'
wireless.radio1.channel='36'
`;

function demarrerOpenwrt({ openwrt: estOpenwrt = true, login = 'root', motDePasse = 'admin', uci = UCI_USINE } = {}) {
  const etat = { lot: null, motDePasse: null, redemarree: false, commandes: [] };
  const server = new Server({ hostKeys: [utils.generateKeyPairSync('ed25519').private] }, (client) => {
    client.on('authentication', (ctx) => {
      if (ctx.method === 'password' && ctx.username === login && ctx.password === motDePasse) ctx.accept();
      else ctx.reject(['password']);
    }).on('ready', () => {
      client.on('session', (acceptSession) => {
        const session = acceptSession();
        session.on('exec', (accept, reject, info) => {
          const stream = accept();
          const cmd = info.command;
          etat.commandes.push(cmd);
          const repondre = (out, code = 0) => { stream.write(out); stream.exit(code); stream.end(); };
          const lireStdin = (fin) => { let recu = ''; stream.on('data', (d) => { recu += d; }); stream.on('end', () => fin(recu)); };
          if (cmd.startsWith('cat /etc/openwrt_release')) {
            return repondre(estOpenwrt ? "DISTRIB_ID='OpenWrt'\nDISTRIB_DESCRIPTION='OpenWrt 19.07.7'\n/sbin/uci\n" : '');
          }
          if (cmd === 'uci show wireless') return repondre(uci);
          if (cmd.includes('uci batch')) return lireStdin((recu) => { etat.lot = recu; repondre('NAFA_OK\n'); });
          if (cmd.startsWith('passwd root')) return lireStdin((recu) => { etat.motDePasse = recu.split('\n')[0]; repondre('NAFA_PW\n'); });
          if (cmd.includes('reboot')) { etat.redemarree = true; return repondre(''); }
          return repondre('', 127);
        });
      });
    });
  });
  return new Promise((resolve) => server.listen(0, '127.0.0.1', () => resolve({ server, port: server.address().port, etat })));
}

// ------------------------------------------------------------------
// Faux routeur MikroTik (API RouterOS)
// ------------------------------------------------------------------
function fauxRouteur({ baux = [], bridgePorts = [{ interface: 'ether3', bridge: 'bridge1' }], adresses = [{ address: '10.25.1.1/24' }], routes = [{ gateway: '192.168.100.1' }] } = {}) {
  let n = 0;
  const tables = { '/ip/firewall/nat': [{ '.id': '*HS', chain: 'dstnat', comment: 'hotspot' }], '/ip/hotspot/ip-binding': [], '/ip/address': [...adresses] };
  const journal = [];
  const conn = {
    journal,
    tables,
    ferme: false,
    async close() { this.ferme = true; },
    async write(chemin, params = []) {
      journal.push([chemin, params]);
      const args = Object.fromEntries(params.filter((p) => p.startsWith('=')).map((p) => { const i = p.indexOf('=', 1); return [p.slice(1, i), p.slice(i + 1)]; }));
      const filtre = params.find((p) => p.startsWith('?'));
      if (chemin === '/ip/dhcp-server/lease/print') return baux;
      if (chemin === '/interface/bridge/port/print') return bridgePorts.filter((b) => !filtre || filtre === `?interface=${b.interface}`);
      if (chemin === '/ip/route/print') return routes;
      if (chemin === '/ping') return [{ sent: '3', received: args.address === '10.25.1.4' ? '3' : '0' }];
      const base = chemin.replace(/\/(print|add|remove)$/, '');
      const t = tables[base];
      if (!t) throw new Error(`no such command ${chemin}`);
      if (chemin.endsWith('/print')) {
        if (filtre) { const [k, v] = filtre.slice(1).split('='); return t.filter((r) => r[k] === v); }
        return t;
      }
      if (chemin.endsWith('/add')) {
        const ligne = { '.id': `*${++n}`, ...args };
        const avant = ligne['place-before'];
        delete ligne['place-before'];
        if (avant) t.splice(t.findIndex((r) => r['.id'] === avant), 0, ligne);
        else t.push(ligne);
        return [];
      }
      if (chemin.endsWith('/remove')) { t.splice(t.findIndex((r) => r['.id'] === args['.id']), 1); return []; }
      return [];
    },
  };
  return conn;
}

const marques = (conn) => Object.values(conn.tables).flat().filter((r) => r.comment === passage.MARQUE);

const site = { id: 's1', nom: 'Zone Gounghin', subnetOctet: 25, mikrotikHost: '127.0.0.1', tunnelIp: '10.99.0.5/32' };
const distant = { id: 's2', nom: 'Zone Pissy', subnetOctet: 26 };

async function run() {
  console.log('--- Tests configuration automatique Ubiquiti ---');

  console.log('Test 1 : mot de passe au format airOS identique a openssl');
  assert.strictEqual(md5crypt('ubnt', 'Ab3.xY9z'), '$1$Ab3.xY9z$7Z2uWKgvnLAQqrDuEpd9d.');

  console.log('Test 2 : point d\'acces hotspot -> reseau ouvert, airMAX coupe, IP fixe du LAN');
  let { cfg } = ubiquiti.appliquerReglages(ubiquiti.parseCfg(CFG_USINE), {
    mode: 'AP_OUVERT',
    valeurs: { ssid: 'Zone Gounghin', ip: '10.25.1.4', masque: '255.255.255.0', passerelle: '10.25.1.1' },
  });
  assert.strictEqual(cfg.get('radio.1.mode'), 'master');
  assert.strictEqual(cfg.get('radio.1.polling'), 'disabled');
  assert.strictEqual(cfg.get('aaa.status'), 'disabled');
  assert.strictEqual(cfg.get('netconf.3.ip'), '10.25.1.4');
  assert.strictEqual(cfg.get('route.1.gateway'), '10.25.1.1');
  assert.strictEqual(cfg.get('radio.countrycode'), '854');
  assert.strictEqual(cfg.get('bridge.1.port.2.devname'), 'ath0', 'le reste du fichier est conserve');

  console.log('Test 3 : emetteur du lien -> AP WPA2 + WDS ; recepteur -> station WPA2 + WDS');
  const lien = { ssid: 'NAFA-LIEN-25-0', cle: 'K7mP2xQ9vR4tW8nZ', masque: '255.255.255.248', passerelle: '172.16.25.1' };
  ({ cfg } = ubiquiti.appliquerReglages(ubiquiti.parseCfg(CFG_USINE), { mode: 'AP_LIEN', valeurs: { ...lien, ip: '172.16.25.2' } }));
  assert.strictEqual(cfg.get('radio.1.mode'), 'master');
  assert.strictEqual(cfg.get('wireless.1.wds.status'), 'enabled');
  assert.strictEqual(cfg.get('aaa.1.wpa.psk'), lien.cle);
  assert.strictEqual(cfg.get('aaa.1.devname'), 'ath0');
  assert.strictEqual(cfg.get('wpasupplicant.status'), 'disabled');
  ({ cfg } = ubiquiti.appliquerReglages(ubiquiti.parseCfg(CFG_USINE), { mode: 'STATION_LIEN', valeurs: { ...lien, ip: '172.16.25.3' } }));
  assert.strictEqual(cfg.get('radio.1.mode'), 'managed');
  assert.strictEqual(cfg.get('wpasupplicant.profile.1.network.1.psk'), lien.cle);
  assert.strictEqual(cfg.get('wpasupplicant.profile.1.network.1.ssid'), lien.ssid);
  assert.strictEqual(cfg.get('aaa.status'), 'disabled');
  assert.strictEqual(cfg.get('netconf.3.ip'), '172.16.25.3');

  console.log('Test 4 : valeurs dangereuses refusees (pas d\'injection dans le fichier)');
  assert.throws(() => ubiquiti.appliquerReglages(ubiquiti.parseCfg(CFG_USINE), { mode: 'AP_LIEN', valeurs: { ...lien, cle: 'abc\nusers.1.password=x', ip: '172.16.25.2' } }), /Clé/);
  assert.throws(() => ubiquiti.appliquerReglages(ubiquiti.parseCfg(CFG_USINE), { mode: 'AP_OUVERT', valeurs: { ssid: 'a\nb', ip: '10.25.1.4', masque: '255.255.255.0', passerelle: '10.25.1.1' } }), /SSID/);
  assert.strictEqual(ubiquiti.appliquerReglages(ubiquiti.parseCfg(CFG_USINE), { mode: 'AP_OUVERT', valeurs: { ssid: 'Maquis Café', ip: '10.25.1.4', masque: '255.255.255.0', passerelle: '10.25.1.1' } }).cfg.get('wireless.1.ssid'), 'Maquis Café');
  assert.throws(() => ubiquiti.appliquerReglages(ubiquiti.parseCfg('foo=bar'), { mode: 'AP_LIEN', valeurs: { ...lien, ip: '172.16.25.2' } }), /non reconnu/);

  console.log('Test 5 : SSH reel vers une fausse antenne airOS 6 -> fichier ecrit, mot de passe change, redemarrage');
  let antenne = await demarrerAntenne();
  const r = await ubiquiti.configurer({ host: '127.0.0.1', port: antenne.port, mode: 'AP_LIEN', valeurs: { ...lien, ip: '172.16.25.2' } });
  const ecrit = ubiquiti.parseCfg(antenne.etat.enregistre);
  assert.strictEqual(ecrit.get('aaa.1.wpa.psk'), lien.cle);
  assert.strictEqual(ecrit.get('users.1.name'), 'nafa');
  const hash = ecrit.get('users.1.password');
  assert.strictEqual(md5crypt(r.motDePasse, hash.split('$')[2]), hash, 'le nouveau mot de passe est bien celui renvoye');
  assert.strictEqual(r.airos, 6);
  await new Promise((ok) => setTimeout(ok, 50));
  assert.ok(antenne.etat.redemarree);
  antenne.server.close();

  console.log('Test 6 : mauvais mot de passe -> erreur claire, rien n\'est ecrit');
  antenne = await demarrerAntenne({ motDePasse: 'autre' });
  await assert.rejects(ubiquiti.configurer({ host: '127.0.0.1', port: antenne.port, mode: 'AP_LIEN', valeurs: { ...lien, ip: '172.16.25.2' } }), (e) => e.code === 'AUTH_ANTENNE');
  assert.strictEqual(antenne.etat.enregistre, null);
  antenne.server.close();

  console.log('Test 7 : routeur -> antenne airOS 8 trouvee par son bail DHCP (MAC Ubiquiti)');
  let routeur = fauxRouteur({ baux: [
    { address: '10.25.1.50', 'mac-address': 'AA:BB:CC:00:00:01', status: 'bound' },
    { address: '10.25.1.51', 'mac-address': 'F4:92:BF:12:34:56', status: 'bound' },
  ] });
  let p = await passage.ouvrir(routeur, { viaTunnel: true });
  assert.strictEqual(p.ip, '10.25.1.51');
  assert.strictEqual(p.source, 'DHCP');
  const dnat = routeur.tables['/ip/firewall/nat'][0];
  assert.strictEqual(dnat['to-addresses'], '10.25.1.51');
  assert.strictEqual(dnat['in-interface'], 'wg-nafa');
  assert.strictEqual(dnat.chain, 'dstnat', 'place avant les regles hotspot');
  assert.ok(routeur.tables['/ip/hotspot/ip-binding'].some((b) => b['mac-address'] === 'F4:92:BF:12:34:56'));
  await passage.fermer(routeur);
  assert.strictEqual(marques(routeur).length, 0, 'tout est retire');
  assert.strictEqual(routeur.tables['/ip/firewall/nat'].length, 1, 'la regle hotspot reste');

  console.log('Test 8 : antenne airOS 6 en usine -> adresse /32 vers 192.168.1.20 sur le bridge du port');
  routeur = fauxRouteur({ adresses: [{ address: '10.25.1.1/24' }, { address: '192.168.1.37/24' }], routes: [{ gateway: '192.168.1.1' }] });
  p = await passage.ouvrir(routeur, { port: 'ether3', viaTunnel: true });
  assert.strictEqual(p.ip, '192.168.1.20');
  const temp = routeur.tables['/ip/address'].find((a) => a.comment === passage.MARQUE);
  assert.deepStrictEqual([temp.address, temp.network, temp.interface], ['192.168.1.249/32', '192.168.1.20', 'bridge1']);
  await assert.rejects(passage.ouvrir(fauxRouteur(), {}), (e) => e.code === 'PORT_REQUIS');
  await assert.rejects(passage.ouvrir(fauxRouteur(), { port: 'ether3; /system reset' }), (e) => e.code === 'PORT_INVALIDE');

  console.log('Test 9 : box Internet en 192.168.1.20 ou deux antennes neuves -> refus explicite');
  await assert.rejects(passage.ouvrir(fauxRouteur({ routes: [{ gateway: '192.168.1.20' }] }), { port: 'ether3' }), (e) => e.code === 'CONFLIT_IP');
  routeur = fauxRouteur({ baux: [
    { address: '10.25.1.51', 'mac-address': 'F4:92:BF:00:00:01', status: 'bound' },
    { address: '10.25.1.52', 'mac-address': '24:5A:4C:00:00:02', status: 'bound' },
  ] });
  await assert.rejects(passage.ouvrir(routeur, {}), (e) => e.code === 'PLUSIEURS_ANTENNES');
  // Antenne deja enregistree sur le site : ignoree dans la detection
  p = await passage.ouvrir(routeur, { ipsConnues: ['10.25.1.52'] });
  assert.strictEqual(p.ip, '10.25.1.51');

  console.log('Test 10 : chaine complete pour un lien LiteBeam 5AC (emetteur puis recepteur)');
  const equipement = { id: 'e1', nom: 'Lien Pissy', modele: 'ubnt-litebeam-5ac', role: 'PTP_EMETTEUR', ipGestion: '172.16.25.2', lienCle: lien.cle, siteId: 's1' };
  antenne = await demarrerAntenne({ version: 'WA.v8.7.11.46972.220614.0420' });
  const viaFausseAntenne = { ...passage, ouvrir: async (c, o) => ({ ...(await passage.ouvrir(c, o)), portEcoute: antenne.port }) };
  routeur = fauxRouteur();
  const deps = { connexionRouteur: async () => routeur, passage: viaFausseAntenne };
  const e1 = await autoConfig.autoConfigurer({ equipement, site, lienSite: distant, cote: 'EMETTEUR', port: 'ether3' }, deps);
  assert.strictEqual(e1.ipFinale, '172.16.25.2');
  assert.strictEqual(e1.airos, 8);
  assert.strictEqual(e1.aVerifier.length, 1);
  assert.strictEqual(ubiquiti.parseCfg(antenne.etat.enregistre).get('radio.1.mode'), 'master');
  assert.strictEqual(marques(routeur).length, 0, 'routeur nettoye');
  assert.ok(routeur.ferme);
  antenne.server.close();

  // Recepteur : meme cle, meme mot de passe d'administration que l'emetteur
  antenne = await demarrerAntenne({ version: 'WA.v8.7.11' });
  routeur = fauxRouteur();
  const e2 = await autoConfig.autoConfigurer({ equipement: { ...equipement, adminMotDePasse: e1.motDePasse }, site, lienSite: distant, cote: 'RECEPTEUR', port: 'ether3' }, { connexionRouteur: async () => routeur, passage: viaFausseAntenne });
  const recu = ubiquiti.parseCfg(antenne.etat.enregistre);
  assert.strictEqual(recu.get('radio.1.mode'), 'managed');
  assert.strictEqual(recu.get('netconf.3.ip'), '172.16.25.3');
  assert.strictEqual(recu.get('wpasupplicant.profile.1.network.1.psk'), lien.cle);
  assert.strictEqual(e2.motDePasse, e1.motDePasse);
  antenne.server.close();

  console.log('Test 11 : echec -> routeur nettoye et verrou libere ; NanoStation deja configuree -> compte nafa');
  antenne = await demarrerAntenne({ login: 'nafa', motDePasse: 'Deja1234' });
  routeur = fauxRouteur();
  const ap = { id: 'e2', nom: 'Rue', modele: 'ubnt-nanostation-m2', role: 'AP_HOTSPOT', ipGestion: '10.25.1.4', siteId: 's1' };
  await assert.rejects(autoConfig.autoConfigurer({ equipement: ap, site, port: 'ether3' }, { connexionRouteur: async () => routeur, passage: viaFausseAntenne }), (e) => e.code === 'AUTH_ANTENNE');
  assert.strictEqual(marques(routeur).length, 0);
  const e3 = await autoConfig.autoConfigurer({ equipement: { ...ap, adminMotDePasse: 'Deja1234' }, site, port: 'ether3' }, { connexionRouteur: async () => fauxRouteur(), passage: viaFausseAntenne });
  assert.strictEqual(e3.ipFinale, '10.25.1.4');
  assert.strictEqual(e3.motDePasse, 'Deja1234');
  antenne.server.close();

  console.log('Test 12 : modeles non Ubiquiti refuses ; verification par ping depuis le routeur');
  await assert.rejects(autoConfig.autoConfigurer({ equipement: { ...ap, modele: 'tplink-cpe210' }, site }, deps), (e) => e.code === 'NON_AUTOMATIQUE');
  await assert.rejects(autoConfig.autoConfigurer({ equipement, site, lienSite: distant }, deps), (e) => e.code === 'COTE_REQUIS');
  assert.strictEqual((await autoConfig.verifier({ site, ip: '10.25.1.4' }, { connexionRouteur: async () => fauxRouteur() })).joignable, true);
  assert.strictEqual((await autoConfig.verifier({ site, ip: '10.25.1.9' }, { connexionRouteur: async () => fauxRouteur() })).joignable, false);

  console.log('Test 13 : OpenWrt point d\'acces -> toutes les radios ouvertes, DHCP coupe, invite d\'usine coupe');
  const radios = openwrt.lireRadios(UCI_USINE);
  assert.deepStrictEqual(radios.map((r) => [r.nom, r.bande, r.ifaces]), [['radio0', '2g', ['default_radio0', 'cfg043579']], ['radio1', '5g', []]]);
  let lot = openwrt.commandesUci(radios, { mode: 'AP_OUVERT', valeurs: { ssid: 'Maquis L\'Escale', ip: '10.25.1.5', masque: '255.255.255.0', passerelle: '10.25.1.1' } }).commandes;
  assert.ok(lot.includes("set wireless.default_radio0.ssid='Maquis L'\\''Escale'"), 'apostrophe echappee pour uci');
  assert.ok(lot.includes("set wireless.default_radio0.encryption='none'"));
  assert.ok(lot.includes("set wireless.cfg043579.disabled='1'"));
  assert.ok(lot.includes("set wireless.nafa_radio1=wifi-iface"), 'radio 5 GHz sans interface : creee');
  assert.ok(lot.includes("set wireless.nafa_radio1.ssid='Maquis L'\\''Escale'"));
  assert.ok(lot.includes("set dhcp.lan.ignore='1'"));
  assert.ok(lot.includes("set network.lan.ipaddr='10.25.1.5'"));
  assert.ok(lot.every((l) => !l.includes('\n')));

  console.log('Test 14 : OpenWrt lien -> radio 5 GHz seule, WPA2 + WDS, 2.4 GHz coupee ; valeurs dangereuses refusees');
  lot = openwrt.commandesUci(radios, { mode: 'STATION_LIEN', valeurs: { ...lien, ip: '172.16.25.3' } }).commandes;
  assert.ok(lot.includes("set wireless.nafa_radio1.mode='sta'"));
  assert.ok(lot.includes(`set wireless.nafa_radio1.key='${lien.cle}'`));
  assert.ok(lot.includes("set wireless.nafa_radio1.wds='1'"));
  assert.ok(lot.includes("set wireless.default_radio0.disabled='1'"));
  assert.ok(!lot.some((l) => l.startsWith('set wireless.radio0.disabled')), 'radio 2.4 non reactivee');
  assert.throws(() => openwrt.commandesUci(radios, { mode: 'AP_LIEN', valeurs: { ...lien, cle: "x'; reboot", ip: '172.16.25.2' } }), /Clé/);
  assert.throws(() => openwrt.commandesUci(radios, { mode: 'AP_OUVERT', valeurs: { ssid: 'a\nb', ip: '10.25.1.5', masque: '255.255.255.0', passerelle: '10.25.1.1' } }), /SSID/);
  assert.throws(() => openwrt.commandesUci([], { mode: 'AP_OUVERT', valeurs: { ssid: 'x', ip: '10.25.1.5', masque: '255.255.255.0', passerelle: '10.25.1.1' } }), /radio/);

  console.log('Test 15 : chaine complete Wavlink -> passage vers 192.168.10.1, uci batch, mot de passe root change');
  antenne = await demarrerOpenwrt();
  routeur = fauxRouteur();
  let ouvertAvec = null;
  const viaFausseOpenwrt = { ...passage, ouvrir: async (c, o) => { ouvertAvec = o; return { ...(await passage.ouvrir(c, o)), portEcoute: antenne.port }; } };
  const wav = { id: 'e3', nom: 'Cour', modele: 'wavlink-aerial', role: 'AP_HOTSPOT', ipGestion: '10.25.1.5', siteId: 's1' };
  const w = await autoConfig.autoConfigurer({ equipement: wav, site, port: 'ether3' }, { connexionRouteur: async () => routeur, passage: viaFausseOpenwrt });
  assert.strictEqual(ouvertAvec.ipUsine, '192.168.10.1');
  assert.strictEqual(ouvertAvec.detecterMac, null, 'pas de detection par MAC hors Ubiquiti');
  const tempW = routeur.journal.find(([ch]) => ch === '/ip/address/add')[1];
  assert.ok(tempW.includes('=address=192.168.10.249/32') && tempW.includes('=network=192.168.10.1'));
  assert.strictEqual(w.pilote, 'OpenWrt');
  assert.strictEqual(w.firmware, 'OpenWrt 19.07.7');
  assert.strictEqual(w.login, 'root');
  assert.strictEqual(antenne.etat.motDePasse, w.motDePasse);
  assert.ok(antenne.etat.lot.includes("set network.lan.ipaddr='10.25.1.5'"));
  assert.strictEqual(w.aVerifier.length, 1);
  await new Promise((ok) => setTimeout(ok, 50));
  assert.ok(antenne.etat.redemarree);
  assert.strictEqual(marques(routeur).length, 0, 'routeur nettoye');
  antenne.server.close();

  console.log('Test 16 : firmware sans uci -> refus sans rien ecrire ; NC-link sans IP d\'usine -> IP demandee');
  antenne = await demarrerOpenwrt({ openwrt: false });
  await assert.rejects(openwrt.configurer({ host: '127.0.0.1', port: antenne.port, login: 'root', motDePasse: 'admin', mode: 'AP_OUVERT', valeurs: { ssid: 'x', ip: '10.25.1.5', masque: '255.255.255.0', passerelle: '10.25.1.1' } }), (e) => e.code === 'FIRMWARE');
  assert.strictEqual(antenne.etat.lot, null);
  antenne.server.close();
  const nc = { id: 'e4', nom: 'Rue', modele: 'nclink-ap', role: 'AP_HOTSPOT', ipGestion: '10.25.1.6', siteId: 's1' };
  routeur = fauxRouteur();
  await assert.rejects(autoConfig.autoConfigurer({ equipement: nc, site, port: 'ether3' }, { connexionRouteur: async () => routeur }), (e) => e.code === 'IP_REQUISE');
  assert.strictEqual(marques(routeur).length, 0);
  // Grandstream : fiche seulement ; LiteAP : airOS automatique
  await assert.rejects(autoConfig.autoConfigurer({ equipement: { ...nc, modele: 'grandstream-gwn-exterieur' }, site }, deps), (e) => e.code === 'NON_AUTOMATIQUE');
  assert.ok(autoConfig.estAutoConfigurable(require('./src/config/equipementsCatalog').findModele('ubnt-liteap-ac')));

  console.log('\n--> TOUS LES TESTS DE CONFIGURATION AUTOMATIQUE ONT REUSSI');
}

run().then(() => process.exit(0)).catch((err) => { console.error('ECHEC :', err); process.exit(1); });
