const crypto = require('crypto');
const express = require('express');
const prisma = require('../config/database');
const radiusConfig = require('../config/radius');
const authMiddleware = require('../middlewares/auth');
const roleGuard = require('../middlewares/roleGuard');
const radiusService = require('../services/radiusService');

const router = express.Router();

/**
 * Verifie le jeton partage entre FreeRADIUS et le backend (comparaison a temps constant)
 */
function radiusTokenGuard(req, res, next) {
  const expected = radiusConfig.apiToken;
  const provided = String((req.body && req.body.token) || req.headers['x-radius-token'] || '');

  if (!expected) {
    return res.status(503).json({ success: false, message: 'RADIUS_API_TOKEN non configure.' });
  }

  const a = Buffer.from(provided);
  const b = Buffer.from(expected);
  if (a.length !== b.length || !crypto.timingSafeEqual(a, b)) {
    return res.status(401).json({ success: false, message: 'Jeton RADIUS invalide.' });
  }
  next();
}

function radiusAttr(value) {
  return { value: [value], op: ':=' };
}

/**
 * POST /radius/authorize
 * Appele par FreeRADIUS (section authorize). Repond au format JSON de rlm_rest :
 *  - ticket valide : control:Cleartext-Password + attributs de reponse MikroTik
 *  - sinon : control:Auth-Type := Reject + reply:Reply-Message affiche au client
 */
router.post('/authorize', radiusTokenGuard, async (req, res) => {
  try {
    const { username, password, src_ip: srcIp, nas_ip: nasIp, mac } = req.body;
    const decision = await radiusService.authorize({ code: username, srcIp, nasIp, mac });

    if (!decision.accepted) {
      console.log(`[RADIUS] REJET ${username || '(vide)'} via ${srcIp || nasIp}: ${decision.reason}`);
      return res.status(200).json({
        'control:Auth-Type': radiusAttr('Reject'),
        'reply:Reply-Message': radiusAttr(decision.reason),
      });
    }

    console.log(`[RADIUS] ACCEPT ${username} via ${srcIp || nasIp} (reste ${decision.sessionTimeout}s)`);
    return res.status(200).json({
      'control:Cleartext-Password': radiusAttr(decision.code),
      'reply:Session-Timeout': radiusAttr(decision.sessionTimeout),
      'reply:Mikrotik-Rate-Limit': radiusAttr(decision.rateLimit),
      'reply:Acct-Interim-Interval': radiusAttr(decision.interim),
    });
  } catch (error) {
    console.error('[RADIUS] Erreur authorize:', error.message);
    // 5xx : rlm_rest renvoie "fail" et FreeRADIUS rejette la demande
    return res.status(500).json({ success: false, message: 'Erreur interne RADIUS.' });
  }
});

/**
 * POST /radius/accounting
 * Appele par FreeRADIUS (section accounting) pour chaque paquet Start/Interim/Stop.
 */
router.post('/accounting', radiusTokenGuard, async (req, res) => {
  try {
    const b = req.body;
    await radiusService.processAccounting({
      status: b.status,
      sessionId: b.session_id,
      code: b.username,
      srcIp: b.src_ip,
      nasIp: b.nas_ip,
      mac: b.mac,
      framedIp: b.framed_ip,
      sessionTime: b.session_time,
      inOctets: b.in_octets,
      inGiga: b.in_giga,
      outOctets: b.out_octets,
      outGiga: b.out_giga,
      cause: b.terminate_cause,
    });
    return res.status(204).end();
  } catch (error) {
    console.error('[RADIUS] Erreur accounting:', error.message);
    return res.status(500).json({ success: false, message: 'Erreur interne RADIUS.' });
  }
});

/**
 * GET /radius/sessions
 * Sessions en cours (ADMIN : toutes, PROPRIETAIRE : celles de ses stations)
 */
router.get('/sessions', authMiddleware, roleGuard(['ADMIN', 'PROPRIETAIRE']), async (req, res) => {
  try {
    const staleBefore = new Date(Date.now() - radiusConfig.staleSessionSeconds * 1000);
    const where = { stoppedAt: null, lastUpdateAt: { gte: staleBefore } };
    if (req.user.role === 'PROPRIETAIRE') {
      where.site = { proprietaireId: req.user.id };
    }

    const sessions = await prisma.radiusSession.findMany({
      where,
      orderBy: { startedAt: 'desc' },
      take: 200,
      include: { site: { select: { id: true, nom: true, subnetOctet: true } } },
    });

    res.json({
      success: true,
      count: sessions.length,
      data: sessions.map(radiusService.serializeSession),
    });
  } catch (error) {
    console.error('[RADIUS] Erreur liste sessions:', error.message);
    res.status(500).json({ success: false, message: 'Erreur lors de la lecture des sessions.' });
  }
});

module.exports = router;
