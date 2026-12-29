const prisma = require('../config/database');
const mikrotikService = require('./mikrotikService');
const { slugify } = require('./onboardingService');
const radiusConfig = require('../config/radius');
const demoConfig = require('../config/demo');
const paiementConfig = require('../config/paiement');

// Magasin en mémoire pour le mode résilient / hors-ligne ou démo
const inMemoryStock = {
  sites: {
    'site-proprio-1': {
      id: 'site-proprio-1',
      nom: 'NABYOURE WIFI ZONE',
      statut: 'ACTIF',
      mikrotikHost: '10.99.10.2',
    },
    'site-proprio-2': {
      id: 'site-proprio-2',
      nom: 'WiFi Zone Marché Kermel',
      statut: 'ACTIF',
      mikrotikHost: '10.99.16.2',
    },
  },
  profils: [
    { id: 'p-1', siteId: 'site-proprio-1', nom: 'Pass 1 Heure', duree: 60, debit: '2M/2M', prix: 100 },
    { id: 'p-2', siteId: 'site-proprio-1', nom: 'Pass 2 Heures', duree: 120, debit: '2M/2M', prix: 175 },
    { id: 'p-3', siteId: 'site-proprio-1', nom: 'Pass 3 Heures', duree: 180, debit: '3M/3M', prix: 250 },
    { id: 'p-4', siteId: 'site-proprio-1', nom: 'Pass 5 Heures', duree: 300, debit: '3M/3M', prix: 350 },
    { id: 'p-5', siteId: 'site-proprio-1', nom: 'Pass 8 Heures', duree: 480, debit: '4M/4M', prix: 450 },
    { id: 'p-6', siteId: 'site-proprio-1', nom: 'Pass 12 Heures', duree: 720, debit: '4M/4M', prix: 500 },
    { id: 'p-7', siteId: 'site-proprio-1', nom: 'Pass 24 Heures', duree: 1440, debit: '5M/5M', prix: 700 },
    { id: 'p-8', siteId: 'site-proprio-1', nom: 'Pass 3 Jours', duree: 4320, debit: '8M/8M', prix: 1500 },
    { id: 'p-9', siteId: 'site-proprio-1', nom: 'Pass 7 Jours', duree: 10080, debit: '10M/10M', prix: 2500 },
    { id: 'p-10', siteId: 'site-proprio-1', nom: 'Pass 1 Mois', duree: 43200, debit: '10M/10M', prix: 10000 },
  ],
  tickets: [], // Array of ticket objects
  ventes: [],
};

// Initialisation du stock en mémoire avec quelques tickets disponibles par défaut
function initSampleTickets() {
  if (inMemoryStock.tickets.length > 0) return;

  const sampleProfils = inMemoryStock.profils;
  const siteId = 'site-proprio-1';

  sampleProfils.forEach((prof) => {
    // 25 tickets disponibles par profil
    for (let i = 1; i <= 25; i++) {
      const code = `${Math.floor(100000 + Math.random() * 900000)}`;
      inMemoryStock.tickets.push({
        id: `t-mem-${prof.id}-${i}`,
        code,
        profilId: prof.id,
        siteId,
        statut: 'DISPONIBLE',
        modePaiement: null,
        clientMac: null,
        dateVente: null,
        createdAt: new Date(),
        updatedAt: new Date(),
        profil: prof,
      });
    }
  });
}

initSampleTickets();

/**
 * Enregistre des tickets générés dans le magasin résilient
 */
function addTicketsToInMemoryStore(ticketsList) {
  if (!Array.isArray(ticketsList)) return;
  ticketsList.forEach((t) => {
    inMemoryStock.tickets.push(t);
  });
}

/**
 * Marque une liste de tickets comme imprimés (destinés à la vente physique au comptoir)
 * Retire automatiquement ces tickets de la vente en ligne en libre-service
 */
