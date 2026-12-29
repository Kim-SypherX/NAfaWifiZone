const express = require('express');
const prisma = require('../config/database');
const authMiddleware = require('../middlewares/auth');
const { generateOnboardingScript, generateCaptiveLoginHtml } = require('../services/onboardingService');

const router = express.Router();

/**
 * GET /onboarding/login-template/:siteId
 * Endpoint public appelé par /tool fetch sur le Mikrotik pour récupérer
 * la page captive login.html personnalisée avec redirection vers l'espace client Flutter
 */
router.get('/login-template/:siteId', async (req, res) => {
  try {
    const { siteId } = req.params;
    let site = null;
    try {
      site = await prisma.site.findUnique({
        where: { id: siteId },
      });
    } catch (dbErr) {
      console.warn(`[login-template] Base de données non connectée, utilisation fallback pour siteId=${siteId}`);
    }

    if (!site) {
      site = { id: siteId, nom: 'Nafa WiFi Zone' };
    }

    const html = generateCaptiveLoginHtml(site);
    res.setHeader('Content-Type', 'text/html; charset=utf-8');
    res.setHeader('Cache-Control', 'no-cache, no-store, must-revalidate');
    return res.send(html);
  } catch (error) {
    console.error('Erreur génération login-template:', error);
    const fallbackSite = { id: req.params.siteId || 'site-nafa', nom: 'Nafa WiFi Zone' };
    res.setHeader('Content-Type', 'text/html; charset=utf-8');
    return res.send(generateCaptiveLoginHtml(fallbackSite));
  }
});

/**
 * GET /sites/:id/script-onboarding & /:id/script-onboarding
 * Téléchargement ou visualisation du script .rsc pour un site
 */
const handleScriptOnboarding = async (req, res) => {
  try {
    const site = await prisma.site.findUnique({
      where: { id: req.params.id },
      include: { profils: true },
    });

    if (!site) {
      return res.status(404).json({ success: false, message: 'Site introuvable.' });
    }

    if (req.user.role === 'PROPRIETAIRE' && site.proprietaireId !== req.user.id) {
      return res.status(403).json({ success: false, message: 'Non autorisé à télécharger ce script.' });
    }

    const appUrl = `${req.protocol}://${req.get('host')}`;
    const rscContent = generateOnboardingScript(site, appUrl);

    // Si le client demande du texte brut ou un téléchargement de fichier
    const download = req.query.download === 'true';
    if (download) {
      const sanitizedName = site.nom.toLowerCase().replace(/[^a-z0-9]/g, '_');
      res.setHeader('Content-Disposition', `attachment; filename="nafa_onboarding_${sanitizedName}.rsc"`);
      res.setHeader('Content-Type', 'text/plain; charset=utf-8');
      return res.send(rscContent);
    }

    return res.json({
      success: true,
      siteId: site.id,
      siteNom: site.nom,
      script: rscContent,
      tunnelIp: site.tunnelIp,
      onboardingToken: site.onboardingToken,
    });
  } catch (error) {
    console.error('Erreur génération script .rsc:', error);
    return res.status(500).json({ success: false, message: 'Erreur lors de la génération du script.' });
  }
};

router.get('/sites/:id/script-onboarding', authMiddleware, handleScriptOnboarding);
router.get('/:id/script-onboarding', authMiddleware, handleScriptOnboarding);

/**
 * POST /onboarding/checkin
 * Webhook public appelé automatiquement par le Mikrotik après l'import du script .rsc
 * Valide l'onboarding et passe le statut à ACTIF
 */
router.post('/checkin', async (req, res) => {
  try {
    const { token, siteId, board, version, uptime } = req.body;

    if (!token || !siteId) {
      return res.status(400).json({
        success: false,
        message: 'Paramètres token et siteId obligatoires.',
      });
    }

    const site = await prisma.site.findFirst({
      where: {
        id: siteId,
        onboardingToken: token,
      },
    });

    if (!site) {
      console.warn(`[Checkin] Échec de validation pour siteId=${siteId} avec token=${token}`);
      return res.status(401).json({
        success: false,
        message: 'Jeton de check-in invalide ou site introuvable.',
      });
    }

    // Mise à jour du statut à ACTIF et horodatage de présence
    const updatedSite = await prisma.site.update({
      where: { id: site.id },
      data: {
        statut: 'ACTIF',
        lastSeenAt: new Date(),
        ...(board ? { routerBoard: String(board).slice(0, 80) } : {}),
        ...(version ? { routerosVersion: String(version).slice(0, 40) } : {}),
        ...(uptime ? { uptime: String(uptime).slice(0, 40) } : {}),
      },
    });

    console.log(`[Checkin] Site active avec succes: ${site.nom} (${site.id})`);

    return res.json({
      success: true,
      message: 'Check-in validé. Le site est maintenant actif.',
      site: {
        id: updatedSite.id,
        nom: updatedSite.nom,
        statut: updatedSite.statut,
        lastSeenAt: updatedSite.lastSeenAt,
      },
    });
  } catch (error) {
    console.error('Erreur webhook checkin:', error);
    return res.status(500).json({ success: false, message: 'Erreur serveur lors du check-in.' });
  }
});

module.exports = router;
