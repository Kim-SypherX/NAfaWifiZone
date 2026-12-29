const crypto = require('crypto');
const express = require('express');
const prisma = require('../config/database');
const authMiddleware = require('../middlewares/auth');
const roleGuard = require('../middlewares/roleGuard');
const paiementConfig = require('../config/paiement');
const paiementService = require('../services/paiementService');
const { accessibleSiteIds } = require('../services/accessService');
const { createAttemptLimiter } = require('../services/attemptLimiter');

const router = express.Router();
const txnLimiter = createAttemptLimiter({ maxFailures: 6, windowMs: 10 * 60 * 1000, blockMs: 15 * 60 * 1000 });

function send(res, error, fallback) {
  if (!error.status) console.error(fallback, error);
  return res.status(error.status || 500).json({
    success: false,
    code: error.code,
    message: error.status ? error.message : fallback,
    ...(error.paiementEnCours ? { paiementEnCours: error.paiementEnCours } : {}),
  });
}

function escapeHtml(str) {
  return String(str ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

/**
 * Authentifie la passerelle SMS (APK du telephone marchand).
 */
function passerelleGuard(req, res, next) {
  const expected = paiementConfig.gatewayToken;
  const given = String(req.get('X-Passerelle-Token') || '');
  if (!expected) {
    return res.status(503).json({ success: false, message: 'SMS_GATEWAY_TOKEN non configuré sur le serveur.' });
  }
  const a = Buffer.from(given);
  const b = Buffer.from(expected);
  if (a.length !== b.length || !crypto.timingSafeEqual(a, b)) {
    return res.status(401).json({ success: false, message: 'Jeton de passerelle invalide.' });
  }
  return next();
}

// ---------------- Portail client (public) ----------------

/** GET /paiements/config : indique au portail client quel fournisseur est actif */
router.get('/config', (_req, res) => {
  res.json({ success: true, ...paiementService.modeActif() });
});

/** POST /paiements/initier { siteId, profilId, telephone?, clientMac?, linkLoginOnly?, linkOrig?, urlRetour? } */
router.post('/initier', async (req, res) => {
  try {
    const body = req.body || {};
    const origin = req.get('Origin');
    const urlRetour = body.urlRetour || (/^https?:\/\//i.test(origin || '') ? origin : undefined);
    const result = await paiementService.initier({ ...body, urlRetour });
    return res.status(201).json({ success: true, ...result });
  } catch (error) {
    return send(res, error, 'Erreur lors de l\'initialisation du paiement.');
  }
});

/**
 * GET /paiements/suivi/:jeton?attente=20&verifier=1
 * Avec `attente` (secondes, max 25), la requete reste ouverte tant que le paiement est en
 * attente et repond des que la notification SiraPay (ou consultation API / SMS) confirme le paiement.
 */
router.get('/suivi/:jeton', async (req, res) => {
  try {
    const forceInitial = req.query.verifier === '1' || req.query.verifier === 'true';
    let result = await paiementService.etat(req.params.jeton, undefined, new Date(), { forceSync: forceInitial });
    const attente = Math.min(Math.max(parseInt(req.query.attente, 10) || 0, 0), 25) * 1000;

    if (attente > 0 && result.statut === 'EN_ATTENTE') {
      const abandon = new AbortController();
      res.on('close', () => abandon.abort());
      const finMax = Date.now() + Math.max(0, Math.min(attente, new Date(result.expiresAt).getTime() - Date.now()));

      if (result.fournisseur === 'SIRAPAY') {
        // En local sans webhook public, on sonde SiraPay toutes les 4 s pendant la fenetre d'attente
        while (!abandon.signal.aborted && result.statut === 'EN_ATTENTE' && Date.now() < finMax) {
          const tranche = Math.min(4000, finMax - Date.now());
          if (tranche <= 0) break;
          await paiementService.attendreChangement(req.params.jeton, tranche, abandon.signal);
          if (abandon.signal.aborted) return undefined;
          result = await paiementService.etat(req.params.jeton);
        }
      } else {
        const restant = Math.max(0, finMax - Date.now());
        await paiementService.attendreChangement(req.params.jeton, restant, abandon.signal);
        if (abandon.signal.aborted) return undefined;
        result = await paiementService.etat(req.params.jeton);
      }
    }
    return res.json({ success: true, ...result });
  } catch (error) {
    return send(res, error, 'Erreur lors du suivi du paiement.');
  }
});

/** POST /paiements/suivi/:jeton/annuler : annule une reservation non payee et remet le ticket en stock */
router.post('/suivi/:jeton/annuler', async (req, res) => {
  try {
    const result = await paiementService.annulerParClient(req.params.jeton);
    return res.json({ success: true, ...result });
  } catch (error) {
    return send(res, error, 'Erreur lors de l\'annulation du paiement.');
  }
});

/** POST /paiements/suivi/:jeton/transaction { transactionId } : paye depuis un autre numero (mode SMS) */
router.post('/suivi/:jeton/transaction', async (req, res) => {
  const key = `txn|${req.params.jeton}`;
  const blocked = txnLimiter.blockedFor(key);
  if (blocked > 0) {
    return res.status(429).json({ success: false, message: `Trop d'essais. Réessayez dans ${Math.ceil(blocked / 60000)} min.` });
  }
  try {
    const result = await paiementService.confirmerParTransaction(req.params.jeton, req.body?.transactionId);
    txnLimiter.reset(key);
    return res.json({ success: true, ...result });
  } catch (error) {
    if (error.status === 404 || error.status === 409 || error.status === 400) txnLimiter.fail(key);
    return send(res, error, 'Erreur lors de la vérification de la transaction.');
  }
});

// ---------------- SiraPay : Webhook signe & Retour navigateur ----------------

/**
 * POST /paiements/sirapay/webhook
 * Verifie SiraPay-Signature (HMAC-SHA256 sur req.rawBody, tolerance 5 min) et repond < 8 s.
 */
router.post('/sirapay/webhook', async (req, res) => {
  try {
    const rawBody = req.rawBody ?? (Buffer.isBuffer(req.body) ? req.body : null);
    const signature = req.get('SiraPay-Signature');
    await paiementService.recevoirWebhookSirapay(rawBody, signature);
    return res.status(200).send('ok');
  } catch (error) {
    if (error.status === 400 || error.status === 401) {
      return res.status(error.status).send(error.message);
    }
    console.error('[SiraPay Webhook] Erreur:', error);
    return res.status(error.status || 500).json({ success: false, message: 'Erreur traitement notification.' });
  }
});

/**
 * GET /paiements/sirapay/retour/:jeton
 * Page de retour de secours (utilisee notamment depuis l'application Desktop ou APK Android) :
 * ne se fie JAMAIS aux parametres d'URL, consulte l'API SiraPay cote serveur et reveille l'application.
 */
router.get('/sirapay/retour/:jeton', async (req, res) => {
  try {
    const etat = await paiementService.etat(req.params.jeton, undefined, new Date(), { forceSync: true });
    const confirme = etat.statut === 'CONFIRME' && etat.code;
    const annule = etat.statut === 'ANNULE' || etat.statut === 'EXPIRE';
    const titre = confirme
      ? 'Paiement confirmé !'
      : annule
        ? 'Paiement non finalisé'
        : 'Vérification du paiement en cours…';
    const couleur = confirme ? '#10B981' : annule ? '#F59E0B' : '#0284C7';

    res.setHeader('Content-Type', 'text/html; charset=utf-8');
    return res.status(200).send(`<!DOCTYPE html>
<html lang="fr">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>${escapeHtml(titre)} — Nafa WiFi Zone</title>
  <style>
    body { background:#F8FAFC; color:#0F172A; font-family:system-ui,-apple-system,sans-serif; display:flex; align-items:center; justify-content:center; min-height:100vh; margin:0; padding:16px; box-sizing:border-box; }
    .card { background:#FFF; border:1px solid #E2E8F0; border-radius:20px; padding:28px 24px; max-width:420px; width:100%; text-align:center; box-shadow:0 10px 25px rgba(15,23,42,0.08); }
    .badge { display:inline-block; padding:6px 14px; border-radius:999px; font-weight:700; font-size:13px; color:#FFF; background:${couleur}; margin-bottom:14px; }
    h1 { font-size:22px; margin:0 0 8px; }
    p { font-size:14px; color:#475569; line-height:1.5; margin:0 0 18px; }
    .code { font-size:32px; font-weight:900; letter-spacing:6px; background:#F1F5F9; border:1.5px solid #CBD5E1; border-radius:14px; padding:16px; margin:16px 0; color:#0F172A; }
    .btn { display:inline-block; background:#10B981; color:#FFF; text-decoration:none; padding:14px 24px; border-radius:12px; font-weight:700; font-size:15px; }
  </style>
</head>
<body>
  <div class="card">
    <div class="badge">Nafa WiFi Zone</div>
    <h1>${escapeHtml(titre)}</h1>
    ${confirme ? `
      <p>Votre ticket WiFi est prêt (également affiché dans votre application) :</p>
      <div class="code">${escapeHtml(etat.code)}</div>
      ${etat.loginUrl ? `<p><a class="btn" href="${escapeHtml(etat.loginUrl)}">Me connecter au WiFi</a></p>` : ''}
    ` : `
      <p>${escapeHtml(etat.message || 'Vous pouvez retourner sur le portail Nafa WiFi Zone.')}</p>
    `}
    <p style="font-size:12px;color:#94A3B8;margin-bottom:0;">Référence : ${escapeHtml(etat.reference)}</p>
  </div>
</body>
</html>`);
  } catch (error) {
    return res.status(error.status || 404).send('Paiement introuvable.');
  }
});

// ---------------- Passerelle SMS (APK marchand - repli) ----------------

/** POST /paiements/sms { expediteur, contenu, recuAt?, appareil? } ou { messages: [...] } */
router.post('/sms', passerelleGuard, async (req, res) => {
  try {
    const messages = Array.isArray(req.body?.messages) ? req.body.messages.slice(0, 200) : [req.body];
    const resultats = [];
    for (const m of messages) {
      if (!m || !m.expediteur || !m.contenu) {
        resultats.push({ statut: 'INVALIDE' });
        continue;
      }
      try {
        resultats.push(await paiementService.recevoirSms(m));
      } catch (err) {
        if (err.code === 'P2002') resultats.push({ statut: 'DOUBLON' });
        else throw err;
      }
    }
    return res.json({ success: true, resultats });
  } catch (error) {
    return send(res, error, 'Erreur lors du traitement du SMS.');
  }
});

/** GET /paiements/passerelle/ping : l'APK verifie sa configuration */
router.get('/passerelle/ping', passerelleGuard, (_req, res) => {
  res.json({ success: true, marchand: paiementConfig.merchantCode, expediteurs: paiementConfig.smsSenders });
});

// ---------------- Supervision (admin / proprietaire) ----------------

/** GET /paiements?statut=&siteId= */
router.get('/', authMiddleware, roleGuard(['ADMIN', 'PROPRIETAIRE']), async (req, res) => {
  try {
    const ids = await accessibleSiteIds(req.user);
    const where = {
      ...(ids ? { siteId: { in: ids } } : {}),
      ...(req.query.siteId ? { siteId: String(req.query.siteId) } : {}),
      ...(req.query.statut ? { statut: String(req.query.statut) } : {}),
    };
    if (ids && req.query.siteId && !ids.includes(String(req.query.siteId))) {
      return res.status(404).json({ success: false, message: 'Site introuvable.' });
    }
    const paiements = await prisma.paiement.findMany({
      where,
      orderBy: { createdAt: 'desc' },
      take: Math.min(parseInt(req.query.limit, 10) || 100, 500),
      include: { site: { select: { nom: true } }, ticket: { select: { code: true } } },
    });
    const smsNonAssocies = req.user.role === 'ADMIN'
      ? await prisma.smsPaiement.findMany({ where: { statut: 'RECU' }, orderBy: { recuAt: 'desc' }, take: 100 })
      : [];
    return res.json({
      success: true,
      config: paiementService.modeActif(),
      paiements: paiements.map(({ jeton, linkLoginOnly, urlRetour, lienPaiement, ...p }) => p),
      smsNonAssocies,
    });
  } catch (error) {
    return send(res, error, 'Erreur lors du chargement des paiements.');
  }
});

/** POST /paiements/:id/synchroniser : verifie l'etat d'un paiement SiraPay via l'API */
router.post('/:id/synchroniser', authMiddleware, roleGuard(['ADMIN', 'PROPRIETAIRE']), async (req, res) => {
  try {
    const ids = await accessibleSiteIds(req.user);
    const p = await prisma.paiement.findUnique({ where: { id: req.params.id } });
    if (!p || (ids && !ids.includes(p.siteId))) {
      return res.status(404).json({ success: false, message: 'Paiement introuvable.' });
    }
    if (!p.sirapayId) {
      return res.status(400).json({ success: false, message: 'Ce paiement n\'est pas un paiement SiraPay.' });
    }
    const etat = await paiementService.etat(p.jeton, undefined, new Date(), { forceSync: true });
    return res.json({
      success: true,
      paiement: { id: p.id, reference: etat.reference, statut: etat.statut, reseau: etat.reseau },
    });
  } catch (error) {
    return send(res, error, 'Erreur lors de la synchronisation avec SiraPay.');
  }
});

/** POST /paiements/:id/confirmer { smsId?, transactionId? } : validation manuelle (ADMIN) */
router.post('/:id/confirmer', authMiddleware, roleGuard(['ADMIN']), async (req, res) => {
  try {
    const p = await paiementService.confirmerManuellement(req.params.id, req.body || {});
    return res.json({ success: true, paiement: { id: p.id, reference: p.reference, statut: p.statut } });
  } catch (error) {
    return send(res, error, 'Erreur lors de la confirmation manuelle.');
  }
});

module.exports = router;