async function markTicketsAsPrinted(ticketIds, scope = {}) {
  if (!Array.isArray(ticketIds) || ticketIds.length === 0) return 0;
  const ids = ticketIds.map(String);

  // Le modèle COMMISSION_VENTE interdit l'impression (tickets en mémoire de démo)
  const forbiddenInMemory = inMemoryStock.tickets.some(
    (item) => (ids.includes(item.id) || ids.includes(item.code)) && item.modeleFacturation === 'COMMISSION_VENTE'
  );
  if (forbiddenInMemory) {
    throw new Error("Impression refusée : Les tickets configurés sous le modèle 'Commission sur vente' ne peuvent pas être imprimés. Vente en ligne obligatoire pour le prélèvement des commissions.");
  }

  inMemoryStock.tickets.forEach((t) => {
    if (ids.includes(t.id) || ids.includes(t.code)) {
      t.estImprime = true;
      t.canalVente = 'PHYSIQUE';
    }
  });

  // Persistance : un ticket imprimé sort DÉFINITIVEMENT du stock en ligne,
  // sinon il pourrait être vendu deux fois (au comptoir ET sur le portail).
  const { count } = await prisma.ticket.updateMany({
    where: {
      OR: [{ id: { in: ids } }, { code: { in: ids } }],
      ...(scope.siteIds ? { siteId: { in: scope.siteIds } } : {}),
    },
    data: { estImprime: true, canalVente: 'PHYSIQUE' },
  });
  return count;
}

/**
 * Récupère les profils disponibles pour un site donné (public, pour le portail captif)
 * Retourne le stock disponible réel RÉSERVÉ À LA VENTE EN LIGNE (exclut les tickets imprimés)
 */
async function getSiteAvailableProfiles(siteId) {
  let site = null;
  let profilsWithStock = [];

  try {
    site = await prisma.site.findUnique({
      where: { id: siteId },
      include: {
        profils: true,
      },
    });

    // En test local (/connexion sans siteId ou bouton de simulation 'site-proprio-1'),
    // selectionner automatiquement une station active disposant de tickets en ligne.
    if (!site && (!siteId || siteId === 'site-proprio-1' || siteId === 'default')) {
      site = await prisma.site.findFirst({
        where: {
          statut: 'ACTIF',
          tickets: {
            some: { statut: 'DISPONIBLE', estImprime: false, canalVente: 'EN_LIGNE' },
          },
        },
        include: { profils: true },
        orderBy: { createdAt: 'desc' },
      });
      if (!site) {
        site = await prisma.site.findFirst({
          where: { statut: 'ACTIF', profils: { some: {} } },
          include: { profils: true },
          orderBy: { createdAt: 'desc' },
        });
      }
    }

    if (site) {
      // Comptage réel des tickets DISPONIBLE par profil
      const counts = await prisma.ticket.groupBy({
        by: ['profilId'],
        where: {
          siteId: site.id,
          statut: 'DISPONIBLE',
          estImprime: false,
          canalVente: 'EN_LIGNE',
        },
        _count: { id: true },
      });

      const countMap = {};
      counts.forEach((c) => {
        countMap[c.profilId] = c._count.id;
      });

      profilsWithStock = site.profils.map((p) => {
        const stockEnLigne = countMap[p.id] || 0;

        return {
          id: p.id,
          nom: p.nom,
          duree: p.duree,
          debit: p.debit,
          prix: p.prix,
          stockDisponible: stockEnLigne,
          disponible: stockEnLigne > 0,
        };
      });

      return {
        success: true,
        paiementMode: paiementConfig.sirapayEnabled ? 'SIRAPAY' : 'ORANGE_MONEY_SMS',
        site: {
          id: site.id,
          nom: site.nom,
          adresse: site.adresse,
          statut: site.statut,
        },
        profils: profilsWithStock,
      };
    }
  } catch (err) {
    if (!demoConfig.enabled) throw err;
    console.warn('[getSiteAvailableProfiles] DEMO_MODE : base injoignable, stock fictif.', err.message);
  }

  if (!demoConfig.enabled) {
    const e = new Error('Site introuvable.');
    e.status = 404;
    throw e;
  }

  // Fallback mode résilient
  const memSite = inMemoryStock.sites[siteId] || {
    id: siteId,
    nom: 'WiFi Zone Dakar Plateau',
    statut: 'ACTIF',
  };

  const memProfils = inMemoryStock.profils.filter((p) => p.siteId === siteId || !p.siteId || siteId.startsWith('site-proprio'));

  profilsWithStock = memProfils.map((p) => {
    // FILTRE STRICT : uniquement tickets NON imprimés et destinés à la vente en ligne
    const stockEnLigne = inMemoryStock.tickets.filter(
      (t) => (t.profilId === p.id || t.profil?.id === p.id) 
        && t.statut === 'DISPONIBLE'
        && !t.estImprime
        && (t.canalVente === 'EN_LIGNE' || !t.canalVente)
    ).length;

    return {
      id: p.id,
      nom: p.nom,
      duree: p.duree,
      debit: p.debit,
      prix: p.prix,
      stockDisponible: stockEnLigne,
      disponible: stockEnLigne > 0,
    };
  });

  return {
    success: true,
    paiementMode: paiementConfig.sirapayEnabled ? 'SIRAPAY' : 'ORANGE_MONEY_SMS',
    site: {
      id: memSite.id,
      nom: memSite.nom,
      statut: memSite.statut || 'ACTIF',
    },
    profils: profilsWithStock,
  };
}

