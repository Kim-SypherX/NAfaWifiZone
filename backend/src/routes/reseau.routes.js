const express = require('express');
const prisma = require('../config/database');
const authMiddleware = require('../middlewares/auth');
const roleGuard = require('../middlewares/roleGuard');
const radiusConfig = require('../config/radius');

/**
 * Vue "reseau" d'un proprietaire : toutes ses stations reliees en un seul tableau de bord.
 */
const router = express.Router();
const gestion = [authMiddleware, roleGuard(['PROPRIETAIRE', 'ADMIN'])];

// Le heartbeat du routeur part toutes les 5 min : au-dela de 12 min, la station est hors ligne
const ONLINE_WINDOW_MS = 12 * 60 * 1000;
const STOCK_BAS = 10;

function ownerFilter(req) {
  if (req.user.role === 'PROPRIETAIRE') return { proprietaireId: req.user.id };
  return req.query.proprietaireId ? { proprietaireId: String(req.query.proprietaireId) } : {};
}

function startOfDay(now) {
  const d = new Date(now);
  d.setHours(0, 0, 0, 0);
  return d;
}

/**
 * GET /reseau/apercu
 * Etat de chaque station + totaux + alertes (hors ligne, stock en ligne bas, roaming).
 */
router.get('/apercu', gestion, async (req, res) => {
  try {
    const now = new Date();
    const debutJour = startOfDay(now);
    const sites = await prisma.site.findMany({
      where: ownerFilter(req),
      select: {
        id: true, nom: true, adresse: true, statut: true, lastSeenAt: true,
        routerBoard: true, routerosVersion: true, uptime: true, subnetOctet: true,
        _count: { select: { equipements: true } },
      },
      orderBy: { nom: 'asc' },
    });
    const ids = sites.map((s) => s.id);
    if (ids.length === 0) {
      return res.json({ success: true, radiusActif: radiusConfig.enabled, totaux: null, sites: [], alertes: [] });
    }

    const staleBefore = new Date(now.getTime() - radiusConfig.staleSessionSeconds * 1000);
    const [ventesJour, stockEnLigne, sessions, roaming] = await Promise.all([
      prisma.vente.groupBy({
        by: ['siteId'],
        where: { siteId: { in: ids }, date: { gte: debutJour } },
        _count: { id: true },
        _sum: { montant: true },
      }),
      prisma.ticket.groupBy({
        by: ['siteId'],
        where: { siteId: { in: ids }, statut: 'DISPONIBLE', estImprime: false, canalVente: 'EN_LIGNE' },
        _count: { id: true },
      }),
      prisma.radiusSession.groupBy({
        by: ['siteId'],
        where: { siteId: { in: ids }, stoppedAt: null, lastUpdateAt: { gte: staleBefore } },
        _count: { id: true },
      }),
      // Tickets achetes sur une station et utilises sur une autre du meme reseau
      prisma.ticket.findMany({
        where: { siteId: { in: ids }, usedSiteId: { in: ids }, usedAt: { gte: debutJour } },
        select: { siteId: true, usedSiteId: true },
      }).then((rows) => rows.filter((r) => r.siteId !== r.usedSiteId).length),
    ]);

    const byId = (rows, field) => Object.fromEntries(rows.map((r) => [r.siteId, field(r)]));
    const ventesMap = byId(ventesJour, (r) => ({ nombre: r._count.id, montant: r._sum.montant || 0 }));
    const stockMap = byId(stockEnLigne, (r) => r._count.id);
    const sessionsMap = byId(sessions, (r) => r._count.id);

    const alertes = [];
    const stations = sites.map((s) => {
      const enLigne = Boolean(s.lastSeenAt) && now - new Date(s.lastSeenAt) < ONLINE_WINDOW_MS;
      const stock = stockMap[s.id] || 0;
      if (s.statut === 'ACTIF' && !enLigne) {
        alertes.push({ type: 'HORS_LIGNE', siteId: s.id, message: `${s.nom} ne répond plus${s.lastSeenAt ? ` depuis ${new Date(s.lastSeenAt).toLocaleString('fr-FR', { timeZone: 'Africa/Ouagadougou' })}` : ''}.` });
      }
      if (s.statut === 'ACTIF' && stock < STOCK_BAS) {
        alertes.push({ type: 'STOCK_BAS', siteId: s.id, message: `${s.nom} : plus que ${stock} ticket(s) en vente en ligne.` });
      }
      return {
        ...s,
        enLigne,
        equipements: s._count.equipements,
        ventesJour: ventesMap[s.id] || { nombre: 0, montant: 0 },
        stockEnLigne: stock,
        sessionsActives: sessionsMap[s.id] || 0,
      };
    });
    stations.forEach((s) => delete s._count);

    return res.json({
      success: true,
      radiusActif: radiusConfig.enabled,
      totaux: {
        stations: stations.length,
        enLigne: stations.filter((s) => s.enLigne).length,
        ventesJour: stations.reduce((a, s) => a + s.ventesJour.nombre, 0),
        chiffreJour: stations.reduce((a, s) => a + s.ventesJour.montant, 0),
        sessionsActives: stations.reduce((a, s) => a + s.sessionsActives, 0),
        ticketsRoamingJour: roaming,
      },
      sites: stations,
      alertes,
    });
  } catch (error) {
    console.error('Erreur aperçu réseau:', error);
    return res.status(500).json({ success: false, message: 'Erreur lors du chargement du réseau.' });
  }
});

