#!/usr/bin/env node
/**
 * Suite de Validation E2E Multi-Routeurs sur 3 vrais MikroTik CHR (RouterOS v7 / KVM + WireGuard)
 *
 * Vérifie en conditions réelles :
 *  1. Les 3 tunnels WireGuard simultanés (10.99.X.2, 10.99.Y.2, 10.99.Z.2) et le check-in automatique
 *  2. L'accès simultané à l'API RouterOS (:8728) via POST /sites/:id/test-connexion
 *  3. L'état interne réel de chaque MikroTik (serveur Hotspot, profils Mikhmon, Walled Garden SiraPay, login.html)
 *  4. L'achat d'un ticket confirmé par SiraPay -> création automatique de l'utilisateur Hotspot dans RouterOS sur CHR-1
 *     (et absence totale de fuite sur CHR-3)
 *  5. Le roaming inter-stations (CHR-1 -> CHR-2, même propriétaire) et le rejet inter-propriétaires (CHR-3)
 */

const fs = require('fs');
const path = require('path');
const assert = require('assert');
const crypto = require('crypto');

const ROOT_DIR = path.resolve(__dirname, '..');
const BACKEND_DIR = path.join(ROOT_DIR, 'backend');
const STATE_DIR = path.join(__dirname, '.state');
const LAB_STATE_FILE = path.join(STATE_DIR, 'routers.json');

require(path.join(BACKEND_DIR, 'node_modules/dotenv')).config({ path: path.join(BACKEND_DIR, '.env') });
const jwt = require(path.join(BACKEND_DIR, 'node_modules/jsonwebtoken'));
const { RouterOSAPI } = require(path.join(BACKEND_DIR, 'node_modules/node-routeros'));

const prisma = require(path.join(BACKEND_DIR, 'src/config/database'));
const paiementService = require(path.join(BACKEND_DIR, 'src/services/paiementService'));
const radiusService = require(path.join(BACKEND_DIR, 'src/services/radiusService'));

const BACKEND_PORT = parseInt(process.env.PORT, 10) || 3000;
const BACKEND_URL = `http://127.0.0.1:${BACKEND_PORT}`;

function sleep(ms) {
  return new Promise((r) => setTimeout(r, ms));
}

async function queryRouterOs(site, fn) {
  const conn = new RouterOSAPI({
    host: site.mikrotikHost,
    port: site.mikrotikPort || 8728,
    user: site.mikrotikUser || 'nafa_api',
    password: site.mikrotikPassword || '',
    timeout: 6,
  });
  await conn.connect();
  try {
    return await fn(conn);
  } finally {
    await conn.close().catch(() => {});
  }
}

