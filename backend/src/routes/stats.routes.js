const express = require('express');
const prisma = require('../config/database');
const authMiddleware = require('../middlewares/auth');
const roleGuard = require('../middlewares/roleGuard');

const router = express.Router();

/**
 * GET /stats/globales
 * Statistiques sur l'ensemble de la plateforme (ADMIN uniquement)
 */
router.get('/globales', authMiddleware, roleGuard(['ADMIN']), async (req, res) => {
  try {
    const [
      totalSites,
      sitesActifs,
      sitesEnAttente,
      totalTickets,
      totalVentesAgg,
      recentVentes,
    ] = await Promise.all([
      prisma.site.count(),
      prisma.site.count({ where: { statut: 'ACTIF' } }),
      prisma.site.count({ where: { statut: 'EN_ATTENTE' } }),
      prisma.ticket.count(),
      prisma.vente.aggregate({
        _sum: { montant: true },
        _count: { id: true },
      }),
      prisma.vente.findMany({
        take: 10,
        orderBy: { date: 'desc' },
        include: {
          site: { select: { nom: true } },
          ticket: { select: { code: true, modePaiement: true } },
          agent: { select: { nom: true } },
        },
      }),
    ]);

    const totalRevenu = totalVentesAgg._sum.montant || 0;

    return res.json({
      success: true,
      stats: {
        totalSites,
        sitesActifs,
        sitesEnAttente,
        totalTickets,
        totalVentesCount: totalVentesAgg._count.id || 0,
        totalRevenu,
        recentVentes,
      },
    });
  } catch (error) {
    console.error('Erreur stats globales:', error);
    return res.status(500).json({ success: false, message: 'Erreur lors du calcul des statistiques.' });
  }
});

/**
 * GET /stats/site/:id
 * Statistiques détaillées d'un site spécifique (ADMIN ou PROPRIETAIRE du site)
 */
router.get('/site/:id', authMiddleware, async (req, res) => {
  try {
    const site = await prisma.site.findUnique({
      where: { id: req.params.id },
      include: {
        profils: true,
      },
    });

    if (!site) {
      return res.status(404).json({ success: false, message: 'Site introuvable.' });
    }

    if (req.user.role === 'PROPRIETAIRE' && site.proprietaireId !== req.user.id) {
      return res.status(403).json({ success: false, message: 'Accès non autorisé aux statistiques de ce site.' });
    }

    // Début de la journée actuelle pour les ventes du jour
    const startOfToday = new Date();
    startOfToday.setHours(0, 0, 0, 0);

    const [
      totalTickets,
      ventesTotalAgg,
      ventesAujourdhuiAgg,
      ticketsParProfil,
      dernieresVentes,
    ] = await Promise.all([
      prisma.ticket.count({ where: { siteId: site.id } }),
      prisma.vente.aggregate({
        where: { siteId: site.id },
        _sum: { montant: true },
        _count: { id: true },
      }),
      prisma.vente.aggregate({
        where: {
          siteId: site.id,
          date: { gte: startOfToday },
        },
        _sum: { montant: true },
        _count: { id: true },
      }),
      prisma.ticket.groupBy({
        by: ['profilId'],
        where: { siteId: site.id },
        _count: { id: true },
      }),
      prisma.vente.findMany({
        where: { siteId: site.id },
        take: 10,
        orderBy: { date: 'desc' },
        include: {
          ticket: { select: { code: true, modePaiement: true } },
          agent: { select: { nom: true } },
        },
      }),
    ]);

    // Associer le nom des profils au décompte
    const profilMap = new Map(site.profils.map((p) => [p.id, p]));
    const repartitionProfils = ticketsParProfil.map((item) => ({
      profilId: item.profilId,
      nom: profilMap.get(item.profilId)?.nom || 'Inconnu',
      prix: profilMap.get(item.profilId)?.prix || 0,
      count: item._count.id,
      chiffreAffaires: (profilMap.get(item.profilId)?.prix || 0) * item._count.id,
    }));

    return res.json({
      success: true,
      stats: {
        siteId: site.id,
        siteNom: site.nom,
        statut: site.statut,
        lastSeenAt: site.lastSeenAt,
        totalTickets,
        chiffreAffairesTotal: ventesTotalAgg._sum.montant || 0,
        chiffreAffairesAujourdhui: ventesAujourdhuiAgg._sum.montant || 0,
        ventesCountTotal: ventesTotalAgg._count.id || 0,
        ventesCountAujourdhui: ventesAujourdhuiAgg._count.id || 0,
        repartitionProfils,
        dernieresVentes,
      },
    });
  } catch (error) {
    console.error('Erreur stats site:', error);
    return res.status(500).json({ success: false, message: 'Erreur lors du calcul des statistiques du site.' });
  }
});

module.exports = router;
