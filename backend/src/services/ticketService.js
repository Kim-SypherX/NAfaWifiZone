const crypto = require('crypto');
const QRCode = require('qrcode');
const prisma = require('../config/database');
const mikrotikService = require('./mikrotikService');
const { slugify } = require('./onboardingService');
const { addTicketsToInMemoryStore } = require('./stockService');
const radiusConfig = require('../config/radius');
const demoConfig = require('../config/demo');
const codeService = require('./codeService');

/**
 * Un ticket est pousse comme utilisateur hotspot local uniquement sans RADIUS,
 * ou pour les tickets FAMILLE (acces permanent propre a une station).
 */
function shouldPushToLocalRouter(typeTicket = 'STANDARD') {
  return !radiusConfig.enabled || typeTicket === 'FAMILLE';
}

/**
 * Génère UN code (sans vérification d'unicité en base : utiliser generateUniqueCodes
 * de codeService pour tout code destiné à être enregistré).
 */
function generateSecureCode(options = 6) {
  const opts = typeof options === 'number'
    ? { length: options }
    : {
      length: options?.length || options?.longueur,
      type: options?.type || options?.typeCode,
      prefix: options?.prefix || options?.prefixe,
    };
  return codeService.randomCode(codeService.normalizeOptions(opts));
}

/**
 * Génère un QR Code au format Data URL (base64 PNG)
 */
async function generateQrCodeDataUrl(content) {
  try {
    return await QRCode.toDataURL(content, {
      errorCorrectionLevel: 'M',
      margin: 2,
      scale: 6,
      color: {
        dark: '#1e1b4b',
        light: '#ffffff',
      },
    });
  } catch (error) {
    console.error('Erreur génération QR Code:', error);
    return null;
  }
}

/**
 * Génère un nouveau ticket, l'enregistre en base et le synchronise avec le Mikrotik
 */
async function createTicket({ siteId, profilId, agentId, modePaiement = 'ESPECES', typeCode = 'NUMERIQUE', longueur = 6, prefixe = '' }) {
  // 1. Récupération du site et du profil
  const [site, profil] = await Promise.all([
    prisma.site.findUnique({ where: { id: siteId } }),
    prisma.profil.findUnique({ where: { id: profilId } }),
  ]);

  if (!site) throw Object.assign(new Error('Site introuvable.'), { status: 404 });
  if (!profil || profil.siteId !== site.id) {
    throw Object.assign(new Error('Profil introuvable pour ce site.'), { status: 404 });
  }

  // 2. Code unique (vérifié en base) puis ticket + vente dans UNE transaction
  const expiresAt = new Date(Date.now() + profil.duree * 60 * 1000);
  let ticket;
  for (let attempt = 0; ; attempt++) {
    const { codes } = await codeService.generateUniqueCodes(prisma, 1, {
      type: typeCode, length: longueur, prefix: prefixe,
    });
    try {
      ticket = await prisma.$transaction(async (tx) => {
        const created = await tx.ticket.create({
          data: {
            code: codes[0],
            profilId,
            siteId,
            agentId,
            modePaiement,
            statut: 'ACTIF',
            dateVente: new Date(),
            canalVente: 'PHYSIQUE',
            expiresAt,
          },
          include: {
            profil: true,
            site: { select: { id: true, nom: true } },
          },
        });
        await tx.vente.create({
          data: { ticketId: created.id, montant: profil.prix, siteId, agentId },
        });
        return created;
      });
      break;
    } catch (err) {
      // Course avec une autre génération simultanée : on retire un code
      if (codeService.isUniqueViolation(err) && attempt < 3) continue;
      throw err;
    }
  }
  const { code } = ticket;

  // 6. Synchronisation avec le Mikrotik (asynchrone)
  const host = site.mikrotikHost || (site.tunnelIp ? site.tunnelIp.split('/')[0] : null);
  if (host && shouldPushToLocalRouter('STANDARD')) {
    mikrotikService.addHotspotUser({
      host,
      port: site.mikrotikPort,
      user: site.mikrotikUser,
      password: site.mikrotikPassword,
      code,
      profile: slugify(profil.nom),
      limitUptimeMinutes: profil.duree,
    }).catch((err) => {
      console.warn(`[Mikrotik] Impossible de pousser l'utilisateur ${code}:`, err.message);
    });
  }

  // 7. Génération du QR Code
  const qrCodeDataUrl = await generateQrCodeDataUrl(code);

  return {
    ticket,
    qrCode: qrCodeDataUrl,
  };
}

/**
 * Génère un lot de tickets pour un profil donné (ex: 5, 10, 20, 50, 100, 300 tickets)
 * Pré-générés pour le stock (statut DISPONIBLE) ou avec vente directe immédiate
 */
