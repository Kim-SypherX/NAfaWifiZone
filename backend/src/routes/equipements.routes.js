const express = require('express');
const prisma = require('../config/database');
const authMiddleware = require('../middlewares/auth');
const roleGuard = require('../middlewares/roleGuard');
const { CATALOGUE, ROLES } = require('../config/equipementsCatalog');
const { findModele } = require('../config/equipementsCatalog');
const equipementService = require('../services/equipementService');
const autoConfigService = require('../services/autoConfigAntenneService');
const { addIpBindingBypass } = require('../services/mikrotikService');
const { loadAccessibleSite } = require('../services/accessService');
const { normalizeMac } = require('../services/radiusService');

const router = express.Router();
const gestion = [authMiddleware, roleGuard(['PROPRIETAIRE', 'ADMIN'])];

function routerHost(site) {
  return site.mikrotikHost || (site.tunnelIp ? site.tunnelIp.split('/')[0] : null);
}

function fail(res, error, fallback) {
  if (!error.status) console.error(fallback, error);
  return res.status(error.status || 500).json({ success: false, message: error.status ? error.message : fallback });
}

/**
 * GET /equipements/catalogue
 * Modeles pris en charge (MikroTik, Ubiquiti, TP-Link, Tenda, Comfast) et roles possibles.
 */
router.get('/catalogue', authMiddleware, (req, res) => {
  res.json({ success: true, catalogue: CATALOGUE.filter((m) => m.type !== 'ROUTEUR'), routeurs: CATALOGUE.filter((m) => m.type === 'ROUTEUR'), roles: ROLES });
});

/**
 * GET /equipements?siteId=...
 */
router.get('/', gestion, async (req, res) => {
  try {
    const site = await loadAccessibleSite(req.user, req.query.siteId);
    const equipements = await prisma.equipement.findMany({
      where: { siteId: site.id },
      include: { lienSite: { select: { id: true, nom: true } } },
      orderBy: { createdAt: 'asc' },
    });
    return res.json({
      success: true,
      site: { id: site.id, nom: site.nom, routerBoard: site.routerBoard, routerosVersion: site.routerosVersion },
      equipements: equipements.map((e) => ({ ...e, modeleInfo: findModele(e.modele) })),
    });
  } catch (error) {
    return fail(res, error, 'Erreur lors de la récupération des équipements.');
  }
});

/**
 * POST /equipements
 * body: { siteId, modele, nom, role: AP_HOTSPOT | PTP_EMETTEUR, mac?, lienSiteId?, ssid? }
 * Attribue l'IP de gestion, la cle du lien, exempte l'equipement du portail sur le routeur
 * et renvoie directement la configuration a appliquer.
 */
router.post('/', gestion, async (req, res) => {
  try {
    const { siteId, modele, nom, role = 'AP_HOTSPOT', mac, lienSiteId, ssid, port } = req.body;
    const site = await loadAccessibleSite(req.user, siteId);

    const info = findModele(modele);
    if (!info || info.type === 'ROUTEUR') {
      return res.status(400).json({ success: false, message: 'Modèle d\'antenne inconnu.' });
    }
    if (!['AP_HOTSPOT', 'PTP_EMETTEUR'].includes(role)) {
      return res.status(400).json({ success: false, message: 'Rôle invalide (AP_HOTSPOT ou PTP_EMETTEUR).' });
    }
    if (role === 'PTP_EMETTEUR' && info.type !== 'PTP') {
      return res.status(400).json({ success: false, message: `${info.modele} n'est pas une antenne de lien point-à-point.` });
    }

    let lienSite = null;
    if (role === 'PTP_EMETTEUR') {
      if (!lienSiteId || lienSiteId === site.id) {
        return res.status(400).json({ success: false, message: 'Choisissez le site distant à relier.' });
      }
      lienSite = await loadAccessibleSite(req.user, lienSiteId);
    }

    const cleanMac = mac ? normalizeMac(mac) : null;
    if (mac && !cleanMac) {
      return res.status(400).json({ success: false, message: 'Adresse MAC invalide.' });
    }

    const existants = await prisma.equipement.findMany({ where: { siteId: site.id } });
    const { ipGestion } = equipementService.allocateIp(site, existants, role);

    const equipement = await prisma.equipement.create({
      data: {
        siteId: site.id,
        modele,
        nom: String(nom || info.modele).slice(0, 60),
        role,
        mac: cleanMac,
        ipGestion,
        ssid: ssid ? String(ssid).slice(0, 32) : null,
        lienSiteId: lienSite ? lienSite.id : null,
        lienCle: role === 'PTP_EMETTEUR' ? equipementService.generateLinkKey() : null,
      },
    });

    // Cote routeur : l'antenne ne doit jamais etre bloquee par le portail captif
    let synchro = { synced: false, reason: 'Lien radio : pas de passage par le portail.' };
    if (role === 'AP_HOTSPOT') {
      synchro = await addIpBindingBypass({
        host: routerHost(site),
        port: site.mikrotikPort,
        user: site.mikrotikUser,
        password: site.mikrotikPassword,
        address: ipGestion,
        mac: cleanMac,
        comment: `Nafa ${equipement.nom}`,
      });
      if (synchro.synced) {
        await prisma.equipement.update({ where: { id: equipement.id }, data: { synchroRouteur: true } });
        equipement.synchroRouteur = true;
      }
    }

    const configuration = equipementService.buildConfiguration({ equipement, site, lienSite, port });
    return res.status(201).json({ success: true, equipement, configuration, synchroRouteur: synchro });
  } catch (error) {
    if (error.code === 'P2002') {
      return res.status(409).json({ success: false, message: 'Cette IP de gestion vient d\'être attribuée : réessayez.' });
    }
    return fail(res, error, 'Erreur lors de l\'ajout de l\'équipement.');
  }
});