/**
 * POST /reseau/profils/synchroniser
 * body: { sourceSiteId, cibleSiteIds? }
 * Aligne les forfaits (nom, duree, debit, prix) de toutes les stations sur une station modele :
 * un client paie le meme prix partout et son ticket a le meme sens sur tout le reseau.
 */
router.post('/profils/synchroniser', gestion, async (req, res) => {
  try {
    const { sourceSiteId, cibleSiteIds } = req.body;
    const filtre = ownerFilter(req);
    const reseau = await prisma.site.findMany({ where: filtre, select: { id: true, nom: true } });
    const reseauIds = reseau.map((s) => s.id);
    if (!reseauIds.includes(sourceSiteId)) {
      return res.status(404).json({ success: false, message: 'Station modèle introuvable.' });
    }
    const cibles = (Array.isArray(cibleSiteIds) && cibleSiteIds.length ? cibleSiteIds : reseauIds)
      .filter((id) => id !== sourceSiteId && reseauIds.includes(id));

    const modeles = await prisma.profil.findMany({ where: { siteId: sourceSiteId } });
    const resultat = [];
    for (const siteId of cibles) {
      const existants = await prisma.profil.findMany({ where: { siteId } });
      let crees = 0;
      let majs = 0;
      await prisma.$transaction(async (tx) => {
        for (const m of modeles) {
          const meme = existants.find((p) => p.nom.trim().toLowerCase() === m.nom.trim().toLowerCase());
          const data = { nom: m.nom, duree: m.duree, debit: m.debit, prix: m.prix };
          if (meme) {
            await tx.profil.update({ where: { id: meme.id }, data });
            majs++;
          } else {
            await tx.profil.create({ data: { ...data, siteId } });
            crees++;
          }
        }
      });
      resultat.push({ siteId, nom: reseau.find((s) => s.id === siteId).nom, crees, misAJour: majs });
    }

    return res.json({
      success: true,
      message: `${modeles.length} forfait(s) alignés sur ${resultat.length} station(s).`,
      resultat,
      note: radiusConfig.enabled
        ? 'Débit et durée sont appliqués par le RADIUS central dès la prochaine connexion.'
        : 'Sans RADIUS, retéléchargez et réimportez le script de chaque station pour mettre à jour ses profils hotspot.',
    });
  } catch (error) {
    console.error('Erreur synchronisation profils:', error);
    return res.status(500).json({ success: false, message: 'Erreur lors de la synchronisation des forfaits.' });
  }
});

module.exports = router;
