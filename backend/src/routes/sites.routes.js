const express = require('express');
const crypto = require('crypto');
const prisma = require('../config/database');
const authMiddleware = require('../middlewares/auth');
const roleGuard = require('../middlewares/roleGuard');
const { generateKeyPair, allocateSubnetOctet, calculateTunnelIps } = require('../services/wireguardService');
const { pingRouter } = require('../services/mikrotikService');
const { generateOnboardingScript } = require('../services/onboardingService');
const stockService = require('../services/stockService');

const router = express.Router();

/**
 * GET /sites
 * Liste des sites (tous les sites pour ADMIN, sites personnels pour PROPRIETAIRE)
 */
router.get('/', authMiddleware, async (req, res) => {
  try {
    const where = {};
    if (req.user.role === 'PROPRIETAIRE') {
      where.proprietaireId = req.user.id;
    } else if (req.user.role === 'AGENT' && req.user.siteId) {
      where.id = req.user.siteId;
    }

    const sites = await prisma.site.findMany({
      where,
      include: {
        profils: { orderBy: [{ duree: 'asc' }, { prix: 'asc' }] },
        proprietaire: {
          select: { id: true, nom: true, email: true },
        },
        _count: {
          select: { tickets: true, ventes: true, users: true },
        },
      },
      orderBy: { createdAt: 'desc' },
    });

    return res.json({ success: true, sites });
  } catch (error) {
    console.error('Erreur liste sites:', error);
    return res.status(500).json({ success: false, message: 'Erreur lors de la récupération des sites.' });
  }
});

/**
 * GET /sites/:id
 * Détails d'un site spécifique
 */
router.get('/:id', authMiddleware, async (req, res) => {
  try {
    const site = await prisma.site.findUnique({
      where: { id: req.params.id },
      include: {
        profils: { orderBy: [{ duree: 'asc' }, { prix: 'asc' }] },
        proprietaire: {
          select: { id: true, nom: true, email: true },
        },
        users: {
          select: { id: true, nom: true, email: true, role: true },
        },
        _count: {
          select: { tickets: true, ventes: true },
        },
      },
    });

    if (!site) {
      return res.status(404).json({ success: false, message: 'Site introuvable.' });
    }

    // Vérification des droits d'accès
    if (req.user.role === 'PROPRIETAIRE' && site.proprietaireId !== req.user.id) {
      return res.status(403).json({ success: false, message: 'Accès interdit à ce site.' });
    }

    return res.json({ success: true, site });
  } catch (error) {
    return res.status(500).json({ success: false, message: 'Erreur serveur.' });
  }
});

/**
 * POST /sites/inscription
 * Inscription d'un nouveau site (Propriétaire ou Admin)
 * Crée le site en statut 'EN_ATTENTE', génère les clés WireGuard et les profils tarifaires
 */