/**
 * Récupère le stock détaillé par profil pour un site (espace Propriétaire/Admin)
 * Détecte si le stock est bas (< 10 tickets disponibles)
 */
async function getSiteStockBreakdown(siteId) {
  let site = null;
  let breakdown = [];

  try {
    site = await prisma.site.findUnique({
      where: { id: siteId },
      include: {
        profils: true,
      },
    });

    if (site) {
      for (const profil of site.profils) {
        const [total, disponible, disponibleEnLigne, vendu, actif, expire] = await Promise.all([
          prisma.ticket.count({ where: { siteId, profilId: profil.id } }),
          prisma.ticket.count({ where: { siteId, profilId: profil.id, statut: 'DISPONIBLE' } }),
          prisma.ticket.count({ where: { siteId, profilId: profil.id, statut: 'DISPONIBLE', estImprime: false, canalVente: 'EN_LIGNE' } }),
          prisma.ticket.count({ where: { siteId, profilId: profil.id, statut: 'VENDU' } }),
          prisma.ticket.count({ where: { siteId, profilId: profil.id, statut: 'ACTIF' } }),
          prisma.ticket.count({ where: { siteId, profilId: profil.id, statut: 'EXPIRE' } }),
        ]);

        breakdown.push({
          profilId: profil.id,
          nomProfil: profil.nom,
          prix: profil.prix,
          duree: profil.duree,
          debit: profil.debit,
          total,
          disponible,
          disponibleEnLigne,
          disponiblePhysique: disponible - disponibleEnLigne,
          vendu,
          actif,
          expire,
          alerteStockBas: disponibleEnLigne < 10,
        });
      }

      const totalDisponible = breakdown.reduce((acc, b) => acc + b.disponible, 0);
      const totalVendu = breakdown.reduce((acc, b) => acc + b.vendu, 0);

      return {
        success: true,
        site: { id: site.id, nom: site.nom },
        totalEnLigne: breakdown.reduce((acc, b) => acc + b.disponibleEnLigne, 0),
        totalPhysique: breakdown.reduce((acc, b) => acc + b.disponiblePhysique, 0),
        totalStockDisponible: totalDisponible,
        totalVendu,
        stocks: breakdown,
      };
    }
  } catch (err) {
    if (!demoConfig.enabled) throw err;
    console.warn('[getSiteStockBreakdown] DEMO_MODE : base injoignable, stock fictif.', err.message);
  }

  if (!demoConfig.enabled) {
    const e = new Error('Site introuvable.');
    e.status = 404;
    throw e;
  }

    // Fallback résilient
    const memProfils = inMemoryStock.profils.filter((p) => p.siteId === siteId || !p.siteId || siteId.startsWith('site-proprio'));

    breakdown = memProfils.map((p) => {
      const ticketsForP = inMemoryStock.tickets.filter((t) => t.profilId === p.id || t.profil?.id === p.id);
      const total = ticketsForP.length;
      const disponible = ticketsForP.filter((t) => t.statut === 'DISPONIBLE').length;
      const disponibleEnLigne = ticketsForP.filter((t) => t.statut === 'DISPONIBLE' && !t.estImprime && (t.canalVente === 'EN_LIGNE' || !t.canalVente)).length;
      const disponiblePhysique = ticketsForP.filter((t) => t.statut === 'DISPONIBLE' && (t.estImprime || t.canalVente === 'PHYSIQUE')).length;
      const vendu = ticketsForP.filter((t) => t.statut === 'VENDU').length;
      const actif = ticketsForP.filter((t) => t.statut === 'ACTIF').length;
      const expire = ticketsForP.filter((t) => t.statut === 'EXPIRE').length;

      return {
        profilId: p.id,
        nomProfil: p.nom,
        prix: p.prix,
        duree: p.duree,
        debit: p.debit,
        total,
        disponible,
        disponibleEnLigne,
        disponiblePhysique,
        vendu,
        actif,
        expire,
        alerteStockBas: disponibleEnLigne < 10,
      };
    });

    const allSiteTickets = inMemoryStock.tickets.filter((t) => t.siteId === siteId || siteId.startsWith('site-proprio'));
    const totalEnLigne = allSiteTickets.filter((t) => t.statut === 'DISPONIBLE' && !t.estImprime && (t.canalVente === 'EN_LIGNE' || !t.canalVente)).length;
    const totalPhysique = allSiteTickets.filter((t) => t.statut === 'DISPONIBLE' && (t.estImprime || t.canalVente === 'PHYSIQUE')).length;
    const totalFamilleFidelite = allSiteTickets.filter((t) => t.typeTicket && t.typeTicket !== 'STANDARD').length;

    return {
      success: true,
      site: { id: siteId, nom: 'WiFi Zone Station' },
      totalStockDisponible: breakdown.reduce((acc, b) => acc + b.disponible, 0),
      totalEnLigne,
      totalPhysique,
      totalFamilleFidelite,
      totalVendu: breakdown.reduce((acc, b) => acc + b.vendu, 0),
      stocks: breakdown,
    };
  }

