const crypto = require('crypto');

/**
 * Generation de codes de tickets SANS COLLISION.
 *
 * Trois protections :
 *  1. Unicite garantie : les candidats sont confrontes a la base (codes deja emis,
 *     y compris expires) et regeneres tant qu'il y a un doublon.
 *  2. Longueur minimale automatique : plus il y a de tickets en circulation, plus
 *     un code devine au hasard a de chances de tomber juste. La longueur demandee
 *     est relevee si l'espace de codes devient trop dense (< 1 chance sur 1000).
 *  3. Alphabets sans caracteres ambigus (pas de 0/O, 1/I/l) pour eviter les erreurs
 *     de saisie qui font croire a un "ticket deja utilise".
 */

const ALPHABETS = {
  NUMERIQUE: '0123456789',
  ALPHANUMERIQUE: '23456789ABCDEFGHJKLMNPQRSTUVWXYZ',
  LETTRES_MIN: 'abcdefghjkmnpqrstuvwxyz23456789',
};

const MIN_LENGTH = 4;
const MAX_LENGTH = 16;
// Un code tire au hasard doit avoir au plus 1 chance sur SECURITY_FACTOR d'etre valide
const SECURITY_FACTOR = 1000;
const LIVE_STATUTS = ['DISPONIBLE', 'VENDU', 'ACTIF'];

function alphabetFor(type) {
  return ALPHABETS[type] || ALPHABETS.NUMERIQUE;
}

function normalizeOptions(options = {}) {
  const type = ALPHABETS[options.type] ? options.type : 'NUMERIQUE';
  const rawLength = parseInt(options.length, 10) || 6;
  const length = Math.min(Math.max(rawLength, MIN_LENGTH), MAX_LENGTH);
  const prefix = String(options.prefix || '').trim().replace(/[^0-9A-Za-z]/g, '').slice(0, 6);
  return { type, length, prefix };
}

/**
 * Tirage cryptographique sans biais modulo (rejection sampling).
 */
function randomCode({ type, length, prefix }) {
  const chars = alphabetFor(type);
  const limit = 256 - (256 % chars.length);
  let out = '';
  while (out.length < length) {
    const bytes = crypto.randomBytes(length * 2);
    for (let i = 0; i < bytes.length && out.length < length; i++) {
      if (bytes[i] < limit) out += chars[bytes[i] % chars.length];
    }
  }
  return `${prefix}${out}`;
}

/**
 * Plus petite longueur telle que : tickets vivants * SECURITY_FACTOR <= taille de l'espace.
 */
function minimumSafeLength(type, liveCount) {
  const base = alphabetFor(type).length;
  const needed = Math.max(1, liveCount) * SECURITY_FACTOR;
  let length = MIN_LENGTH;
  while (length < MAX_LENGTH && Math.pow(base, length) < needed) length++;
  return length;
}

/**
 * Genere `count` codes uniques (entre eux ET par rapport a la base).
 *
 * @param {object} db client Prisma (injectable pour les tests)
 * @param {number} count
 * @param {{type?: string, length?: number, prefix?: string}} options
 * @returns {Promise<{codes: string[], length: number, lengthRaised: boolean}>}
 */
async function generateUniqueCodes(db, count, options = {}) {
  const opts = normalizeOptions(options);
  const wanted = Math.max(1, parseInt(count, 10) || 1);

  // Densite : on compte les tickets encore exploitables partageant le meme prefixe
  const liveCount = await db.ticket.count({
    where: {
      statut: { in: LIVE_STATUTS },
      ...(opts.prefix ? { code: { startsWith: opts.prefix } } : {}),
    },
  });
  const safeLength = minimumSafeLength(opts.type, liveCount + wanted);
  const requestedLength = opts.length;
  if (safeLength > opts.length) opts.length = safeLength;

  const result = new Set();
  let attempts = 0;
  while (result.size < wanted) {
    if (++attempts > 20) {
      throw new Error('Impossible de generer des codes uniques : allongez le code ou changez de prefixe.');
    }
    const missing = wanted - result.size;
    const batch = new Set();
    // Marge de 10 % pour absorber les doublons sans aller-retour supplementaire
    while (batch.size < Math.ceil(missing * 1.1) + 1) {
      const code = randomCode(opts);
      if (!result.has(code)) batch.add(code);
    }

    const candidates = [...batch];
    const taken = new Set();
    for (let i = 0; i < candidates.length; i += 1000) {
      const chunk = candidates.slice(i, i + 1000);
      const rows = await db.ticket.findMany({ where: { code: { in: chunk } }, select: { code: true } });
      rows.forEach((r) => taken.add(r.code));
    }

    for (const code of candidates) {
      if (result.size >= wanted) break;
      if (!taken.has(code)) result.add(code);
    }
  }

  return { codes: [...result], length: opts.length, lengthRaised: opts.length > requestedLength };
}

/**
 * Vrai si l'erreur Prisma est une violation d'unicite (course entre deux generations).
 */
function isUniqueViolation(err) {
  return Boolean(err) && err.code === 'P2002';
}

module.exports = {
  ALPHABETS,
  SECURITY_FACTOR,
  normalizeOptions,
  randomCode,
  minimumSafeLength,
  generateUniqueCodes,
  isUniqueViolation,
};