/**
 * GET /equipements/:id/configuration?port=ether4
 */
router.get('/:id/configuration', gestion, async (req, res) => {
  try {
    const equipement = await prisma.equipement.findUnique({ where: { id: req.params.id } });
    if (!equipement) return res.status(404).json({ success: false, message: 'Équipement introuvable.' });
    const site = await loadAccessibleSite(req.user, equipement.siteId);
    const lienSite = equipement.lienSiteId
      ? await prisma.site.findUnique({ where: { id: equipement.lienSiteId } })
      : null;
    const configuration = equipementService.buildConfiguration({ equipement, site, lienSite, port: req.query.port });
    return res.json({ success: true, equipement, configuration });
  } catch (error) {
    return fail(res, error, 'Erreur lors de la génération de la configuration.');
  }
});

async function chargerEquipement(req) {
  const equipement = await prisma.equipement.findUnique({ where: { id: req.params.id } });
  if (!equipement) throw Object.assign(new Error('Équipement introuvable.'), { status: 404 });
  const site = await loadAccessibleSite(req.user, equipement.siteId);
  const lienSite = equipement.lienSiteId
    ? await prisma.site.findUnique({ where: { id: equipement.lienSiteId } })
    : null;
  return { equipement, site, lienSite };
}

/**
 * POST /equipements/:id/auto-configurer
 * body: { cote?: EMETTEUR | RECEPTEUR, port?: "ether3", login?, motDePasse?, ipActuelle? }
 * Antenne Ubiquiti airOS ou OpenWrt (Wavlink, NC-link) branchee sur le routeur du site : la plateforme la configure en SSH.
 * Pour un lien, configurer les deux antennes ici (l'une apres l'autre) avant de les poser.
 */
router.post('/:id/auto-configurer', gestion, async (req, res) => {
  try {
    const { equipement, site, lienSite } = await chargerEquipement(req);
    const { cote, port, login, motDePasse, ipActuelle } = req.body || {};
    const autres = await prisma.equipement.findMany({ where: { siteId: site.id }, select: { ipGestion: true } });

    const r = await autoConfigService.autoConfigurer({
      equipement,
      site,
      lienSite,
      cote: cote ? String(cote).toUpperCase() : null,
      port: port ? String(port) : null,
      login: login ? String(login) : null,
      motDePasse: motDePasse != null ? String(motDePasse) : null,
      ipActuelle: ipActuelle ? String(ipActuelle).trim() : null,
      ipsConnues: autres.map((e) => e.ipGestion).filter(Boolean),
    });

    const autoConfig = { ...(equipement.autoConfig || {}), [r.cote]: { date: new Date().toISOString(), firmware: r.firmware, ip: r.ipFinale } };
    await prisma.equipement.update({
      where: { id: equipement.id },
      data: { autoConfig, adminLogin: r.login, adminMotDePasse: r.motDePasse },
    });

    const suite = r.cote === 'EMETTEUR'
      ? 'Débranchez cette antenne, branchez l\'antenne réceptrice et lancez sa configuration.'
      : r.cote === 'RECEPTEUR'
        ? 'Les deux antennes sont prêtes : posez-les et branchez-les comme indiqué dans la fiche, puis alignez-les.'
        : 'Laissez l\'antenne branchée : elle redémarre (environ 1 min), puis cliquez sur « Vérifier ».';
    return res.json({
      success: true,
      message: `Antenne configurée (${r.firmware || r.pilote}). Elle redémarre avec l'adresse ${r.ipFinale}.`,
      suite,
      resultat: r,
    });
  } catch (error) {
    return res.status(error.status || 500).json({
      success: false,
      code: error.code,
      message: error.status ? error.message : 'Erreur lors de la configuration automatique.',
      secours: 'Vous pouvez toujours configurer l\'antenne à la main avec la fiche.',
    });
  }
});

/**
 * POST /equipements/:id/verifier { cote? }
 * Ping depuis le routeur du site vers l'adresse finale de l'antenne.
 */
router.post('/:id/verifier', gestion, async (req, res) => {
  try {
    const { equipement, site, lienSite } = await chargerEquipement(req);
    const cote = req.body?.cote ? String(req.body.cote).toUpperCase() : 'EMETTEUR';
    const { ipFinale } = autoConfigService.reglagesPour({ equipement, site, lienSite, cote: equipement.role === 'AP_HOTSPOT' ? null : cote });
    const r = await autoConfigService.verifier({ site, ip: ipFinale });
    return res.json({ success: true, ip: ipFinale, ...r });
  } catch (error) {
    return fail(res, error, 'Erreur lors de la vérification de l\'antenne.');
  }
});

/**
 * DELETE /equipements/:id
 */
router.delete('/:id', gestion, async (req, res) => {
  try {
    const equipement = await prisma.equipement.findUnique({ where: { id: req.params.id } });
    if (!equipement) return res.status(404).json({ success: false, message: 'Équipement introuvable.' });
    await loadAccessibleSite(req.user, equipement.siteId);
    await prisma.equipement.delete({ where: { id: equipement.id } });
    return res.json({ success: true, message: 'Équipement retiré.' });
  } catch (error) {
    return fail(res, error, 'Erreur lors de la suppression.');
  }
});

module.exports = router;
