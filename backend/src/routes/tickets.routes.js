const express = require('express');
const prisma = require('../config/database');
const authMiddleware = require('../middlewares/auth');
const roleGuard = require('../middlewares/roleGuard');
const { createTicket, generateQrCodeDataUrl } = require('../services/ticketService');

const router = express.Router();

/**
 * POST /tickets/generer
 * Génère un ticket WiFi en base de données et sur le Mikrotik rattaché
 * Accessible aux rôles AGENT et ADMIN
 */
router.post('/generer', authMiddleware, roleGuard(['AGENT', 'ADMIN', 'PROPRIETAIRE']), async (req, res) => {
  try {
    const { siteId, profilId, modePaiement = 'ESPECES' } = req.body;

    let effectiveSiteId = siteId;

    if (req.user.role === 'AGENT') {
      effectiveSiteId = req.user.siteId;
    } else if (req.user.role === 'PROPRIETAIRE') {
      if (siteId) {
        const site = await prisma.site.findFirst({
          where: { id: siteId, proprietaireId: req.user.id },
        });
        if (!site) {
          return res.status(403).json({ success: false, message: 'Ce site ne vous appartient pas.' });
        }
        effectiveSiteId = site.id;
      } else {
        const firstSite = await prisma.site.findFirst({
          where: { proprietaireId: req.user.id },
          orderBy: { createdAt: 'desc' },
        });
        if (!firstSite) {
          return res.status(400).json({ success: false, message: 'Aucun site rattaché à votre compte propriétaire.' });
        }
        effectiveSiteId = firstSite.id;
      }
    }

    if (!effectiveSiteId) {
      return res.status(400).json({ success: false, message: 'siteId requis pour générer un ticket.' });
    }

    if (!profilId) {
      return res.status(400).json({ success: false, message: 'profilId requis pour générer un ticket.' });
    }

    const ticket = await createTicket({
      siteId: effectiveSiteId,
      profilId,
      agentId: req.user.id,
      modePaiement,
    });

    return res.status(201).json({
      success: true,
      message: 'Ticket généré avec succès.',
      ticket,
    });
  } catch (error) {
    console.error('Erreur génération ticket:', error);
    return res.status(500).json({
      success: false,
      message: error.message || 'Erreur lors de la génération du ticket.',
    });
  }
});

/**
 * GET /tickets
 * Historique des tickets avec pagination et filtre par site/agent
 */
router.get('/', authMiddleware, async (req, res) => {
  try {
    const { siteId, limit = 50, page = 1, statut } = req.query;
    const take = parseInt(limit, 10);
    const skip = (parseInt(page, 10) - 1) * take;

    const where = {};

    // Restriction selon le rôle
    if (req.user.role === 'AGENT') {
      where.siteId = req.user.siteId;
      where.agentId = req.user.id;
    } else if (req.user.role === 'PROPRIETAIRE') {
      // Filtrer sur les sites du propriétaire
      const proprioSites = await prisma.site.findMany({
        where: { proprietaireId: req.user.id },
        select: { id: true },
      });
      where.siteId = { in: proprioSites.map((s) => s.id) };
    } else if (siteId) {
      where.siteId = siteId;
    }

    if (statut) {
      where.statut = statut;
    }

    const [tickets, total] = await Promise.all([
      prisma.ticket.findMany({
        where,
        take,
        skip,
        orderBy: { createdAt: 'desc' },
        include: {
          profil: true,
          agent: {
            select: { id: true, nom: true, email: true },
          },
          site: {
            select: { id: true, nom: true },
          },
          vente: true,
        },
      }),
      prisma.ticket.count({ where }),
    ]);

    return res.json({
      success: true,
      tickets,
      pagination: {
        total,
        page: parseInt(page, 10),
        limit: take,
        pages: Math.ceil(total / take),
      },
    });
  } catch (error) {
    console.error('Erreur récupération tickets:', error);
    return res.status(500).json({ success: false, message: 'Erreur lors de la récupération des tickets.' });
  }
});

/**
 * GET /tickets/:id
 * Détails d'un ticket avec son QR code en Data URL
 */
router.get('/:id', authMiddleware, async (req, res) => {
  try {
    const ticket = await prisma.ticket.findUnique({
      where: { id: req.params.id },
      include: {
        profil: true,
        site: true,
        agent: { select: { id: true, nom: true } },
        vente: true,
      },
    });

    if (!ticket) {
      return res.status(404).json({ success: false, message: 'Ticket introuvable.' });
    }

    const qrCodeDataUrl = await generateQrCodeDataUrl(ticket.code);

    return res.json({
      success: true,
      ticket: {
        ...ticket,
        qrCodeDataUrl,
      },
    });
  } catch (error) {
    return res.status(500).json({ success: false, message: 'Erreur serveur.' });
  }
});

module.exports = router;
