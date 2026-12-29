const assert = require('assert');
const codeService = require('./src/services/codeService');
const { createAttemptLimiter } = require('./src/services/attemptLimiter');

/**
 * Tests anti-collision : unicite des codes, longueur de securite, limiteur de tentatives.
 * Base simulee en memoire (aucune dependance MySQL).
 */
function mockDb(existingCodes, liveCount = existingCodes.length) {
  const set = new Set(existingCodes);
  return {
    ticket: {
      count: async () => liveCount,
      findMany: async ({ where }) => where.code.in.filter((c) => set.has(c)).map((code) => ({ code })),
    },
  };
}

async function run() {
  console.log('--- Tests anti-collision des tickets ---');

  console.log('Test 1 : 500 codes uniques entre eux');
  let r = await codeService.generateUniqueCodes(mockDb([]), 500, { type: 'NUMERIQUE', length: 6 });
  assert.strictEqual(r.codes.length, 500);
  assert.strictEqual(new Set(r.codes).size, 500);
  assert.ok(r.codes.every((c) => /^\d{6}$/.test(c)));

  console.log('Test 2 : aucun code deja present en base (espace quasi sature)');
  // 4 chiffres = 10 000 codes ; 9 900 deja pris -> il faut retrouver les 100 libres sans doublon
  const taken = [];
  for (let i = 0; i < 9900; i++) taken.push(String(i).padStart(4, '0'));
  r = await codeService.generateUniqueCodes(mockDb(taken, 0), 50, { type: 'NUMERIQUE', length: 4 });
  const takenSet = new Set(taken);
  assert.ok(r.codes.every((c) => !takenSet.has(c)), 'un code existant a ete reemis');
  assert.strictEqual(new Set(r.codes).size, 50);

  console.log('Test 3 : longueur relevee automatiquement quand trop de tickets circulent');
  r = await codeService.generateUniqueCodes(mockDb([], 20000), 10, { type: 'NUMERIQUE', length: 6 });
  assert.ok(r.lengthRaised);
  assert.ok(r.length >= 8, `longueur ${r.length}`);
  assert.ok(r.codes.every((c) => c.length === r.length));

  console.log('Test 4 : prefixe conserve, alphabet sans caracteres ambigus');
  r = await codeService.generateUniqueCodes(mockDb([]), 200, { type: 'ALPHANUMERIQUE', length: 6, prefix: 'OUA' });
  assert.ok(r.codes.every((c) => c.startsWith('OUA') && !/[01OI]/.test(c.slice(3))));

  console.log('Test 5 : longueur minimale de securite');
  assert.strictEqual(codeService.minimumSafeLength('NUMERIQUE', 1), 4);
  assert.strictEqual(codeService.minimumSafeLength('NUMERIQUE', 1000), 6);
  assert.strictEqual(codeService.minimumSafeLength('NUMERIQUE', 1001), 7);

  console.log('Test 6 : limiteur bloque apres 5 echecs puis se libere');
  const lim = createAttemptLimiter({ maxFailures: 5, windowMs: 60000, blockMs: 120000 });
  const t0 = 1_000_000;
  for (let i = 0; i < 4; i++) lim.fail('nas|mac', t0 + i);
  assert.strictEqual(lim.blockedFor('nas|mac', t0 + 10), 0);
  lim.fail('nas|mac', t0 + 20);
  assert.ok(lim.blockedFor('nas|mac', t0 + 30) > 0);
  assert.strictEqual(lim.blockedFor('autre|mac', t0 + 30), 0);
  assert.strictEqual(lim.blockedFor('nas|mac', t0 + 200000), 0);

  console.log('\n--> TOUS LES TESTS ANTI-COLLISION ONT REUSSI');
}

run().catch((e) => { console.error('ECHEC :', e); process.exit(1); });
