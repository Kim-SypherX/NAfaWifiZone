const crypto = require('crypto');
const paiementConfig = require('../config/paiement');

function httpError(status, message, code) {
  return Object.assign(new Error(message), { status, code });
}

function verifierCleNonMasquee(valeur, nomVariable) {
  if (/[^\x21-\x7E]|[•*…]/.test(valeur)) {
    throw httpError(
      503,
      `La clé ${nomVariable} dans backend/.env est masquée (contient des « •••• »). Sur app.sirapay.cloud (« Applications et clés »), régénérez ou copiez la clé complète non masquée, collez-la dans backend/.env puis redémarrez le backend.`,
      'SIRAPAY_CLE_MASQUEE',
    );
  }
}

/**
 * Client HTTP et verification cryptographique pour l'API SiraPay v1.
 * Documentation : https://sirapay.cloud/docs/
 */
async function creerPaiement(
  { montant, reference, urlRetour, description, devise = 'XOF' },
  opts = {},
) {
  const apiKey = (opts.apiKey ?? paiementConfig.sirapay.apiKey ?? '').trim();
  const baseUrl = paiementConfig.normalizeSirapayBaseUrl(opts.baseUrl ?? paiementConfig.sirapay.baseUrl);
  const fetchImpl = opts.fetchImpl || global.fetch;
  const timeoutMs = opts.timeoutMs || paiementConfig.sirapay.timeoutMs || 20000;

  if (!apiKey) {
    throw httpError(503, 'Clé API SiraPay (SIRAPAY_API_KEY) non configurée sur le serveur.', 'SIRAPAY_NON_CONFIGURE');
  }
  verifierCleNonMasquee(apiKey, 'SIRAPAY_API_KEY');

  const montantEntier = Number(montant);
  if (!Number.isInteger(montantEntier)) {
    throw httpError(422, 'Le montant du forfait doit être un nombre entier en FCFA.', 'montant_invalide');
  }
  if (montantEntier < 100 || montantEntier > 1000000) {
    throw httpError(422, 'Le montant SiraPay doit être compris entre 100 et 1 000 000 FCFA.', 'montant_hors_limites');
  }
  if (!reference || !/^[A-Za-z0-9._-]{1,100}$/.test(String(reference))) {
    throw httpError(422, 'Référence de paiement invalide.', 'reference_invalide');
  }

  const estModeTest = apiKey.startsWith('sk_test_');
  const retour = String(urlRetour || '').trim();
  const protocoleValide = estModeTest
    ? /^https?:\/\//i.test(retour)
    : /^https:\/\//i.test(retour);
  if (!protocoleValide) {
    throw httpError(
      422,
      estModeTest
        ? 'L\'adresse de retour doit commencer par http:// ou https://.'
        : 'En production, l\'adresse de retour doit commencer par https://.',
      'url_retour_invalide',
    );
  }

  const payload = {
    montant: montantEntier,
    reference: String(reference),
    url_retour: retour,
    devise,
  };
  if (description) {
    payload.description = String(description).trim().slice(0, 255);
  }

  let response;
  try {
    response = await fetchImpl(`${baseUrl}/v1/paiements`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${apiKey}`,
        'Content-Type': 'application/json',
        Accept: 'application/json',
      },
      body: JSON.stringify(payload),
      signal: AbortSignal.timeout(timeoutMs),
    });
  } catch (err) {
    throw httpError(
      502,
      'Impossible de joindre le service de paiement SiraPay. Vérifiez votre connexion Internet et réessayez.',
      'SIRAPAY_INJOIGNABLE',
    );
  }

  const rawText = await response.text();
  let data = null;
  try {
    data = rawText ? JSON.parse(rawText) : null;
  } catch (_) {
    data = null;
  }

  if (response.status === 200 || response.status === 201) {
    if (!data || !data.id || !data.lien_paiement) {
      throw httpError(502, 'Réponse inattendue reçue de SiraPay.', 'SIRAPAY_REPONSE_INVALIDE');
    }
    return data;
  }

  if (response.status === 429) {
    throw httpError(429, 'Trop de demandes de paiement en peu de temps. Réessayez dans quelques secondes.', 'TROP_D_APPELS');
  }

  const codeErreur = data?.erreur || 'SIRAPAY_REFUS';
  const messageErreur = data?.message || `Paiement refusé par SiraPay (HTTP ${response.status}).`;
  const statusClient = response.status >= 500 ? 502 : response.status;
  throw httpError(statusClient, messageErreur, codeErreur);
}

/**
 * Consulte l'etat officiel d'un paiement sur SiraPay : GET /v1/paiements/{id}
 */
async function consulterPaiement(sirapayId, opts = {}) {
  const apiKey = (opts.apiKey ?? paiementConfig.sirapay.apiKey ?? '').trim();
  const baseUrl = paiementConfig.normalizeSirapayBaseUrl(opts.baseUrl ?? paiementConfig.sirapay.baseUrl);
  const fetchImpl = opts.fetchImpl || global.fetch;
  const timeoutMs = opts.timeoutMs || paiementConfig.sirapay.timeoutMs || 20000;

  if (!apiKey) {
    throw httpError(503, 'Clé API SiraPay non configurée.', 'SIRAPAY_NON_CONFIGURE');
  }
  verifierCleNonMasquee(apiKey, 'SIRAPAY_API_KEY');
  if (!sirapayId) {
    throw httpError(400, 'Identifiant de paiement SiraPay manquant.', 'ID_MANQUANT');
  }

  let response;
  try {
    response = await fetchImpl(`${baseUrl}/v1/paiements/${encodeURIComponent(sirapayId)}`, {
      method: 'GET',
      headers: {
        Authorization: `Bearer ${apiKey}`,
        Accept: 'application/json',
      },
      signal: AbortSignal.timeout(timeoutMs),
    });
  } catch (err) {
    throw httpError(502, 'Impossible de consulter SiraPay pour le moment.', 'SIRAPAY_INJOIGNABLE');
  }

  const rawText = await response.text();
  let data = null;
  try {
    data = rawText ? JSON.parse(rawText) : null;
  } catch (_) {
    data = null;
  }

  if (response.status === 200 && data && data.id) {
    return data;
  }
  if (response.status === 429) {
    throw httpError(429, 'Limite d\'appels SiraPay atteinte.', 'TROP_D_APPELS');
  }
  throw httpError(
    response.status >= 500 ? 502 : response.status,
    data?.message || `Erreur SiraPay (HTTP ${response.status}).`,
    data?.erreur || 'SIRAPAY_ERREUR',
  );
}

/**
 * Calcule l'en-tete SiraPay-Signature (utile pour la verification et les tests).
 */
function calculerSignature(rawBodyBuffer, secret, horodatageSecondes) {
  const prefix = Buffer.from(`${horodatageSecondes}.`, 'utf8');
  const corps = Buffer.isBuffer(rawBodyBuffer)
    ? rawBodyBuffer
    : Buffer.from(String(rawBodyBuffer ?? ''), 'utf8');
  const empreinte = crypto
    .createHmac('sha256', secret)
    .update(prefix)
    .update(corps)
    .digest('hex');
  return {
    horodatage: horodatageSecondes,
    empreinte,
    entete: `t=${horodatageSecondes},v1=${empreinte}`,
  };
}

/**
 * Verifie la signature HMAC-SHA256 d'une notification webhook SiraPay sur le corps brut.
 * Format de l'en-tete SiraPay-Signature : t=<timestamp>,v1=<hex64>
 */
function verifierSignatureWebhook(rawBody, signatureHeader, opts = {}) {
  const secret = (opts.webhookSecret ?? paiementConfig.sirapay.webhookSecret ?? '').trim();
  const tolerance = opts.toleranceSeconds ?? paiementConfig.sirapay.webhookToleranceSeconds ?? 300;
  const nowSeconds = Math.floor((opts.nowMs ?? Date.now()) / 1000);

  if (!secret) {
    throw httpError(503, 'SIRAPAY_WEBHOOK_SECRET non configuré sur le serveur.', 'SECRET_WEBHOOK_MANQUANT');
  }
  verifierCleNonMasquee(secret, 'SIRAPAY_WEBHOOK_SECRET');
  if (rawBody === undefined || rawBody === null) {
    throw httpError(400, 'Corps brut de la notification manquant.', 'CORPS_MANQUANT');
  }

  const corpsBuffer = Buffer.isBuffer(rawBody) ? rawBody : Buffer.from(String(rawBody), 'utf8');
  const entete = String(signatureHeader || '').trim();
  const match = /^t=(\d+),v1=([0-9a-f]{64})$/i.exec(entete);
  if (!match) {
    throw httpError(400, 'signature absente', 'SIGNATURE_ABSENTE');
  }

  const horodatage = parseInt(match[1], 10);
  const empreinteRecue = match[2].toLowerCase();

  if (Math.abs(nowSeconds - horodatage) > tolerance) {
    throw httpError(400, 'notification trop ancienne', 'NOTIFICATION_TROP_ANCIENNE');
  }

  const { empreinte: attendue } = calculerSignature(corpsBuffer, secret, horodatage);
  const bufAttendue = Buffer.from(attendue, 'utf8');
  const bufRecue = Buffer.from(empreinteRecue, 'utf8');
  if (bufAttendue.length !== bufRecue.length || !crypto.timingSafeEqual(bufAttendue, bufRecue)) {
    throw httpError(401, 'signature invalide', 'SIGNATURE_INVALIDE');
  }

  let notification;
  try {
    notification = JSON.parse(corpsBuffer.toString('utf8'));
  } catch (_) {
    throw httpError(400, 'Corps JSON de la notification invalide.', 'JSON_INVALIDE');
  }

  if (!notification || typeof notification !== 'object' || !notification.paiement) {
    throw httpError(400, 'Contenu de notification SiraPay incomplet.', 'NOTIFICATION_INCOMPLETE');
  }

  return notification;
}

module.exports = {
  creerPaiement,
  consulterPaiement,
  calculerSignature,
  verifierSignatureWebhook,
};

