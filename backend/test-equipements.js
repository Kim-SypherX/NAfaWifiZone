const assert = require('assert');
const svc = require('./src/services/equipementService');
const { CATALOGUE } = require('./src/config/equipementsCatalog');

/**
 * Tests de l'auto-configuration des antennes (adressage, scripts, fiches).
 */
const site = { id: 's1', nom: 'Zone Gounghin', subnetOctet: 25 };
const distant = { id: 's2', nom: 'Zone Pissy', subnetOctet: 26 };

console.log('--- Tests auto-configuration des antennes ---');

console.log('Test 1 : IP de gestion des AP dans la plage reservee, sans doublon');
const existants = [];
for (let i = 0; i < 8; i++) {
  const { ipGestion } = svc.allocateIp(site, existants, 'AP_HOTSPOT');
  existants.push({ role: 'AP_HOTSPOT', ipGestion });
}
assert.deepStrictEqual(existants.map((e) => e.ipGestion), ['10.25.1.2', '10.25.1.3', '10.25.1.4', '10.25.1.5', '10.25.1.6', '10.25.1.7', '10.25.1.8', '10.25.1.9']);
assert.throws(() => svc.allocateIp(site, existants, 'AP_HOTSPOT'), /8 equipements/);

console.log('Test 2 : chaque lien radio a son propre sous-reseau /29');
const l0 = svc.allocateIp(site, [], 'PTP_EMETTEUR');
const l1 = svc.allocateIp(site, [{ role: 'PTP_EMETTEUR', ipGestion: l0.ipGestion }], 'PTP_EMETTEUR');
assert.strictEqual(l0.ipGestion, '172.16.25.2');
assert.strictEqual(l1.ipGestion, '172.16.25.10');

console.log('Test 3 : point d\'acces MikroTik -> script CAP pointant vers le routeur');
let cfg = svc.buildConfiguration({ equipement: { nom: 'Terrasse', modele: 'mikrotik-cap-lite', role: 'AP_HOTSPOT', ipGestion: '10.25.1.2' }, site });
assert.strictEqual(cfg.methode, 'AUTO_CAPSMAN');
assert.match(cfg.scripts[0].contenu, /caps-man-addresses=10\.25\.1\.1/);
assert.match(cfg.scripts[0].contenu, /address=10\.25\.1\.2\/24/);

console.log('Test 4 : NanoStation M2 -> fiche avec airMAX desactive et SSID du site');
cfg = svc.buildConfiguration({ equipement: { nom: 'Rue', modele: 'ubnt-nanostation-m2', role: 'AP_HOTSPOT', ipGestion: '10.25.1.3' }, site });
const texte = JSON.stringify(cfg.sections);
assert.match(texte, /DESACTIVER airMAX/);
assert.match(texte, /Zone Gounghin/);
assert.match(texte, /10\.25\.1\.3/);
assert.strictEqual(cfg.scripts.length, 0);

console.log('Test 5 : lien LHG -> 3 scripts (routeur, emetteur, recepteur) meme cle');
const cle = svc.generateLinkKey();
cfg = svc.buildConfiguration({ equipement: { nom: 'Lien Pissy', modele: 'mikrotik-lhg5', role: 'PTP_EMETTEUR', ipGestion: '172.16.25.2', lienCle: cle }, site, lienSite: distant, port: 'ether5' });
assert.strictEqual(cfg.scripts.length, 3);
assert.match(cfg.scripts[0].contenu, /interface=ether5/);
assert.match(cfg.scripts[1].contenu, /mode=bridge /);
assert.match(cfg.scripts[2].contenu, /mode=station-bridge/);
assert.ok(cfg.scripts[1].contenu.includes(cle) && cfg.scripts[2].contenu.includes(cle));
assert.match(cfg.scripts[2].contenu, /address=172\.16\.25\.3\/29/);

console.log('Test 6 : port injecte refuse (liste blanche)');
cfg = svc.buildConfiguration({ equipement: { nom: 'L', modele: 'tplink-cpe510', role: 'PTP_EMETTEUR', ipGestion: '172.16.25.2', lienCle: cle }, site, lienSite: distant, port: 'ether4; /system reset-configuration' });
assert.ok(!cfg.scripts[0].contenu.includes('reset-configuration'));
assert.strictEqual(cfg.sections.length, 4);

console.log('Test 6b : LiteBeam M5 (airOS 6) et 5AC (airOS 8) ont chacun leurs ecrans');
cfg = svc.buildConfiguration({ equipement: { nom: 'L', modele: 'ubnt-litebeam-m5', role: 'PTP_EMETTEUR', ipGestion: '172.16.25.2', lienCle: cle }, site, lienSite: distant });
let fiche = JSON.stringify(cfg.sections);
assert.match(fiche, /WDS active/);
assert.doesNotMatch(fiche, /PtP Mode/);
cfg = svc.buildConfiguration({ equipement: { nom: 'L', modele: 'ubnt-litebeam-5ac', role: 'PTP_EMETTEUR', ipGestion: '172.16.25.2', lienCle: cle }, site, lienSite: distant });
fiche = JSON.stringify(cfg.sections);
assert.match(fiche, /PtP Mode/);
assert.match(fiche, /Burkina Faso/);
assert.match(fiche, /https:\/\/192\.168\.1\.20/);
assert.doesNotMatch(fiche, /WDS active|Onglet Ubiquiti/);
assert.ok(fiche.includes(cle));

console.log('Test 7 : tous les modeles du catalogue produisent une configuration');
CATALOGUE.filter((m) => m.type !== 'ROUTEUR').forEach((m) => {
  const role = m.type === 'PTP' ? 'PTP_EMETTEUR' : 'AP_HOTSPOT';
  const ip = role === 'PTP_EMETTEUR' ? '172.16.25.2' : '10.25.1.2';
  const c = svc.buildConfiguration({ equipement: { nom: m.modele, modele: m.cle, role, ipGestion: ip, lienCle: cle }, site, lienSite: distant });
  assert.ok(c.sections.length > 0, m.cle);
});

console.log('\n--> TOUS LES TESTS EQUIPEMENTS ONT REUSSI');
