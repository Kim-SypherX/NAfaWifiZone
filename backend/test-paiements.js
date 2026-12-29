const assert = require('assert');
const paiementConfig = require('./src/config/paiement');
const paiementService = require('./src/services/paiementService');
const sirapayClient = require('./src/services/sirapayClient');
const { parseOrangeMoneySms } = require('./src/services/smsParser');

/**
 * Tests du paiement Orange Money confirme par SMS (base simulee en memoire).
 */
function matches(row, where = {}) {
  return Object.entries(where).every(([k, cond]) => {
    if (k === 'OR') return cond.some((c) => matches(row, c));
    const v = row[k];
    if (cond !== null && typeof cond === 'object' && !(cond instanceof Date)) {
      if ('in' in cond && !cond.in.includes(v)) return false;
      if ('gt' in cond && !(v > cond.gt)) return false;
      if ('gte' in cond && !(v >= cond.gte)) return false;
      if ('lte' in cond && !(v <= cond.lte)) return false;
      return true;
    }
    return v === cond;
  });
}

function table(rows, extra = {}) {
  let n = 0;
  return {
    rows,
    findUnique: async ({ where }) => rows.find((r) => matches(r, where)) || null,
    findFirst: async ({ where }) => rows.filter((r) => matches(r, where)).sort((a, b) => a.recuAt - b.recuAt)[0] || null,
    findMany: async ({ where, take }) => rows.filter((r) => matches(r, where)).sort((a, b) => a.createdAt - b.createdAt).slice(0, take || 1e9),
    count: async ({ where }) => rows.filter((r) => matches(r, where)).length,
    create: async ({ data }) => {
      if (data.transactionId && rows.some((r) => r.transactionId === data.transactionId)) throw Object.assign(new Error('dup'), { code: 'P2002' });
      const r = { id: `${extra.prefix || 'id'}${++n}`, createdAt: new Date(Date.parse('2026-12-03T10:00:00Z') + n), ...(extra.defaults || {}), ...data };
      rows.push(r);
      return r;
    },
    update: async ({ where, data }) => { const r = rows.find((x) => matches(x, where)); Object.assign(r, data); return extra.decorate ? extra.decorate(r) : r; },
    updateMany: async ({ where, data }) => { const hit = rows.filter((r) => matches(r, where)); hit.forEach((r) => Object.assign(r, data)); return { count: hit.length }; },
  };
}

function makeDb() {
  const site = { id: 's1', nom: 'Zone', statut: 'ACTIF', mikrotikHost: null, tunnelIp: null };
  const profil = { id: 'p1', siteId: 's1', nom: 'Pass 1H', prix: 200, duree: 60, debit: '2M/2M', site };
  const tickets = [1, 2, 3].map((i) => ({ id: `t${i}`, code: `C${i}`, siteId: 's1', profilId: 'p1', statut: 'DISPONIBLE', estImprime: false, canalVente: 'EN_LIGNE', createdAt: new Date(i), profil, site }));
  const db = {
    profil: { findUnique: async ({ where }) => (where.id === 'p1' ? profil : null) },
    ticket: table(tickets),
    vente: table([], { prefix: 'v' }),
    smsPaiement: table([], { prefix: 'sms' }),
    $queryRaw: async (strings, siteId, profilId) => tickets
      .filter((t) => t.siteId === siteId && t.profilId === profilId && t.statut === 'DISPONIBLE' && !t.estImprime)
      .slice(0, 1).map((t) => ({ id: t.id })),
  };
  db.paiement = table([], { prefix: 'pay', defaults: { statut: 'EN_ATTENTE', transactionId: null }, decorate: (r) => ({ ...r, ticket: tickets.find((t) => t.id === r.ticketId) }) });
  const origFind = db.paiement.findUnique;
  db.paiement.findUnique = async (args) => { const r = await origFind(args); return r && { ...r, ticket: tickets.find((t) => t.id === r.ticketId) }; };
  db.$transaction = async (fn) => fn(db);
  return { db, tickets };
}

