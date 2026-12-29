const crypto = require('crypto');

/**
 * Analyse d'un SMS de confirmation Orange Money (Burkina Faso).
 * Les formulations varient selon les versions : l'analyse est tolerante et ne
 * garde que les SMS de CREDIT (argent recu par le marchand).
 */

const CREDIT = /(re[cç]u|received|paiement\s+(?:de|du|recu)|vous\s+a\s+(?:envoy|pay|transf)|cr[eé]dit[eé]?\b|d[eé]p[oô]t\s+de)/i;
const DEBIT = /(vous\s+avez\s+(?:envoy|transf|pay|retir)|transfert\s+(?:vers|a|à)\b|retrait|paiement\s+effectu|achat\s+de\s+cr[eé]dit|d[eé]bit[eé]?\b)/i;

const AMOUNT = /(\d{1,3}(?:[ ., ]\d{3})+|\d+)(?:[.,](\d{1,2}))?\s*(?:F\s?CFA|FCFA|XOF|F\b|francs?)/gi;
const TXN = /(?:id\s*(?:de\s*)?trans(?:action)?|trans(?:action)?\s*id|r[eé]f(?:[eé]rence)?|n[°o]\s*(?:de\s*)?trans(?:action)?|txn\s*id|\bid)\s*[:.#]?\s*([A-Z0-9][A-Z0-9.\-]{5,40})/i;
const PHONE_AFTER = /(?:du|de|from|par|num[eé]ro|tel|t[eé]l[eé]phone|exp[eé]diteur)\s*[:.]?\s*(?:(?:\+|00)?226[\s-]?)?((?:\d[\s-]?){8})\b/i;
const PHONE_ANY = /(?:^|[^\d])(?:(?:\+|00)?226[\s-]?)?([0-7]\d(?:[\s-]?\d{2}){3})(?!\d)/;

function parseAmount(raw, decimals) {
  const n = parseInt(String(raw).replace(/[ ., ]/g, ''), 10);
  if (Number.isNaN(n)) return null;
  return decimals ? n + parseInt(decimals, 10) / 10 ** decimals.length : n;
}

/** Normalise un numero burkinabe sur 8 chiffres (sans +226). */
function normalizePhone(value) {
  if (!value) return null;
  let d = String(value).replace(/\D/g, '');
  if (d.startsWith('00226')) d = d.slice(5);
  else if (d.startsWith('226') && d.length === 11) d = d.slice(3);
  return d.length === 8 ? d : null;
}

function isAllowedSender(sender, allowed) {
  const s = String(sender || '').replace(/\s+/g, '').toLowerCase();
  if (!s) return false;
  return allowed.some((a) => s === String(a).replace(/\s+/g, '').toLowerCase());
}

/**
 * @returns {{credit: boolean, montant: number|null, telephone: string|null, transactionId: string|null}}
 */
function parseOrangeMoneySms(body) {
  const text = String(body || '').replace(/\s+/g, ' ').trim();
  const credit = CREDIT.test(text) && !DEBIT.test(text);

  // Premier montant qui n'est pas un solde ni des frais
  let montant = null;
  AMOUNT.lastIndex = 0;
  let m;
  while ((m = AMOUNT.exec(text)) !== null) {
    const before = text.slice(Math.max(0, m.index - 25), m.index).toLowerCase();
    if (/solde|frais|commission/.test(before)) continue;
    montant = parseAmount(m[1], m[2]);
    break;
  }

  const txn = TXN.exec(text);
  const transactionId = txn ? txn[1].replace(/[.\-]+$/, '').toUpperCase() : null;

  // Numero de l'expediteur du paiement, hors identifiant de transaction
  const withoutTxn = transactionId ? text.replace(txn[0], ' ') : text;
  const phoneMatch = PHONE_AFTER.exec(withoutTxn) || PHONE_ANY.exec(withoutTxn);
  const telephone = phoneMatch ? normalizePhone(phoneMatch[1]) : null;

  return { credit, montant, telephone, transactionId };
}

/**
 * Empreinte anti-doublon : un meme SMS transmis plusieurs fois (reception en direct puis
 * relecture de la boite) n'est traite qu'une fois. L'heure n'y entre pas : elle differe
 * selon la source, alors que le texte (solde, ID de transaction) est propre a chaque paiement.
 */
function fingerprint(sender, body) {
  const s = String(sender || '').replace(/\s+/g, '').toLowerCase();
  const b = String(body || '').replace(/\s+/g, ' ').trim();
  return crypto.createHash('sha256').update(`${s}|${b}`).digest('hex');
}

module.exports = { parseOrangeMoneySms, normalizePhone, isAllowedSender, fingerprint };