router.post('/inscription', authMiddleware, roleGuard(['PROPRIETAIRE', 'ADMIN']), async (req, res) => {
  try {
    const { nom, adresse, profils = [], customLanIp } = req.body;

    if (!nom || nom.trim() === '') {
      return res.status(400).json({ success: false, message: 'Le nom du site est obligatoire.' });
    }

    // 1. Allocation d'un sous-réseau libre
    const subnetOctet = await allocateSubnetOctet();
    const tunnelIps = calculateTunnelIps(subnetOctet);

    // 2. Génération de la paire de clés WireGuard
    const { privateKey, publicKey } = generateKeyPair();

    // 3. Jeton de sécurité pour le webhook check-in
    const onboardingToken = crypto.randomBytes(24).toString('hex');

    // 4. Utilisateur API dédié pour le pilotage MikroTik
    const apiUser = 'nafa_api';
    const apiPassword = crypto.randomBytes(8).toString('hex');

    // 5. Déterminer le propriétaire (l'utilisateur courant ou un admin créant pour quelqu'un)
    const proprietaireId = req.body.proprietaireId || req.user.id;

    // 6. Création en base
    const site = await prisma.site.create({
      data: {
        nom: nom.trim(),
        adresse: adresse ? adresse.trim() : null,
        subnetOctet,
        mikrotikHost: tunnelIps.clientIpPlain,
        mikrotikUser: apiUser,
        mikrotikPassword: apiPassword,
        tunnelIp: tunnelIps.clientIp,
        wireguardPrivateKey: privateKey,
        wireguardPublicKey: publicKey,
        onboardingToken,
        statut: 'EN_ATTENTE',
        proprietaireId,
        profils: {
          create: profils.length > 0 ? profils.map((p) => ({
            nom: p.nom,
            duree: parseInt(p.duree, 10),
            debit: p.debit || '2M/2M',
            prix: parseFloat(p.prix),
          })) : [
            { nom: 'Pass 1 Heure', duree: 60, debit: '2M/2M', prix: 100 },
            { nom: 'Pass 3 Heures', duree: 180, debit: '2M/2M', prix: 250 },
            { nom: 'Pass 24 Heures', duree: 1440, debit: '3M/3M', prix: 500 },
            { nom: 'Pass 1 Mois', duree: 43200, debit: '10M/10M', prix: 10000 },
          ],
        },
      },
      include: {
        profils: true,
      },
    });

    return res.status(201).json({
      success: true,
      message: 'Site inscrit avec succès en attente de configuration Mikrotik.',
      site: {
        ...site,
        customLanIp: customLanIp ? customLanIp.trim() : null,
      },
    });
  } catch (error) {
    console.error('Erreur inscription site:', error);
    return res.status(500).json({
      success: false,
      message: error.message || 'Erreur lors de l\'inscription du site.',
    });
  }
});

/**
 * Vérifie que la station existe et que l'utilisateur a le droit de la modifier
 */
async function findManagedSite(siteId, user) {
  const site = await prisma.site.findUnique({ where: { id: siteId } });
  if (!site) {
    return { error: { status: 404, message: 'Site introuvable.' } };
  }
  if (user.role === 'PROPRIETAIRE' && site.proprietaireId !== user.id) {
    return { error: { status: 403, message: 'Accès interdit à ce site.' } };
  }
  return { site };
}

function validateProfilPayload(body) {
  const nom = typeof body.nom === 'string' ? body.nom.trim() : '';
  const duree = Number(body.duree);
  const debit = typeof body.debit === 'string' && body.debit.trim() !== '' ? body.debit.trim() : '2M/2M';
  const prix = Number(body.prix);

  if (!nom || nom.length > 100) {
    return { error: 'Le nom de la formule est obligatoire (100 caractères max).' };
  }
  if (!Number.isInteger(duree) || duree < 1 || duree > 525600) {
    return { error: 'La durée doit être un entier compris entre 1 et 525600 minutes.' };
  }
  if (!/^[0-9]+[kKmMgG]?\/[0-9]+[kKmMgG]?$/.test(debit)) {
    return { error: 'Format de débit invalide (ex. 2M/2M ou 512k/1M).' };
  }
  if (!Number.isFinite(prix) || prix < 0 || prix > 1000000) {
    return { error: 'Le prix doit être un montant valide entre 0 et 1 000 000 FCFA.' };
  }

  return { data: { nom, duree, debit, prix } };
}

async function listSortedProfils(siteId) {
  return prisma.profil.findMany({
    where: { siteId },
    orderBy: [{ duree: 'asc' }, { prix: 'asc' }],
  });
}

/**
 * PATCH /sites/:id
 * Met à jour les informations générales d'une station (nom, adresse)
 */
router.patch('/:id', authMiddleware, roleGuard(['PROPRIETAIRE', 'ADMIN']), async (req, res) => {
  try {
    const check = await findManagedSite(req.params.id, req.user);
    if (check.error) {
      return res.status(check.error.status).json({ success: false, message: check.error.message });
    }

    const nom = typeof req.body.nom === 'string' ? req.body.nom.trim() : check.site.nom;
    if (!nom || nom.length > 120) {
      return res.status(400).json({ success: false, message: 'Le nom de la station est obligatoire (120 caractères max).' });
    }

    const hasAdresse = Object.prototype.hasOwnProperty.call(req.body, 'adresse');
    const adresse = hasAdresse
      ? (typeof req.body.adresse === 'string' && req.body.adresse.trim() !== '' ? req.body.adresse.trim() : null)
      : check.site.adresse;

    const site = await prisma.site.update({
      where: { id: check.site.id },
      data: { nom, adresse },
      include: {
        profils: { orderBy: [{ duree: 'asc' }, { prix: 'asc' }] },
      },
    });

    return res.json({
      success: true,
      message: 'Informations de la station mises à jour.',
      site,
    });
  } catch (error) {
    console.error('Erreur mise à jour site:', error);
    return res.status(500).json({ success: false, message: 'Erreur lors de la mise à jour de la station.' });
  }
});