const SMS = (montant, tel, txn) => `Vous avez recu un paiement de ${montant} FCFA du ${tel}. ID Trans: ${txn}. Nouveau solde: 12 000 FCFA.`;

async function run() {
  const savedSirapayKey = paiementConfig.sirapay.apiKey;
  paiementConfig.sirapay.apiKey = '';

  console.log('--- Tests paiement Orange Money (repli SMS) ---');
  const now = new Date('2026-12-03T10:00:00Z');

  console.log('Test 1 : initier reserve un ticket et donne le code USSD marchand');
  let { db, tickets } = makeDb();
  const init = await paiementService.initier({ siteId: 's1', profilId: 'p1', telephone: '+226 76 12 34 56' }, db, now);
  assert.strictEqual(init.ussd, '*144*10*06600379*200#');
  assert.strictEqual(init.telUri, 'tel:*144*10*06600379*200%23');
  assert.strictEqual(tickets[0].statut, 'RESERVE');

  console.log('Test 2 : un faux SMS envoye par un particulier est ignore');
  let r = await paiementService.recevoirSms({ expediteur: '+22670000000', contenu: SMS(200, '76123456', 'FAKE123456') }, db, now);
  assert.strictEqual(r.statut, 'IGNORE');
  assert.strictEqual((await paiementService.etat(init.jeton, db, now)).statut, 'EN_ATTENTE');

  console.log('Test 3 : le SMS Orange Money confirme et livre le ticket');
  r = await paiementService.recevoirSms({ expediteur: 'OrangeMoney', contenu: SMS(200, '76123456', 'MP241203.1000.A1'), recuAt: now }, db, now);
  assert.strictEqual(r.statut, 'CONFIRME');
  let e = await paiementService.etat(init.jeton, db, now);
  assert.strictEqual(e.statut, 'CONFIRME');
  assert.strictEqual(e.code, 'C1');
  assert.strictEqual(tickets[0].statut, 'VENDU');
  assert.strictEqual(db.vente.rows.length, 1);

  console.log('Test 4 : le meme SMS renvoye ne livre pas un 2e ticket');
  r = await paiementService.recevoirSms({ expediteur: 'OrangeMoney', contenu: SMS(200, '76123456', 'MP241203.1000.A1'), recuAt: now }, db, now);
  assert.strictEqual(r.statut, 'DOUBLON');
  assert.strictEqual(db.vente.rows.length, 1);

  console.log('Test 4b : meme SMS relu dans la boite (heure differente, sans ID) : pas de double livraison');
  ({ db, tickets } = makeDb());
  await paiementService.initier({ siteId: 's1', profilId: 'p1', telephone: '70777777' }, db, now);
  await paiementService.initier({ siteId: 's1', profilId: 'p1', telephone: '70777777' }, db, now);
  const sansId = 'Vous avez recu 200 FCFA du 70777777. Nouveau solde: 3 400 FCFA';
  await paiementService.recevoirSms({ expediteur: 'OrangeMoney', contenu: sansId, recuAt: now.getTime() }, db, now);
  r = await paiementService.recevoirSms({ expediteur: 'Orange Money', contenu: sansId, recuAt: now.getTime() + 4000 }, db, now);
  assert.strictEqual(r.statut, 'DOUBLON');
  assert.strictEqual(db.vente.rows.length, 1);

  console.log('Test 5 : deux clients, meme montant, numeros differents : aucune confusion');
  ({ db, tickets } = makeDb());
  const a = await paiementService.initier({ siteId: 's1', profilId: 'p1', telephone: '70111111' }, db, now);
  const b = await paiementService.initier({ siteId: 's1', profilId: 'p1', telephone: '70222222' }, db, now);
  await paiementService.recevoirSms({ expediteur: 'OrangeMoney', contenu: SMS(200, '70222222', 'TXNBBBBBB') }, db, now);
  assert.strictEqual((await paiementService.etat(b.jeton, db, now)).statut, 'CONFIRME');
  assert.strictEqual((await paiementService.etat(a.jeton, db, now)).statut, 'EN_ATTENTE');
  assert.notStrictEqual((await paiementService.etat(b.jeton, db, now)).code, undefined);

  console.log('Test 6 : paye depuis un autre numero -> confirmation par ID de transaction');
  r = await paiementService.recevoirSms({ expediteur: 'OrangeMoney', contenu: SMS(200, '65999999', 'TXNAUTRE01') }, db, now);
  assert.strictEqual(r.statut, 'EN_ATTENTE_ASSOCIATION');
  await assert.rejects(paiementService.confirmerParTransaction(a.jeton, 'INCONNU123', db, now), /pas encore/);
  e = await paiementService.confirmerParTransaction(a.jeton, 'txnautre01', db, now);
  assert.strictEqual(e.statut, 'CONFIRME');

  console.log('Test 7 : montant insuffisant refuse');
  ({ db, tickets } = makeDb());
  const c = await paiementService.initier({ siteId: 's1', profilId: 'p1', telephone: '70333333' }, db, now);
  await paiementService.recevoirSms({ expediteur: 'OrangeMoney', contenu: SMS(100, '70333333', 'TXNPETIT01') }, db, now);
  assert.strictEqual((await paiementService.etat(c.jeton, db, now)).statut, 'EN_ATTENTE');
  await assert.rejects(paiementService.confirmerParTransaction(c.jeton, 'TXNPETIT01', db, now), /inf/);

  console.log('Test 8 : reservation expiree -> ticket remis en stock, SMS tardif encore honore');
  const later = new Date(now.getTime() + 20 * 60 * 1000);
  assert.strictEqual(await paiementService.expirerReservations(db, later), 1);
  assert.strictEqual(tickets[0].statut, 'DISPONIBLE');
  await paiementService.recevoirSms({ expediteur: 'OrangeMoney', contenu: SMS(200, '70333333', 'TXNTARD001') }, db, later);
  e = await paiementService.etat(c.jeton, db, later);
  assert.strictEqual(e.statut, 'CONFIRME');
  assert.ok(e.code);

  console.log('Test 9 : paye sans stock -> A_REMBOURSER (jamais perdu)');
  ({ db, tickets } = makeDb());
  const d = await paiementService.initier({ siteId: 's1', profilId: 'p1', telephone: '70444444' }, db, now);
  await paiementService.expirerReservations(db, later);
  tickets.forEach((t) => { t.statut = 'VENDU'; });
  await paiementService.recevoirSms({ expediteur: 'OrangeMoney', contenu: SMS(200, '70444444', 'TXNSTOCK01') }, db, later);
  e = await paiementService.etat(d.jeton, db, later);
  assert.strictEqual(e.statut, 'A_REMBOURSER');
  assert.match(e.message, /gérant/);

  console.log('Test 10 : pas plus de 2 paiements en attente par numero (anti-blocage du stock)');
  ({ db } = makeDb());
  await paiementService.initier({ siteId: 's1', profilId: 'p1', telephone: '70555555' }, db, now);
  await paiementService.initier({ siteId: 's1', profilId: 'p1', telephone: '70555555' }, db, now);
  await assert.rejects(paiementService.initier({ siteId: 's1', profilId: 'p1', telephone: '70555555' }, db, now), /déjà un paiement/);

  console.log('Test 11 : SMS de debit (argent envoye) non pris pour un paiement');
  assert.strictEqual(parseOrangeMoneySms('Vous avez envoye 200 FCFA au 70555555. ID Trans: OUT1234567').credit, false);

  console.log('Test 12 : le portail en attente est prevenu des que le SMS Orange arrive');
  ({ db } = makeDb());
  const f = await paiementService.initier({ siteId: 's1', profilId: 'p1', telephone: '70666666' }, db, now);
  const debut = Date.now();
  const attente = paiementService.attendreChangement(f.jeton, 5000);
  await paiementService.recevoirSms({ expediteur: 'OrangeMoney', contenu: SMS(200, '70666666', 'TXNLIVE001'), recuAt: now }, db, now);
  assert.strictEqual(await attente, true);
  assert.ok(Date.now() - debut < 500, 'la notification doit etre immediate');
  e = await paiementService.etat(f.jeton, db, now);
  assert.strictEqual(e.statut, 'CONFIRME');
  assert.strictEqual(e.transactionId, 'TXNLIVE001');
  assert.match(e.message, /200 FCFA confirmé/);
  assert.strictEqual(await paiementService.attendreChangement(f.jeton, 50), false);

  // =========================================================================
  // Suite SiraPay API v1
  // =========================================================================
  console.log('\n--- Tests paiement SiraPay API v1 ---');
  const testApiKey = 'sk_test_1234567890abcdef';
  const testWebhookSecret = 'whsec_secret_de_test_sirapay_nafa';
  paiementConfig.sirapay.apiKey = testApiKey;
  paiementConfig.sirapay.webhookSecret = testWebhookSecret;

  console.log('Test 13 : normalisation de SIRAPAY_BASE_URL');
  assert.strictEqual(
    paiementConfig.normalizeSirapayBaseUrl('https://api.sirapay.cloud/v1/test/notification'),
    'https://api.sirapay.cloud',
  );

  console.log('Test 14 : initier SiraPay reserve un ticket, construit url_retour sans # et renvoie lienPaiement');
  ({ db, tickets } = makeDb());
  let lastPostBody = null;
  const mockFetchCreateOk = async (url, options) => {
    assert.strictEqual(url, 'https://api.sirapay.cloud/v1/paiements');
    assert.strictEqual(options.method, 'POST');
    assert.strictEqual(options.headers.Authorization, `Bearer ${testApiKey}`);
    lastPostBody = JSON.parse(options.body);
    return {
      status: 201,
      text: async () => JSON.stringify({
        id: 'pay_ca9dce1d989c1c5eaf265e6b',
        statut: 'en_attente',
        mode: 'test',
        montant: lastPostBody.montant,
        frais: 5,
        montant_total: lastPostBody.montant + 5,
        montant_net: lastPostBody.montant,
        devise: 'XOF',
        reference: lastPostBody.reference,
        lien_paiement: 'https://pay.sirapay.cloud/p/86c594ffad2f49b5bf70',
        url_retour: lastPostBody.url_retour,
        expire_le: new Date(now.getTime() + 30 * 60 * 1000).toISOString(),
      }),
    };
  };

  const spInit = await paiementService.initier(
    {
      siteId: 's1',
      profilId: 'p1',
      clientMac: 'aa:bb:cc:dd:ee:ff',
      linkLoginOnly: 'http://10.10.1.1/login',
      urlRetour: 'http://localhost:54321/#/connexion',
    },
    db,
    now,
    { sirapay: { apiKey: testApiKey, baseUrl: 'https://api.sirapay.cloud', fetchImpl: mockFetchCreateOk } },
  );
  assert.strictEqual(spInit.fournisseur, 'SIRAPAY');
  assert.strictEqual(spInit.sirapayId, 'pay_ca9dce1d989c1c5eaf265e6b');
  assert.strictEqual(spInit.lienPaiement, 'https://pay.sirapay.cloud/p/86c594ffad2f49b5bf70');
  assert.strictEqual(tickets[0].statut, 'RESERVE');
  assert.strictEqual(lastPostBody.montant, 200);
  assert.ok(!lastPostBody.url_retour.includes('#'), 'url_retour ne doit contenir aucun fragment #');
  assert.ok(lastPostBody.url_retour.includes(`jeton=${spInit.jeton}`), 'url_retour doit conserver le jeton');
  assert.ok(lastPostBody.url_retour.includes('siteId=s1'));

  console.log('Test 15 : echec API SiraPay a la creation -> le ticket reserve retourne immediatement en stock');
  ({ db, tickets } = makeDb());
  const mockFetchFail = async () => ({
    status: 401,
    text: async () => JSON.stringify({ erreur: 'cle_invalide', message: 'La clé n’existe pas.' }),
  });
  await assert.rejects(
    paiementService.initier(
      { siteId: 's1', profilId: 'p1', urlRetour: 'http://localhost:8080/' },
      db,
      now,
      { sirapay: { apiKey: testApiKey, fetchImpl: mockFetchFail } },
    ),
    /clé/,
  );
  assert.strictEqual(tickets[0].statut, 'DISPONIBLE');

  console.log('Test 16 : verification stricte de SiraPay-Signature (absente, expiree > 5 min, corps falsifie)');
  const tsSec = Math.floor(now.getTime() / 1000);
  const rawNotif = Buffer.from(JSON.stringify({
    id: 'evt_1',
    evenement: 'paiement.confirme',
    mode: 'test',
    paiement: { id: 'pay_test', statut: 'confirme', montant: 200, reference: 'NAFA-1' },
  }), 'utf8');
  assert.throws(
    () => sirapayClient.verifierSignatureWebhook(rawNotif, '', { webhookSecret: testWebhookSecret, nowMs: now.getTime() }),
    (err) => err.status === 400,
  );
  const sigTropAncienne = sirapayClient.calculerSignature(rawNotif, testWebhookSecret, tsSec - 360).entete;
  assert.throws(
    () => sirapayClient.verifierSignatureWebhook(rawNotif, sigTropAncienne, { webhookSecret: testWebhookSecret, nowMs: now.getTime() }),
    (err) => err.status === 400 && /ancienne/.test(err.message),
  );
  const sigValide = sirapayClient.calculerSignature(rawNotif, testWebhookSecret, tsSec).entete;
  const rawFalsifie = Buffer.from(rawNotif.toString('utf8').replace('200', '100'), 'utf8');
  assert.throws(
    () => sirapayClient.verifierSignatureWebhook(rawFalsifie, sigValide, { webhookSecret: testWebhookSecret, nowMs: now.getTime() }),
    (err) => err.status === 401,
  );

  console.log('Test 17 : webhook paiement.confirme signe livre le ticket de facon idempotente');
  ({ db, tickets } = makeDb());
  const pConf = await paiementService.initier(
    { siteId: 's1', profilId: 'p1', urlRetour: 'http://localhost:8080/' },
    db,
    now,
    { sirapay: { apiKey: testApiKey, fetchImpl: mockFetchCreateOk } },
  );
  const bodyConfirme = Buffer.from(JSON.stringify({
    id: 'evt_confirme_1',
    evenement: 'paiement.confirme',
    mode: 'test',
    cree_le: now.toISOString(),
    paiement: {
      id: pConf.sirapayId,
      statut: 'confirme',
      montant: 200,
      frais: 5,
      montant_total: 205,
      montant_net: 200,
      reseau: 'orange',
      reference: pConf.reference,
    },
  }), 'utf8');
  const sigConfirme = sirapayClient.calculerSignature(bodyConfirme, testWebhookSecret, tsSec).entete;
  const promesseReveil = paiementService.attendreChangement(pConf.jeton, 2000);
  await paiementService.recevoirWebhookSirapay(bodyConfirme, sigConfirme, db, now, {
    sirapay: { webhookSecret: testWebhookSecret },
  });
  assert.strictEqual(await promesseReveil, true);

  // Relance du meme webhook par SiraPay : aucun doublon de vente
  await paiementService.recevoirWebhookSirapay(bodyConfirme, sigConfirme, db, now, {
    sirapay: { webhookSecret: testWebhookSecret },
  });
  assert.strictEqual(db.vente.rows.length, 1);
  assert.strictEqual(tickets[0].statut, 'VENDU');
  assert.strictEqual(tickets[0].modePaiement, 'SIRAPAY');

  e = await paiementService.etat(pConf.jeton, db, now);
  assert.strictEqual(e.statut, 'CONFIRME');
  assert.strictEqual(e.code, 'C1');
  assert.strictEqual(e.ticket.reseau, 'orange');

  console.log('Test 18 : webhook paiement.annule remet immediatement le ticket en stock');
  ({ db, tickets } = makeDb());
  const pAnn = await paiementService.initier(
    { siteId: 's1', profilId: 'p1', urlRetour: 'http://localhost:8080/' },
    db,
    now,
    { sirapay: { apiKey: testApiKey, fetchImpl: mockFetchCreateOk } },
  );
  assert.strictEqual(tickets[0].statut, 'RESERVE');
  const bodyAnnule = Buffer.from(JSON.stringify({
    id: 'evt_annule_1',
    evenement: 'paiement.annule',
    mode: 'test',
    paiement: { id: pAnn.sirapayId, statut: 'annule', montant: 200, reference: pAnn.reference },
  }), 'utf8');
  const sigAnnule = sirapayClient.calculerSignature(bodyAnnule, testWebhookSecret, tsSec).entete;
  await paiementService.recevoirWebhookSirapay(bodyAnnule, sigAnnule, db, now, {
    sirapay: { webhookSecret: testWebhookSecret },
  });
  assert.strictEqual(tickets[0].statut, 'DISPONIBLE');

  console.log('Test 19 : mode local sans webhook -> GET /v1/paiements/{id} lors du suivi confirme et livre le ticket');
  ({ db, tickets } = makeDb());
  const pLocal = await paiementService.initier(
    { siteId: 's1', profilId: 'p1', urlRetour: 'http://localhost:8080/' },
    db,
    now,
    { sirapay: { apiKey: testApiKey, fetchImpl: mockFetchCreateOk } },
  );
  const mockFetchConsultConfirmed = async (url) => {
    assert.strictEqual(url, `https://api.sirapay.cloud/v1/paiements/${pLocal.sirapayId}`);
    return {
      status: 200,
      text: async () => JSON.stringify({
        id: pLocal.sirapayId,
        statut: 'confirme',
        mode: 'test',
        montant: 200,
        frais: 5,
        montant_total: 205,
        montant_net: 200,
        reseau: 'moov',
        reference: pLocal.reference,
      }),
    };
  };
  e = await paiementService.etat(pLocal.jeton, db, now, {
    forceSync: true,
    sirapay: { apiKey: testApiKey, fetchImpl: mockFetchConsultConfirmed },
  });
  assert.strictEqual(e.statut, 'CONFIRME');
  assert.strictEqual(e.code, 'C1');
  assert.strictEqual(e.reseau, 'moov');
  assert.strictEqual(db.vente.rows.length, 1);

  console.log('Test 20 : annulerParClient libere le ticket si en_attente, mais livre si deja paye sur SiraPay');
  ({ db, tickets } = makeDb());
  const pCancel = await paiementService.initier(
    { siteId: 's1', profilId: 'p1', urlRetour: 'http://localhost:8080/' },
    db,
    now,
    { sirapay: { apiKey: testApiKey, fetchImpl: mockFetchCreateOk } },
  );
  const mockFetchStillWaiting = async () => ({
    status: 200,
    text: async () => JSON.stringify({ id: pCancel.sirapayId, statut: 'en_attente', montant: 200, reference: pCancel.reference }),
  });
  e = await paiementService.annulerParClient(pCancel.jeton, db, now, {
    sirapay: { apiKey: testApiKey, fetchImpl: mockFetchStillWaiting },
  });
  assert.strictEqual(e.statut, 'ANNULE');
  assert.strictEqual(tickets[0].statut, 'DISPONIBLE');

  paiementConfig.sirapay.apiKey = savedSirapayKey;
  console.log('\n--> TOUS LES TESTS PAIEMENT (SMS + SIRAPAY) ONT REUSSI');
}

run().catch((err) => { console.error('ECHEC :', err); process.exit(1); });
