const assert = require('assert');
const radiusService = require('./src/services/radiusService');

/**
 * Suite de tests unitaires pour le moteur de roaming et de décision RADIUS.
 * Utilise un mock en mémoire de Prisma pour valider tous les scénarios
 * sans dépendance à la base de données MySQL.
 */

const FIXED_NOW_MS = new Date('2026-10-11T12:00:00Z').getTime();

async function runTests() {
  console.log('--- Demarrage des tests unitaires RADIUS Nafa ---');

  // Donnees de test
  const ownerAlpha = 'proprio-alpha';
  const ownerBeta = 'proprio-beta';

  // Site 1 : Secteur 10 (IP tunnel 10.99.10.2, subnetOctet 10), proprietaire Alpha
  const siteSecteur10 = {
    id: 'site-sec-10',
    nom: 'Station Secteur 10',
    subnetOctet: 10,
    statut: 'ACTIF',
    proprietaireId: ownerAlpha,
  };

  // Site 2 : Secteur 25 (IP tunnel 10.99.25.2, subnetOctet 25), proprietaire Alpha
  const siteSecteur25 = {
    id: 'site-sec-25',
    nom: 'Station Secteur 25',
    subnetOctet: 25,
    statut: 'ACTIF',
    proprietaireId: ownerAlpha,
  };

  // Site 3 : Secteur 40 (IP tunnel 10.99.40.2, subnetOctet 40), proprietaire Beta (concurrent)
  const siteSecteur40 = {
    id: 'site-sec-40',
    nom: 'Station Secteur 40 (Concurrent)',
    subnetOctet: 40,
    statut: 'ACTIF',
    proprietaireId: ownerBeta,
  };

  const profil1h = {
    id: 'prof-1h',
    nom: 'Pass 1 Heure',
    duree: 60, // 60 minutes
    debit: '3M/3M',
    prix: 100,
  };

  // Etat simulé en mémoire
  const dbState = {
    sites: [siteSecteur10, siteSecteur25, siteSecteur40],
    tickets: [
      {
        id: 't-dispo',
        code: '111111',
        statut: 'DISPONIBLE',
        siteId: siteSecteur10.id,
        profilId: profil1h.id,
        profil: profil1h,
        site: siteSecteur10,
        usedAt: null,
        expiresAt: null,
      },
      {
        id: 't-vendu-sec10',
        code: '222222',
        statut: 'VENDU',
        siteId: siteSecteur10.id,
        profilId: profil1h.id,
        profil: profil1h,
        site: siteSecteur10,
        usedAt: null,
        expiresAt: null,
      },
      {
        id: 't-expire',
        code: '333333',
        statut: 'ACTIF',
        siteId: siteSecteur10.id,
        profilId: profil1h.id,
        profil: profil1h,
        site: siteSecteur10,
        usedAt: new Date(FIXED_NOW_MS - 7200000),
        expiresAt: new Date(FIXED_NOW_MS - 3600000), // Expiré il y a 1h
      },
    ],
    sessions: [],
  };

  // Mock DB Prisma
  const mockDb = {
    site: {
      findUnique: async ({ where }) => {
        if (where.subnetOctet !== undefined) {
          return dbState.sites.find((s) => s.subnetOctet === where.subnetOctet) || null;
        }
        if (where.id) {
          return dbState.sites.find((s) => s.id === where.id) || null;
        }
        return null;
      },
    },
    ticket: {
      findUnique: async ({ where }) => {
        const found = dbState.tickets.find((t) => t.code === where.code || t.id === where.id);
        if (!found) return null;
        return JSON.parse(JSON.stringify(found));
      },
      updateMany: async ({ where, data }) => {
        let count = 0;
        dbState.tickets.forEach((t) => {
          if (t.id === where.id) {
            Object.assign(t, data);
            count++;
          }
        });
        return { count };
      },
      update: async ({ where, data }) => {
        const t = dbState.tickets.find((item) => item.id === where.id);
        if (t) Object.assign(t, data);
        return t;
      },
    },
    radiusSession: {
      findMany: async ({ where }) => {
        return dbState.sessions.filter((s) => {
          if (where.code && s.code !== where.code) return false;
          if (where.stoppedAt === null && s.stoppedAt !== null) return false;
          return true;
        });
      },
      updateMany: async ({ where, data }) => {
        let count = 0;
        dbState.sessions.forEach((s) => {
          if (where.id && where.id.in && where.id.in.includes(s.id)) {
            Object.assign(s, data);
            count++;
          } else if (where.nasIp && s.nasIp === where.nasIp) {
            Object.assign(s, data);
            count++;
          }
        });
        return { count };
      },
      upsert: async ({ where, create, update }) => {
        const idx = dbState.sessions.findIndex(
          (s) => s.sessionId === where.sessionId_nasIp.sessionId && s.nasIp === where.sessionId_nasIp.nasIp
        );
        if (idx >= 0) {
          Object.assign(dbState.sessions[idx], update);
          return dbState.sessions[idx];
        }
        const created = { id: `sess-${FIXED_NOW_MS}-${Math.random()}`, ...create };
        dbState.sessions.push(created);
        return created;
      },
    },
  };

  const now = new Date('2026-10-11T12:00:00Z');

  // Test 1: Rejet si ticket inexistant
  console.log('Test 1: Rejet ticket inexistant');
  const res1 = await radiusService.authorize(
    { code: '999999', srcIp: '10.99.10.2' },
    mockDb,
    now
  );
  assert.strictEqual(res1.accepted, false);
  assert.strictEqual(res1.reason, 'Ticket inconnu.');

  // Test 2: Rejet si ticket DISPONIBLE (non vendu, stock non paye)
  console.log('Test 2: Rejet ticket non vendu (DISPONIBLE)');
  const res2 = await radiusService.authorize(
    { code: '111111', srcIp: '10.99.10.2' },
    mockDb,
    now
  );
  assert.strictEqual(res2.accepted, false);
  assert.strictEqual(res2.reason, 'Ticket non active : il doit etre achete.');

  // Test 3: Rejet si ticket expire
  console.log('Test 3: Rejet ticket expire');
  const res3 = await radiusService.authorize(
    { code: '333333', srcIp: '10.99.10.2' },
    mockDb,
    now
  );
  assert.strictEqual(res3.accepted, false);
  assert.strictEqual(res3.reason, 'Ticket expire.');

  // Test 4: Rejet si roaming sur station d\'un autre proprietaire (Beta)
  console.log('Test 4: Rejet inter-proprietaires (Secteur 10 -> Secteur 40 concurrent)');
  const res4 = await radiusService.authorize(
    { code: '222222', srcIp: '10.99.40.2' },
    mockDb,
    now
  );
  assert.strictEqual(res4.accepted, false);
  assert.strictEqual(res4.reason, 'Ticket non valable sur cette station.');

  // Test 5: SUCCÈS ROAMING! Ticket achete au Secteur 10 presente au Secteur 25 (meme proprietaire Alpha)
  console.log('Test 5: Roaming reussi entre Secteur 10 et Secteur 25 (meme proprietaire)');
  const res5 = await radiusService.authorize(
    { code: '222222', srcIp: '10.99.25.2', mac: 'AA:BB:CC:DD:EE:01' },
    mockDb,
    now
  );
  assert.strictEqual(res5.accepted, true);
  assert.strictEqual(res5.rateLimit, '3M/3M');
  assert.strictEqual(res5.sessionTimeout, 3600); // 60 minutes = 3600 secondes
  assert.strictEqual(res5.code, '222222');

  // Verification de l'activation en base simulée
  const updatedT2 = dbState.tickets.find((t) => t.code === '222222');
  assert.strictEqual(updatedT2.statut, 'ACTIF');
  assert.strictEqual(updatedT2.usedSiteId, siteSecteur25.id);
  assert.strictEqual(updatedT2.clientMac, 'AA:BB:CC:DD:EE:01');
  assert.ok(updatedT2.usedAt);
  assert.ok(updatedT2.expiresAt);

  // Test 6: Accounting Start pour l'appareil 1 sur Secteur 25
  console.log('Test 6: Accounting Start sur Secteur 25');
  const acctStart = await radiusService.processAccounting(
    {
      status: 'Start',
      sessionId: 'sess-001',
      code: '222222',
      srcIp: '10.99.25.2',
      mac: 'AA:BB:CC:DD:EE:01',
      framedIp: '10.25.1.15',
    },
    mockDb,
    now
  );
  assert.strictEqual(acctStart.recorded, true);
  assert.strictEqual(dbState.sessions.length, 1);
  assert.strictEqual(dbState.sessions[0].stoppedAt, null);

  // Test 7: Blocage d'un deuxieme appareil simultane (fraude / pret de ticket)
  console.log('Test 7: Rejet appareil simultane concurrent (autre MAC)');
  const res7 = await radiusService.authorize(
    { code: '222222', srcIp: '10.99.10.2', mac: '99:88:77:66:55:44' },
    mockDb,
    now
  );
  assert.strictEqual(res7.accepted, false);
  assert.strictEqual(res7.reason, 'Ticket deja utilise sur un autre appareil.');

  // Test 8: Reconnexion du MEME appareil apres deplacement au Secteur 10
  console.log('Test 8: Deplacement du meme appareil vers Secteur 10 (fermeture ancienne session, autorisation OK)');
  const res8 = await radiusService.authorize(
    { code: '222222', srcIp: '10.99.10.2', mac: 'AA:BB:CC:DD:EE:01' },
    mockDb,
    new Date(now.getTime() + 600000) // 10 minutes plus tard
  );
  assert.strictEqual(res8.accepted, true);
  assert.strictEqual(res8.sessionTimeout, 3000); // 3600 - 600 = 3000s restantes
  // L'ancienne session sur Secteur 25 a ete fermee avec cause Roaming
  assert.strictEqual(dbState.sessions[0].terminateCause, 'Roaming');

  // Test 9: Accounting Stop final
  console.log('Test 9: Accounting Stop final avec octets consommes');
  const acctStop = await radiusService.processAccounting(
    {
      status: 'Stop',
      sessionId: 'sess-002',
      code: '222222',
      srcIp: '10.99.10.2',
      mac: 'AA:BB:CC:DD:EE:01',
      sessionTime: 600,
      inOctets: 10485760, // 10 Mo
      outOctets: 52428800, // 50 Mo
      cause: 'User-Request',
    },
    mockDb,
    new Date(now.getTime() + 1200000)
  );
  assert.strictEqual(acctStop.recorded, true);

  console.log('\n--> TOUS LES TESTS UNITAIRES RADIUS ONT REUSSI SANS ERREUR !');
}

runTests().catch((err) => {
  console.error('Echec des tests unitaires RADIUS :', err);
  process.exit(1);
});