/**
 * POST /sites/:id/profils
 * Ajoute une nouvelle formule tarifaire à une station existante
 */
router.post('/:id/profils', authMiddleware, roleGuard(['PROPRIETAIRE', 'ADMIN']), async (req, res) => {
  try {
    const check = await findManagedSite(req.params.id, req.user);
    if (check.error) {
      return res.status(check.error.status).json({ success: false, message: check.error.message });
    }

    const parsed = validateProfilPayload(req.body || {});
    if (parsed.error) {
      return res.status(400).json({ success: false, message: parsed.error });
    }

    const profil = await prisma.profil.create({
      data: {
        ...parsed.data,
        siteId: check.site.id,
      },
    });

    const profils = await listSortedProfils(check.site.id);
    return res.status(201).json({
      success: true,
      message: 'Formule ajoutée avec succès.',
      profil,
      profils,
    });
  } catch (error) {
    console.error('Erreur ajout profil:', error);
    return res.status(500).json({ success: false, message: 'Erreur lors de l\'ajout de la formule.' });
  }
});

/**
 * PUT /sites/:id/profils/:profilId
 * Modifie une formule tarifaire existante (nom, durée, débit, prix)
 */
router.put('/:id/profils/:profilId', authMiddleware, roleGuard(['PROPRIETAIRE', 'ADMIN']), async (req, res) => {
  try {
    const check = await findManagedSite(req.params.id, req.user);
    if (check.error) {
      return res.status(check.error.status).json({ success: false, message: check.error.message });
    }

    const existant = await prisma.profil.findFirst({
      where: { id: req.params.profilId, siteId: check.site.id },
    });
    if (!existant) {
      return res.status(404).json({ success: false, message: 'Formule introuvable sur cette station.' });
    }

    const parsed = validateProfilPayload(req.body || {});
    if (parsed.error) {
      return res.status(400).json({ success: false, message: parsed.error });
    }

    const profil = await prisma.profil.update({
      where: { id: existant.id },
      data: parsed.data,
    });

    const profils = await listSortedProfils(check.site.id);
    return res.json({
      success: true,
      message: 'Formule mise à jour avec succès.',
      profil,
      profils,
    });
  } catch (error) {
    console.error('Erreur modification profil:', error);
    return res.status(500).json({ success: false, message: 'Erreur lors de la modification de la formule.' });
  }
});

/**
 * DELETE /sites/:id/profils/:profilId
 * Supprime une formule si aucun ticket ni paiement n'y est rattaché
 */
router.delete('/:id/profils/:profilId', authMiddleware, roleGuard(['PROPRIETAIRE', 'ADMIN']), async (req, res) => {
  try {
    const check = await findManagedSite(req.params.id, req.user);
    if (check.error) {
      return res.status(check.error.status).json({ success: false, message: check.error.message });
    }

    const existant = await prisma.profil.findFirst({
      where: { id: req.params.profilId, siteId: check.site.id },
    });
    if (!existant) {
      return res.status(404).json({ success: false, message: 'Formule introuvable sur cette station.' });
    }

    const [ticketCount, paiementCount] = await Promise.all([
      prisma.ticket.count({ where: { profilId: existant.id } }),
      prisma.paiement.count({ where: { profilId: existant.id } }),
    ]);

    if (ticketCount > 0 || paiementCount > 0) {
      return res.status(409).json({
        success: false,
        message: `Suppression impossible : ${ticketCount} ticket(s) et ${paiementCount} paiement(s) utilisent déjà cette formule. Modifiez-la à la place.`,
      });
    }

    await prisma.profil.delete({ where: { id: existant.id } });
    const profils = await listSortedProfils(check.site.id);
    return res.json({
      success: true,
      message: 'Formule supprimée.',
      profils,
    });
  } catch (error) {
    console.error('Erreur suppression profil:', error);
    return res.status(500).json({ success: false, message: 'Erreur lors de la suppression de la formule.' });
  }
});

