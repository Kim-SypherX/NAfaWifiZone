const express = require('express');
const prisma = require('../config/database');
const authMiddleware = require('../middlewares/auth');
const roleGuard = require('../middlewares/roleGuard');
const { createTicket, createTicketsBatch, generateQrCodeDataUrl } = require('../services/ticketService');
const { acheterTicket, markTicketsAsPrinted } = require('../services/stockService');
const { accessibleSiteIds } = require('../services/accessService');

const router = express.Router();

/**
 * POST /tickets/generer
 * Génère un ticket WiFi en base de données et sur le Mikrotik rattaché
 * Accessible aux rôles AGENT, ADMIN et PROPRIETAIRE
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
    return res.status(error.status || 500).json({
      success: false,
      message: error.message || 'Erreur lors de la génération du ticket.',
    });
  }
});

/**
 * POST /tickets/generer-lot
 * Génère un lot de tickets pour un profil donné (ex: 5, 10, 20, 50, 100 tickets)
 * Accessible aux rôles PROPRIETAIRE, AGENT et ADMIN
 */
router.post('/generer-lot', authMiddleware, roleGuard(['AGENT', 'ADMIN', 'PROPRIETAIRE']), async (req, res) => {
  try {
    const {
      siteId,
      profilId,
      quantite = 10,
      modePaiement = 'ESPECES',
      creerVente = false,
      typeCode = 'NUMERIQUE',
      longueur = 6,
      prefixe = '',
      canalVente = 'EN_LIGNE',
      estImprime = false,
      typeTicket = 'STANDARD',
      beneficiaire = null,
      modeleFacturation = 'PACK_PREPAYE',
      redevanceNafavision = 0,
    } = req.body;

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
          return res.status(400).json({ success: false, message: 'Aucun site rattaché à votre compte.' });
        }
        effectiveSiteId = firstSite.id;
      }
    }

    if (!effectiveSiteId || !profilId) {
      return res.status(400).json({ success: false, message: 'siteId et profilId obligatoires.' });
    }

    if (modeleFacturation === 'COMMISSION_VENTE' && (estImprime || canalVente === 'PHYSIQUE')) {
      return res.status(400).json({
        success: false,
        message: "Impression refusée : L'impression papier et le canal physique sont formellement interdits pour le modèle 'Commission sur vente'. La vente en ligne est obligatoire pour la perception des commissions.",
      });
    }

    const result = await createTicketsBatch({
      siteId: effectiveSiteId,
      profilId,
      agentId: req.user.id,
      quantity: quantite,
      modePaiement,
      statut: 'DISPONIBLE',
      creerVente: Boolean(creerVente),
      typeCode,
      longueur,
      prefixe,
      canalVente: modeleFacturation === 'COMMISSION_VENTE' ? 'EN_LIGNE' : canalVente,
      estImprime: modeleFacturation === 'COMMISSION_VENTE' ? false : estImprime,
      typeTicket,
      beneficiaire,
      modeleFacturation,
      redevanceNafavision,
    });

    return res.status(201).json(result);
  } catch (error) {
    console.error('Erreur génération lot tickets:', error);
    return res.status(error.status || 500).json({
      success: false,
      message: error.message || 'Erreur lors de la génération du lot de tickets.',
    });
  }
});

/**
 * POST /tickets/marquer-imprimes
 * Marque un lot ou une plage de tickets comme imprimés (destinés à la vente physique)
 * Les retire automatiquement du stock réservé à la vente en ligne en libre-service
 */
router.post('/marquer-imprimes', authMiddleware, roleGuard(['AGENT', 'ADMIN', 'PROPRIETAIRE']), async (req, res) => {
  try {
    const { ticketIds } = req.body;
    if (!ticketIds || !Array.isArray(ticketIds) || ticketIds.length === 0) {
      return res.status(400).json({ success: false, message: 'Liste de ticketIds requise.' });
    }

    const siteIds = await accessibleSiteIds(req.user);
    const count = await markTicketsAsPrinted(ticketIds, siteIds ? { siteIds } : {});
    return res.json({
      success: true,
      message: `${count} ticket(s) marqué(s) comme imprimé(s) physique(s) et retiré(s) du stock en ligne.`,
      count,
    });
  } catch (error) {
    console.error('Erreur marquer-imprimes:', error);
    const isForbidden = error.message && error.message.includes('Impression refusée');
    return res.status(isForbidden ? 403 : 500).json({
      success: false,
      message: error.message || 'Erreur serveur.',
    });
  }
});

/**
 * POST /tickets/:id/vendre
 * Marque un ticket disponible comme vendu avec encaissement
 */