/**
 * Achat sécurisé et atomique d'un ticket en libre-service
 * Prélève un ticket existant en statut DISPONIBLE strictement réservé à la vente EN LIGNE (jamais imprimé)
 */
async function acheterTicket({ siteId, profilId, clientMac, telephone, modePaiement = 'WAVE', linkLoginOnly }) {
  if (!siteId || !profilId) {
    const error = new Error('siteId et profilId obligatoires.');
    error.status = 400;
    throw error;
  }

  const cleanMac = clientMac ? clientMac.trim().toUpperCase() : null;
  const now = new Date();

  try {
    // 1. Transaction atomique Prisma avec verrouillage de ligne FOR UPDATE
    const purchaseResult = await prisma.$transaction(async (tx) => {
      // 1 ticket DISPONIBLE, jamais imprimé, verrouillé : deux achats simultanés
      // ne peuvent pas obtenir le même code (SKIP LOCKED : le second prend le suivant).
      let ticketToBuy = null;
      const rows = await tx.$queryRaw`
        SELECT id, code, profilId, siteId
        FROM Ticket
        WHERE siteId = ${siteId} AND profilId = ${profilId} AND statut = 'DISPONIBLE'
          AND estImprime = false AND canalVente = 'EN_LIGNE'
        ORDER BY createdAt ASC
        LIMIT 1
        FOR UPDATE SKIP LOCKED
      `;
      if (rows && rows.length > 0) ticketToBuy = rows[0];

      if (!ticketToBuy) {
        const outErr = new Error('STOCK_EPUISE');
        outErr.status = 409;
        outErr.code = 'STOCK_EPUISE';
        throw outErr;
      }

      // Mise à jour conditionnelle : DISPONIBLE -> VENDU (échoue si déjà pris)
      const claimed = await tx.ticket.updateMany({
        where: { id: ticketToBuy.id, statut: 'DISPONIBLE', estImprime: false },
        data: { statut: 'VENDU' },
      });
      if (claimed.count !== 1) {
        const raceErr = new Error('STOCK_EPUISE');
        raceErr.status = 409;
        raceErr.code = 'STOCK_EPUISE';
        throw raceErr;
      }
      const updatedTicket = await tx.ticket.update({
        where: { id: ticketToBuy.id },
        data: {
          statut: 'VENDU',
          dateVente: now,
          clientMac: cleanMac,
          modePaiement,
        },
        include: {
          profil: true,
          site: true,
        },
      });

      // Enregistrement de la vente
      await tx.vente.create({
        data: {
          ticketId: updatedTicket.id,
          montant: updatedTicket.profil.prix,
          siteId: updatedTicket.siteId,
        },
      });

      return updatedTicket;
    });

    // 2. Synchronisation MikroTik si routeur joignable
    const site = purchaseResult.site;
    const profil = purchaseResult.profil;
    const host = site.mikrotikHost || (site.tunnelIp ? site.tunnelIp.split('/')[0] : null);

    if (host && !radiusConfig.enabled) {
      mikrotikService.addHotspotUser({
        host,
        port: site.mikrotikPort || 8728,
        user: site.mikrotikUser || 'nafa_api',
        password: site.mikrotikPassword || '',
        code: purchaseResult.code,
        profile: slugify(profil.nom),
        limitUptimeMinutes: profil.duree,
        macAddress: cleanMac || undefined,
        comment: `Vente en ligne ${modePaiement} ${cleanMac || ''} ${telephone || ''}`.trim(),
      }).catch((err) => console.warn(`[Mikrotik] addHotspotUser échoué pour ${purchaseResult.code}:`, err.message));
    }

    // 3. Construction de l'URL de connexion automatique captive
    const loginBase = linkLoginOnly || (host ? `http://${host}/login` : 'http://10.10.1.1/login');
    const autoLoginUrl = `${loginBase}?username=${encodeURIComponent(purchaseResult.code)}&password=${encodeURIComponent(purchaseResult.code)}`;

    const partNafavision = Math.round((profil.prix || 0) * 0.40);

    return {
      success: true,
      message: 'Ticket acheté avec succès !',
      ticket: {
        id: purchaseResult.id,
        code: purchaseResult.code,
        statut: 'VENDU',
        nomProfil: profil.nom,
        duree: profil.duree,
        debit: profil.debit,
        prix: profil.prix,
        redevanceNafavision: partNafavision,
        margeProprietaire: (profil.prix || 0) - partNafavision,
        canalVente: 'EN_LIGNE',
        estImprime: false,
        clientMac: cleanMac,
        dateVente: purchaseResult.dateVente || now,
        modePaiement,
      },
      loginUrl: autoLoginUrl,
      code: purchaseResult.code,
      instructions: `Cliquez sur « Me connecter à Internet » ou saisissez le code ${purchaseResult.code} sur votre portail WiFi.`,
    };
  } catch (err) {
    if (err.code === 'STOCK_EPUISE' || err.status === 409) {
      const error = new Error('Désolé, ce forfait est actuellement en rupture de stock sur ce site.');
      error.status = 409;
      error.code = 'STOCK_EPUISE';
      throw error;
    }

    // Hors démonstration, on ne "vend" jamais un ticket qui n'existe pas en base
    if (!demoConfig.enabled) {
      console.error('[acheterTicket] Échec transaction:', err.message);
      const e = new Error('Service momentanément indisponible. Aucun montant ne doit être débité : réessayez.');
      e.status = 503;
      e.code = 'SERVICE_INDISPONIBLE';
      throw e;
    }

    // Mode démonstration en mémoire : ticket non imprimé et destiné à la vente en ligne
    const ticketIdx = inMemoryStock.tickets.findIndex(
      (t) => (t.profilId === profilId || t.profil?.id === profilId) 
        && t.statut === 'DISPONIBLE'
        && !t.estImprime
        && (t.canalVente === 'EN_LIGNE' || !t.canalVente)
    );

    if (ticketIdx === -1) {
      const outErr = new Error('Désolé, ce forfait est actuellement en rupture de stock sur ce site.');
      outErr.status = 409;
      outErr.code = 'STOCK_EPUISE';
      throw outErr;
    }

    // Atomiquement passer en VENDU
    const ticket = inMemoryStock.tickets[ticketIdx];
    ticket.statut = 'VENDU';
    ticket.dateVente = now;
    ticket.clientMac = cleanMac;
    ticket.modePaiement = modePaiement;

    const profil = ticket.profil || inMemoryStock.profils.find((p) => p.id === profilId) || {
      id: profilId,
      nom: 'Pass WiFi',
      duree: 60,
      debit: '2M/2M',
      prix: 100,
    };

    inMemoryStock.ventes.push({
      id: `v-mem-${Date.now()}`,
      ticketId: ticket.id,
      montant: profil.prix,
      siteId,
      date: now,
    });

    const loginBase = linkLoginOnly || 'http://10.10.1.1/login';
    const autoLoginUrl = `${loginBase}?username=${encodeURIComponent(ticket.code)}&password=${encodeURIComponent(ticket.code)}`;
    const partNafavision = Math.round((profil.prix || 0) * 0.40);

    return {
      success: true,
      message: 'Ticket acheté avec succès !',
      ticket: {
        id: ticket.id,
        code: ticket.code,
        statut: 'VENDU',
        nomProfil: profil.nom,
        duree: profil.duree,
        debit: profil.debit,
        prix: profil.prix,
        redevanceNafavision: partNafavision,
        margeProprietaire: (profil.prix || 0) - partNafavision,
        canalVente: 'EN_LIGNE',
        estImprime: false,
        clientMac: cleanMac,
        dateVente: now,
        modePaiement,
      },
      loginUrl: autoLoginUrl,
      code: ticket.code,
      instructions: `Cliquez sur « Me connecter à Internet » ou saisissez le code ${ticket.code} sur votre portail WiFi.`,
    };
  }
}

module.exports = {
  getSiteAvailableProfiles,
  getSiteStockBreakdown,
  acheterTicket,
  addTicketsToInMemoryStore,
  markTicketsAsPrinted,
};