/**
 * PATCH /sites/:id/statut
 * Mise à jour manuelle du statut d'un site (ADMIN uniquement)
 */
router.patch('/:id/statut', authMiddleware, roleGuard(['ADMIN']), async (req, res) => {
  try {
    const { statut } = req.body;
    if (!['EN_ATTENTE', 'ACTIF', 'DESACTIVE'].includes(statut)) {
      return res.status(400).json({ success: false, message: 'Statut invalide.' });
    }

    const site = await prisma.site.update({
      where: { id: req.params.id },
      data: { statut },
    });

    return res.json({
      success: true,
      message: `Statut du site mis à jour vers: ${statut}`,
      site,
    });
  } catch (error) {
    return res.status(500).json({ success: false, message: 'Erreur mise à jour statut.' });
  }
});

/**
 * POST /sites/:id/test-connexion
 * Teste la liaison API RouterOS avec le Mikrotik via le tunnel
 */
router.post('/:id/test-connexion', authMiddleware, async (req, res) => {
  try {
    const site = await prisma.site.findUnique({ where: { id: req.params.id } });
    if (!site) return res.status(404).json({ success: false, message: 'Site non trouvé.' });

    const host = site.mikrotikHost || (site.tunnelIp ? site.tunnelIp.split('/')[0] : null);
    const result = await pingRouter({
      host,
      port: site.mikrotikPort,
      user: site.mikrotikUser,
      password: site.mikrotikPassword,
    });

    if (result.online) {
      await prisma.site.update({
        where: { id: site.id },
        data: { lastSeenAt: new Date() },
      });
    }

    return res.json({ success: true, ...result });
  } catch (error) {
    return res.status(500).json({ success: false, message: 'Erreur lors du test de connexion.' });
  }
});

/**
 * GET /sites/:id/script-onboarding
 * Téléchargement ou affichage du script .rsc pour un site
 */
router.get('/:id/script-onboarding', authMiddleware, async (req, res) => {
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
    const customLanIp = req.query.customLanIp || req.body?.customLanIp;
    const rscContent = generateOnboardingScript({ ...site, ...(customLanIp ? { customLanIp } : {}) }, appUrl);

    if (req.query.download === 'true') {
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
});

/**
 * GET /sites/:id/profils-disponibles
 * ROUTE PUBLIQUE - Portail captif client WiFi
 * Retourne les informations du site et les profils tarifaires avec leur stock de tickets disponible
 */
router.get('/:id/profils-disponibles', async (req, res) => {
  try {
    const { id } = req.params;
    const result = await stockService.getSiteAvailableProfiles(id);
    return res.json(result);
  } catch (error) {
    console.error('Erreur profils disponibles:', error);
    return res.status(error.status || 500).json({
      success: false,
      message: error.message || 'Erreur lors de la récupération des forfaits disponibles.',
    });
  }
});

/**
 * GET /sites/:id/stock
 * ROUTE PROTÉGÉE - Suivi de stock pour le Propriétaire ou l'Admin
 * Retourne l'état détaillé du stock par profil avec détection de stock bas (< 10)
 */
router.get('/:id/stock', authMiddleware, roleGuard(['PROPRIETAIRE', 'ADMIN']), async (req, res) => {
  try {
    const { id } = req.params;

    if (req.user.role === 'PROPRIETAIRE') {
      const site = await prisma.site.findFirst({
        where: { id, proprietaireId: req.user.id },
      });
      // Si la DB est connectée et que le site n'appartient pas au propriétaire
      if (!site && !id.startsWith('site-proprio')) {
        return res.status(403).json({ success: false, message: 'Accès non autorisé à ce site.' });
      }
    }

    const result = await stockService.getSiteStockBreakdown(id);
    return res.json(result);
  } catch (error) {
    console.error('Erreur état stock site:', error);
    return res.status(error.status || 500).json({
      success: false,
      message: error.message || 'Erreur lors de la récupération du stock.',
    });
  }
});

module.exports = router;