router.post('/:id/vendre', authMiddleware, roleGuard(['AGENT', 'ADMIN', 'PROPRIETAIRE']), async (req, res) => {
  try {
    const { id } = req.params;
    const { modePaiement = 'ESPECES' } = req.body;

    const ticket = await prisma.ticket.findUnique({
      where: { id },
      include: { profil: true, site: true },
    });

    const siteIds = await accessibleSiteIds(req.user);
    if (!ticket || (siteIds && !siteIds.includes(ticket.siteId))) {
      return res.status(404).json({ success: false, message: 'Ticket introuvable.' });
    }

    // Vente atomique : seul un ticket encore DISPONIBLE peut être vendu.
    // Deux caissiers qui encaissent le même ticket : le second est refusé.
    const now = new Date();
    const updated = await prisma.$transaction(async (tx) => {
      const claimed = await tx.ticket.updateMany({
        where: { id, statut: 'DISPONIBLE' },
        data: { statut: 'VENDU', modePaiement, dateVente: now, agentId: req.user.id, canalVente: 'PHYSIQUE' },
      });
      if (claimed.count !== 1) return null;
      await tx.vente.create({
        data: { ticketId: id, montant: ticket.profil.prix, siteId: ticket.siteId, agentId: req.user.id },
      });
      return tx.ticket.findUnique({ where: { id }, include: { profil: true, site: true } });
    });

    if (!updated) {
      return res.status(409).json({
        success: false,
        code: 'DEJA_VENDU',
        message: `Ce ticket n'est plus disponible (statut actuel : ${ticket.statut}). Il a déjà été vendu ou utilisé.`,
      });
    }

    return res.json({
      success: true,
      message: 'Ticket marqué comme vendu avec succès.',
      ticket: updated,
    });
  } catch (error) {
    console.error('Erreur vente ticket:', error);
    return res.status(500).json({ success: false, message: 'Erreur lors de la vente du ticket.' });
  }
});

/**
 * GET /tickets
 * Historique des tickets avec pagination, filtre par site, profil, statut ou recherche de code
 */
router.get('/', authMiddleware, async (req, res) => {
  try {
    const { siteId, profilId, limit = 50, page = 1, statut, q } = req.query;
    const take = parseInt(limit, 10);
    const skip = (parseInt(page, 10) - 1) * take;

    const where = {};

    // Restriction selon le rôle
    if (req.user.role === 'AGENT') {
      where.siteId = req.user.siteId;
    } else if (req.user.role === 'PROPRIETAIRE') {
      if (siteId) {
        where.siteId = siteId;
      } else {
        const proprioSites = await prisma.site.findMany({
          where: { proprietaireId: req.user.id },
          select: { id: true },
        });
        where.siteId = { in: proprioSites.map((s) => s.id) };
      }
    } else if (siteId) {
      where.siteId = siteId;
    }

    if (profilId) {
      where.profilId = profilId;
    }

    if (statut) {
      where.statut = statut;
    }

    if (q) {
      where.code = { contains: q };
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

/**
 * POST /tickets/acheter
 * ROUTE PUBLIQUE - Achat autonome en libre-service depuis le portail captif client
 * Prélève atomiquement un ticket DISPONIBLE dans le stock existant (verrouillage pessimiste)
 * Enregistre la vente et retourne le code ainsi que l'URL RouterOS pour connexion immédiate
 */
router.post('/acheter', async (req, res) => {
  // Sans preuve de paiement, cette route donnerait des tickets gratuits :
  // l'achat passe desormais par /paiements/initier (Orange Money confirme par SMS).
  if (!require('../config/demo').enabled) {
    return res.status(410).json({
      success: false,
      code: 'PAIEMENT_REQUIS',
      message: 'L\'achat se fait désormais par Orange Money : utilisez /paiements/initier.',
    });
  }
  try {
    const { siteId, profilId, clientMac, telephone, modePaiement = 'WAVE', linkLoginOnly } = req.body;

    if (!siteId || !profilId) {
      return res.status(400).json({
        success: false,
        message: 'siteId et profilId obligatoires.',
      });
    }

    const result = await acheterTicket({
      siteId,
      profilId,
      clientMac,
      telephone,
      modePaiement,
      linkLoginOnly,
    });

    return res.status(200).json(result);
  } catch (error) {
    console.error('Erreur achat ticket autonome:', error.message);
    return res.status(error.status || 500).json({
      success: false,
      code: error.code || 'ERREUR_ACHAT',
      message: error.message || 'Erreur lors de l\'achat du ticket.',
    });
  }
});

module.exports = router;