async function run() {
  if (!fs.existsSync(LAB_STATE_FILE)) {
    throw new Error('Le lab n\'est pas démarré. Exécutez d\'abord : ./lab/lab.sh up');
  }

  const saved = JSON.parse(fs.readFileSync(LAB_STATE_FILE, 'utf8'));
  assert.strictEqual(saved.length, 3, '3 routeurs CHR attendus dans le lab');

  const admin = await prisma.user.findUnique({ where: { email: 'admin@nafawifi.com' } });
  assert.ok(admin, 'Compte admin@nafawifi.com requis');
  const adminToken = jwt.sign(
    { userId: admin.id, id: admin.id, email: admin.email, role: admin.role },
    process.env.JWT_SECRET || 'secret',
    { expiresIn: '1h' },
  );

  console.log('\n=== [1/5] Vérification du Check-in Webhook & Statut ACTIF des 3 stations ===');
  const sites = [];
  for (const item of saved) {
    const s = await prisma.site.findUnique({
      where: { id: item.siteId },
      include: { profils: true },
    });
    assert.ok(s, `Site introuvable en base: ${item.siteNom}`);
    assert.strictEqual(s.statut, 'ACTIF', `Le site ${s.nom} devrait être ACTIF via nafa-checkin (actuel: ${s.statut})`);
    assert.ok(s.routerosVersion && s.routerosVersion.startsWith('7.'), `Version RouterOS 7 attendue sur ${s.nom}, reçu: ${s.routerosVersion}`);
    console.log(`  OK  ${s.nom} -> statut=${s.statut}, tunnel=${s.mikrotikHost}, RouterOS=${s.routerosVersion} (${s.routerBoard})`);
    sites.push(s);
  }

  console.log('\n=== [2/5] Test de connexion API RouterOS (:8728) simultané sur les 3 tunnels WireGuard ===');
  const pings = await Promise.all(
    sites.map(async (s) => {
      const res = await fetch(`${BACKEND_URL}/sites/${s.id}/test-connexion`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${adminToken}` },
      });
      return { site: s.nom, ip: s.mikrotikHost, data: await res.json() };
    }),
  );

  for (const p of pings) {
    assert.strictEqual(p.data.online, true, `Échec API 8728 sur ${p.site} (${p.ip}): ${p.data.error || 'offline'}`);
    console.log(`  OK  ${p.site} (${p.ip}:8728) -> identity="${p.data.identity}", uptime=${p.data.uptime}`);
  }

  console.log('\n=== [3/5] Inspection interne RouterOS v7 (Hotspot, Profils, Walled Garden SiraPay, login.html) ===');
  for (const s of sites) {
    const details = await queryRouterOs(s, async (conn) => {
      const hotspots = await conn.write('/ip/hotspot/print');
      const profiles = await conn.write('/ip/hotspot/user/profile/print');
      const wgPeers = await conn.write('/interface/wireguard/peers/print');
      const walledGarden = await conn.write('/ip/hotspot/walled-garden/print');
      const files = await conn.write('/file/print', ['?name=hotspot/login.html']);
      return { hotspots, profiles, wgPeers, walledGarden, files };
    });

    assert.ok(details.hotspots.some((h) => h.name === 'nafa-hotspot'), `nafa-hotspot absent sur ${s.nom}`);
    assert.ok(details.profiles.some((pr) => pr.name === 'pass-1-heure'), `Profil pass-1-heure absent sur ${s.nom}`);
    assert.ok(details.profiles.some((pr) => pr.name === 'famille'), `Profil famille absent sur ${s.nom}`);
    assert.ok(
      details.walledGarden.some((w) => w['dst-host'] === '*.sirapay.cloud'),
      `Règle Walled Garden *.sirapay.cloud absente sur ${s.nom}`,
    );
    assert.ok(details.files.length === 1, `Fichier hotspot/login.html absent sur ${s.nom}`);
    console.log(`  OK  ${s.nom} -> nafa-hotspot actif, ${details.profiles.length} profils, *.sirapay.cloud autorisé, login.html présent`);
  }

  console.log('\n=== [4/5] Simulation achat SiraPay sur Station 1 -> Synchro automatique vers MikroTik CHR-1 ===');
  const [site1, site2, site3] = sites;
  const profil1h = site1.profils.find((p) => p.duree === 60) || site1.profils[0];

  // Générer un petit lot de 3 tickets en ligne sur Station 1
  const genRes = await fetch(`${BACKEND_URL}/tickets/generer-lot`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${adminToken}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      siteId: site1.id,
      profilId: profil1h.id,
      quantite: 3,
      canalVente: 'EN_LIGNE',
      estImprime: false,
      modeleFacturation: 'COMMISSION_VENTE',
    }),
  });
  const genData = await genRes.json();
  assert.strictEqual(genData.success, true, 'Échec génération lot de tickets sur Station 1');

  // Réserver un ticket et simuler un paiement SiraPay confirmé
  const dispoTicket = await prisma.ticket.findFirst({
    where: { siteId: site1.id, profilId: profil1h.id, statut: 'DISPONIBLE', estImprime: false, canalVente: 'EN_LIGNE' },
  });
  assert.ok(dispoTicket, 'Aucun ticket DISPONIBLE trouvé sur Station 1');

  await prisma.ticket.update({ where: { id: dispoTicket.id }, data: { statut: 'RESERVE' } });
  const fakeSirapayId = `pay_lab_${crypto.randomBytes(8).toString('hex')}`;
  const paiement = await prisma.paiement.create({
    data: {
      jeton: crypto.randomBytes(24).toString('hex'),
      reference: `NAFA-LAB-${Date.now()}`,
      siteId: site1.id,
      profilId: profil1h.id,
      ticketId: dispoTicket.id,
      montant: profil1h.prix,
      operateur: 'SIRAPAY',
      sirapayId: fakeSirapayId,
      mode: 'test',
      clientMac: 'AA:BB:CC:11:22:33',
      expiresAt: new Date(Date.now() + 30 * 60 * 1000),
    },
  });

  const confirmed = await paiementService.appliquerPaiementSirapay(
    paiement,
    {
      id: fakeSirapayId,
      statut: 'confirme',
      montant: profil1h.prix,
      frais: 5,
      montant_total: profil1h.prix + 5,
      montant_net: profil1h.prix,
      reseau: 'orange',
      mode: 'test',
    },
    'paiement.confirme',
  );
  assert.ok(confirmed && confirmed.ticket, 'Le paiement SiraPay aurait dû livrer un ticket');
  const codeLivre = confirmed.ticket.code;

  // Laisser 800 ms à l'appel asynchrone mikrotikService.addHotspotUser sur 10.99.X.2:8728
  await sleep(1000);

  const usersOnChr1 = await queryRouterOs(site1, (conn) =>
    conn.write('/ip/hotspot/user/print', [`?name=${codeLivre}`]),
  );
  const usersOnChr3 = await queryRouterOs(site3, (conn) =>
    conn.write('/ip/hotspot/user/print', [`?name=${codeLivre}`]),
  );

  assert.strictEqual(usersOnChr1.length, 1, `L'utilisateur Hotspot ${codeLivre} devrait exister sur ${site1.nom}`);
  assert.strictEqual(usersOnChr3.length, 0, `L'utilisateur Hotspot ${codeLivre} NE DOIT PAS exister sur ${site3.nom}`);
  console.log(`  OK  Ticket ${codeLivre} poussé en direct sur ${site1.nom} (profil="${usersOnChr1[0].profile}", comment="${usersOnChr1[0].comment}")`);
  console.log(`  OK  Isolation vérifiée : ${codeLivre} absent du routeur concurrent ${site3.nom}`);

  console.log('\n=== [5/5] Roaming Multi-Stations (CHR-1 <-> CHR-2) & Isolation Concurrent (CHR-3) ===');
  const clientMac = 'AA:BB:CC:11:22:33';

  // Connexion initiale sur Station 1 (10.99.X.2)
  const auth1 = await radiusService.authorize({
    code: codeLivre,
    srcIp: site1.mikrotikHost,
    nasIp: site1.mikrotikHost,
    mac: clientMac,
  });
  assert.strictEqual(auth1.accepted, true, `Devrait accepter sur Station 1: ${auth1.reason}`);
  await radiusService.processAccounting({
    status: 'Start',
    sessionId: `sess-chr1-${Date.now()}`,
    code: codeLivre,
    srcIp: site1.mikrotikHost,
    nasIp: site1.mikrotikHost,
    mac: clientMac,
    framedIp: '10.10.1.55',
  });
  console.log(`  OK  Connexion initiale acceptée sur ${site1.nom} (${site1.mikrotikHost}) -> débit ${auth1.rateLimit}`);

  // Tentative simultanée d'un 2e appareil avec le même code -> rejet anti-partage
  const fraud = await radiusService.authorize({
    code: codeLivre,
    srcIp: site1.mikrotikHost,
    nasIp: site1.mikrotikHost,
    mac: 'FF:EE:DD:99:88:77',
  });
  assert.strictEqual(fraud.accepted, false, 'Un 2e appareil simultané aurait dû être rejeté');
  console.log(`  OK  Anti-fraude multi-appareils : 2e MAC rejetée ("${fraud.reason}")`);

  // Déplacement (roaming) du même client vers Station 2 du MÊME propriétaire (10.99.Y.2)
  const roam2 = await radiusService.authorize({
    code: codeLivre,
    srcIp: site2.mikrotikHost,
    nasIp: site2.mikrotikHost,
    mac: clientMac,
  });
  assert.strictEqual(roam2.accepted, true, `Le roaming vers Station 2 du même propriétaire devrait réussir: ${roam2.reason}`);
  console.log(`  OK  Roaming inter-stations réussi vers ${site2.nom} (${site2.mikrotikHost}) !`);

  // Tentative d'utilisation sur Station 3 d'un AUTRE propriétaire (10.99.Z.2)
  const crossOwner = await radiusService.authorize({
    code: codeLivre,
    srcIp: site3.mikrotikHost,
    nasIp: site3.mikrotikHost,
    mac: clientMac,
  });
  assert.strictEqual(crossOwner.accepted, false, 'Un ticket ne doit jamais fonctionner chez un autre propriétaire');
  console.log(`  OK  Cloisonnement multi-propriétaires : rejeté sur ${site3.nom} ("${crossOwner.reason}")`);

  console.log('\n====================================================================');
  console.log(' TOUS LES TESTS MULTI-ROUTEURS MIKROTIK CHR (5/5) SONT VALIDÉS À 100%');
  console.log('====================================================================\n');
}

run()
  .catch((err) => {
    console.error('\n[ÉCHEC TEST MULTI-MIKROTIK]', err);
    process.exitCode = 1;
  })
  .finally(async () => {
    await prisma.$disconnect().catch(() => {});
  });