async function createTicketsBatch({
  siteId,
  profilId,
  agentId,
  quantity = 1,
  modePaiement = 'ESPECES',
  statut = 'DISPONIBLE',
  creerVente = false,
  typeCode = 'NUMERIQUE',
  longueur = 6,
  prefixe = '',
  canalVente = 'EN_LIGNE', // 'EN_LIGNE' ou 'PHYSIQUE'
  estImprime = false,
  typeTicket = 'STANDARD', // 'STANDARD', 'FAMILLE', 'FIDELITE_CLIENT', 'BONUS_NAFAVISION'
  beneficiaire = null,
  modeleFacturation = 'PACK_PREPAYE', // 'PACK_PREPAYE', 'COMMISSION_VENTE', 'GRATUIT'
  redevanceNafavision = 0,
}) {
  // Supporte jusqu'à 1000 tickets par lot (ex: 300 tickets)
  const quantiteReelle = Math.min(Math.max(parseInt(quantity, 10) || 1, 1), 1000);

  let site = null;
  let profil = null;
  let dbAvailable = true;

  try {
    [site, profil] = await Promise.all([
      prisma.site.findUnique({ where: { id: siteId } }),
      prisma.profil.findUnique({ where: { id: profilId } }),
    ]);
  } catch (err) {
    // Sans base, aucun ticket réel ne peut être émis : on refuse (sauf démonstration)
    if (!demoConfig.enabled) {
      const e = new Error('Base de données indisponible : génération impossible. Réessayez dans un instant.');
      e.status = 503;
      throw e;
    }
    console.warn('[createTicketsBatch] DEMO_MODE : base injoignable, tickets non persistés.');
    dbAvailable = false;
    site = { id: siteId, nom: 'WiFi Zone Station' };
    profil = { id: profilId, nom: 'Pass WiFi', prix: 100, duree: 60, debit: '2M/2M' };
  }

  if (!site) {
    const e = new Error('Site introuvable.');
    e.status = 404;
    throw e;
  }
  if (!profil || profil.siteId !== undefined && profil.siteId !== site.id) {
    const e = new Error('Profil introuvable pour ce site.');
    e.status = 404;
    throw e;
  }

  // Si c'est un ticket famille ou fidélité, il est gratuit (0 FCFA de redevance NafaVision)
  const isSpecial = typeTicket === 'FAMILLE' || typeTicket === 'FIDELITE_CLIENT' || typeTicket === 'BONUS_NAFAVISION';
  const effectiveModeleFacturation = isSpecial ? 'GRATUIT' : modeleFacturation;
  const valeurFaciale = isSpecial ? 0 : profil.prix;
  const valeurTotaleStock = quantiteReelle * (profil.prix || 0);

  // Pour le modèle COMMISSION_VENTE, l'impression physique et le canal physique sont STRICTEMENT INTERDITS
  // pour garantir que les tickets ne sont vendus qu'en ligne (Mobile Money) et que la commission est perçue
  let effectiveCanalVente = canalVente;
  let effectiveEstImprime = estImprime;
  if (effectiveModeleFacturation === 'COMMISSION_VENTE') {
    effectiveCanalVente = 'EN_LIGNE';
    effectiveEstImprime = false;
  }

  // Calcul du montant NafaVision pour le pack (ex: 45% pour un pack prépayé)
  let partNafavisionPack = 0;
  if (!isSpecial && effectiveModeleFacturation === 'PACK_PREPAYE') {
    partNafavisionPack = redevanceNafavision > 0 ? redevanceNafavision : Math.round(valeurTotaleStock * 0.45);
  }

  // Bonus fidélité NafaVision : si pack prépayé >= 200 tickets, NafaVision offre 10 tickets bonus
  const bonusTicketsCount = (!isSpecial && effectiveModeleFacturation === 'PACK_PREPAYE' && quantiteReelle >= 200) ? 10 : 0;
  const totalCount = quantiteReelle + bonusTicketsCount;
  const host = site.mikrotikHost || (site.tunnelIp ? site.tunnelIp.split('/')[0] : null);
  const now = new Date();
  // Un ticket vendu tout de suite démarre maintenant ; un ticket en stock démarre à sa 1re connexion
  const expiresAt = creerVente ? new Date(now.getTime() + (profil.duree || 60) * 60 * 1000) : null;
  const lotId = `lot_${now.getTime().toString(36)}_${crypto.randomBytes(3).toString('hex')}`;
  const canalPersiste = effectiveEstImprime ? 'PHYSIQUE' : effectiveCanalVente;

  let tickets = [];
  let codeLength = parseInt(longueur, 10) || 6;
  let lengthRaised = false;

  if (dbAvailable) {
    for (let attempt = 0; ; attempt++) {
      const gen = await codeService.generateUniqueCodes(prisma, totalCount, {
        type: typeCode, length: longueur, prefix: prefixe,
      });
      codeLength = gen.length;
      lengthRaised = gen.lengthRaised;

      const rows = gen.codes.map((code, i) => ({
        code,
        profilId,
        siteId,
        agentId,
        lotId,
        modePaiement: creerVente ? modePaiement : null,
        statut: creerVente ? 'ACTIF' : statut,
        dateVente: creerVente ? now : null,
        expiresAt,
        canalVente: canalPersiste,
        estImprime: Boolean(effectiveEstImprime),
        typeTicket: i >= quantiteReelle ? 'BONUS_NAFAVISION' : typeTicket,
        beneficiaire,
      }));

      try {
        tickets = await prisma.$transaction(async (tx) => {
          await tx.ticket.createMany({ data: rows });
          const created = await tx.ticket.findMany({
            where: { lotId },
            include: { profil: true, site: { select: { id: true, nom: true } } },
            orderBy: { createdAt: 'asc' },
          });
          if (creerVente) {
            await tx.vente.createMany({
              data: created.map((t) => ({
                ticketId: t.id,
                montant: t.typeTicket === 'STANDARD' ? profil.prix : 0,
                siteId,
                agentId,
              })),
            });
          }
          return created;
        }, { timeout: 30000 });
        break;
      } catch (err) {
        if (codeService.isUniqueViolation(err) && attempt < 3) continue;
        throw err;
      }
    }
    // Préserve l'ordre de génération (bonus en dernier)
    const order = new Map(tickets.map((t) => [t.code, t]));
    tickets = [...order.values()].sort((a, b) => (a.typeTicket === 'BONUS_NAFAVISION') - (b.typeTicket === 'BONUS_NAFAVISION'));
  } else {
    // Mode démonstration uniquement (DEMO_MODE=true) : tickets non persistés
    for (let i = 0; i < totalCount; i++) {
      const code = generateSecureCode({ type: typeCode, length: longueur, prefix: prefixe });
      tickets.push({
        id: `t-${now.getTime()}-${code}`,
        code, profilId, siteId, lotId,
        statut: creerVente ? 'ACTIF' : statut,
        modePaiement: creerVente ? modePaiement : null,
        expiresAt,
        createdAt: now,
        canalVente: canalPersiste,
        estImprime: Boolean(effectiveEstImprime),
        typeTicket: i >= quantiteReelle ? 'BONUS_NAFAVISION' : typeTicket,
        beneficiaire,
        profil,
        site: { id: site.id, nom: site.nom },
      });
    }
  }

  for (const ticket of tickets) {
    const itemTypeTicket = ticket.typeTicket;
    const isBonusTicket = itemTypeTicket === 'BONUS_NAFAVISION' && typeTicket !== 'BONUS_NAFAVISION';
    ticket.modeleFacturation = effectiveModeleFacturation;
    ticket.canBePrinted = effectiveModeleFacturation !== 'COMMISSION_VENTE';
    ticket.redevanceNafavision = isSpecial || isBonusTicket ? 0 : Math.round(partNafavisionPack / quantiteReelle);

    // Synchronisation RouterOS asynchrone si le routeur est joignable
    if (host && shouldPushToLocalRouter(itemTypeTicket)) {
      const mikrotikProfileName = itemTypeTicket === 'FAMILLE' ? 'famille' : slugify(profil.nom);
      mikrotikService.addHotspotUser({
        host,
        port: site.mikrotikPort || 8728,
        user: site.mikrotikUser || 'nafa_api',
        password: site.mikrotikPassword || '',
        code: ticket.code,
        profile: mikrotikProfileName,
        limitUptimeMinutes: itemTypeTicket === 'FAMILLE' ? 0 : profil.duree,
        comment: `Nafa [${itemTypeTicket}] ${beneficiaire || ''}`.trim(),
      }).catch((err) => console.warn(`[Mikrotik] Synchro user ${ticket.code} échouée:`, err.message));
    }
  }

  if (!dbAvailable) addTicketsToInMemoryStore(tickets);

  return {
    success: true,
    totalCrees: tickets.length,
    quantiteDemandee: quantiteReelle,
    bonusOfferts: bonusTicketsCount,
    valeurTotale: valeurTotaleStock,
    partNafavision: partNafavisionPack,
    margeProprietaire: valeurTotaleStock - partNafavisionPack,
    modeleFacturation: effectiveModeleFacturation,
    canalVente: effectiveCanalVente,
    canBePrinted: effectiveModeleFacturation !== 'COMMISSION_VENTE',
    typeTicket,
    beneficiaire,
    lotId,
    longueurCode: codeLength,
    longueurRelevee: lengthRaised,
    ...(lengthRaised ? {
      avertissement: `Longueur des codes portée à ${codeLength} caractères : trop de tickets en circulation pour une longueur plus courte sans risque de codes devinés.`,
    } : {}),
    profil: {
      id: profil.id,
      nom: profil.nom,
      prix: profil.prix,
      duree: profil.duree,
      debit: profil.debit,
    },
    site: {
      id: site.id,
      nom: site.nom,
    },
    tickets,
  };
}

module.exports = {
  generateSecureCode,
  generateQrCodeDataUrl,
  createTicket,
  createTicketsBatch,
};
