const crypto = require('crypto');
const { EventEmitter } = require('events');
const defaultPrisma = require('../config/database');
const paiementConfig = require('../config/paiement');
const radiusConfig = require('../config/radius');
const mikrotikService = require('./mikrotikService');
const sirapayClient = require('./sirapayClient');
const { slugify } = require('./onboardingService');
const { parseOrangeMoneySms, normalizePhone, isAllowedSender, fingerprint } = require('./smsParser');

/**
 * Service de paiement Mobile Money du portail captif :
 *
 *  Mode A — SiraPay (prioritaire des que SIRAPAY_API_KEY est definie) :
 *    1. initier   : reserve un ticket (30 min), cree le paiement sur POST /v1/paiements,
 *                   et renvoie `lienPaiement` (https://pay.sirapay.cloud/p/...).
 *    2. webhook   : POST /paiements/sirapay/webhook verifie SiraPay-Signature (HMAC-SHA256
 *                   sur le corps brut + tolerance 5 min) puis confirme ou libere le ticket.
 *    3. consultation API : GET /v1/paiements/{id} lors du suivi / retour du client, ce qui
 *                   garantit la livraison meme en developpement local sans webhook public.
 *
 *  Mode B — Repli Orange Money USSD + passerelle SMS (si SIRAPAY_API_KEY est vide).
 *
 * Toutes les fonctions acceptent `db` et `now` pour rester testables.
 */

const STATUTS_RATTRAPABLES = ['EN_ATTENTE', 'EXPIRE', 'ANNULE'];

// Anti-rafale sur GET /v1/paiements/{id} (limite SiraPay : 10 appels/s)
const dernieresConsultationsSirapay = new Map();
const INTERVALLE_SYNC_SIRAPAY_MS = 2500;

// Previent instantanement les portails en attente (long-polling) qu'un paiement a change d'etat
const evenements = new EventEmitter();
evenements.setMaxListeners(0);

function notifier(paiement) {
  if (paiement?.jeton) evenements.emit(`paiement:${paiement.jeton}`, paiement.statut);
}

/**
 * Attend qu'un paiement change d'etat (confirme, annule, expire, a rembourser) au plus `ms` ms.
 * @returns {Promise<boolean>} true si un evenement est arrive, false au bout du delai
 */
function attendreChangement(jeton, ms, signal) {
  return new Promise((resolve) => {
    const nom = `paiement:${jeton}`;
    let fini = false;
    const terminer = (val) => {
      if (fini) return;
      fini = true;
      clearTimeout(timer);
      evenements.removeListener(nom, onEvent);
      if (signal) signal.removeEventListener('abort', onAbort);
      resolve(val);
    };
    const onEvent = () => terminer(true);
    const onAbort = () => terminer(false);
    const timer = setTimeout(() => terminer(false), ms);
    evenements.on(nom, onEvent);
    if (signal) signal.addEventListener('abort', onAbort);
  });
}

function httpError(status, message, code) {
  return Object.assign(new Error(message), { status, code });
}

function modeActif() {
  const sirapayEnabled = paiementConfig.sirapayEnabled;
  return {
    fournisseur: sirapayEnabled ? 'SIRAPAY' : 'ORANGE_MONEY_SMS',
    sirapayEnabled,
    modeTest: sirapayEnabled ? paiementConfig.sirapay.apiKey.startsWith('sk_test_') : false,
  };
}

function ussdFor(montant) {
  const m = Math.round(montant);
  const ussd = `*144*10*${paiementConfig.merchantCode}*${m}#`;
  return { ussd, telUri: `tel:${ussd.replace(/#/g, '%23')}` };
}

function newReference() {
  // 6 caracteres sans ambiguite, a citer au gerant en cas de reclamation
  const chars = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
  return [...crypto.randomBytes(6)].map((b) => chars[b % chars.length]).join('');
}

function newSirapayReference(now = new Date()) {
  // Unique par application, 1..100 caracteres parmi [A-Za-z0-9._-]
  const stamp = Math.floor(now.getTime() / 1000).toString(36).toUpperCase();
  return `NAFA-${stamp}-${newReference()}`;
}

/**
 * Construit une url_retour propre (sans fragment #) conforme aux regles SiraPay
 * et conservant le contexte du portail captif MikroTik.
 */
function construireUrlRetour({ urlRetour, jeton, siteId, clientMac, linkLoginOnly, linkOrig }, apiKey = paiementConfig.sirapay.apiKey) {
  const estModeTest = String(apiKey || '').startsWith('sk_test_');
  const appUrl = (process.env.APP_URL || 'http://localhost:3000').trim().replace(/\/+$/, '');
  const fallbackLocal = `${appUrl}/paiements/sirapay/retour/${encodeURIComponent(jeton)}`;

  let candidate = String(urlRetour || '').trim();
  if (!candidate) {
    const cfgClient = paiementConfig.clientAppUrl;
    const appEstLocale = /^http:\/\/(localhost|127\.0\.0\.1|192\.168\.|10\.|172\.)/i.test(appUrl);
    const clientEstDistantParDefaut = cfgClient === 'https://client.nafawifi.com';
    candidate = (estModeTest && appEstLocale && clientEstDistantParDefaut) ? fallbackLocal : cfgClient;
  }

  let parsed;
  try {
    parsed = new URL(candidate);
  } catch (_) {
    parsed = new URL(estModeTest ? fallbackLocal : paiementConfig.clientAppUrl);
  }

  // En production SiraPay exige https://
  if (!estModeTest && parsed.protocol !== 'https:') {
    parsed = new URL(paiementConfig.clientAppUrl);
  }

  // Jamais de fragment # dans url_retour : SiraPay y ajoute ?sirapay_paiement=...&sirapay_statut=...
  parsed.hash = '';
  parsed.searchParams.delete('sirapay_paiement');
  parsed.searchParams.delete('sirapay_statut');
  parsed.searchParams.delete('reference');
  parsed.searchParams.set('jeton', jeton);
  if (siteId) parsed.searchParams.set('siteId', siteId);
  if (clientMac) parsed.searchParams.set('mac', clientMac);
  if (linkLoginOnly) parsed.searchParams.set('linkLoginOnly', linkLoginOnly);
  if (linkOrig) parsed.searchParams.set('linkOrig', linkOrig);

  return parsed.toString();
}

/**
 * Reserve un ticket DISPONIBLE en ligne, sans collision possible entre deux clients.
 */
async function reserverTicket(tx, siteId, profilId) {
  for (let i = 0; i < 3; i++) {
    const rows = await tx.$queryRaw`
      SELECT id FROM Ticket
      WHERE siteId = ${siteId} AND profilId = ${profilId} AND statut = 'DISPONIBLE'
        AND estImprime = false AND canalVente = 'EN_LIGNE'
      ORDER BY createdAt ASC
      LIMIT 1
      FOR UPDATE SKIP LOCKED
    `;
    if (!rows || rows.length === 0) return null;
    const claimed = await tx.ticket.updateMany({
      where: { id: rows[0].id, statut: 'DISPONIBLE' },
      data: { statut: 'RESERVE' },
    });
    if (claimed.count === 1) return rows[0].id;
  }
  return null;
}

function loginUrlFor(paiement, ticket) {
  const site = ticket.site || {};
  const host = site.mikrotikHost || (site.tunnelIp ? site.tunnelIp.split('/')[0] : null);
  const base = paiement.linkLoginOnly || (host ? `http://${host}/login` : null);
  if (!base) return null;
  return `${base}?username=${encodeURIComponent(ticket.code)}&password=${encodeURIComponent(ticket.code)}`;
}

/**
 * Libere immediatement le ticket reserve lorsqu'un paiement est annule ou expire.
 */
async function libererReservation(paiementId, nouveauStatut = 'ANNULE', db = defaultPrisma) {
  const statutCible = nouveauStatut === 'EXPIRE' ? 'EXPIRE' : 'ANNULE';
  let libere = false;
  await db.$transaction(async (tx) => {
    const actuel = await tx.paiement.findUnique({ where: { id: paiementId } });
    if (!actuel || actuel.statut !== 'EN_ATTENTE') return;
    const done = await tx.paiement.updateMany({
      where: { id: actuel.id, statut: 'EN_ATTENTE' },
      data: { statut: statutCible },
    });
    if (done.count === 1) {
      libere = true;
      if (actuel.ticketId) {
        await tx.ticket.updateMany({
          where: { id: actuel.ticketId, statut: 'RESERVE' },
          data: { statut: 'DISPONIBLE' },
        });
      }
    }
  });
  const finalPaiement = await db.paiement.findUnique({ where: { id: paiementId } });
  if (libere && finalPaiement) notifier(finalPaiement);
  return finalPaiement;
}

/**
 * Etape 1 : le client lance un paiement (SiraPay par defaut si configure, sinon Orange Money SMS).
 */
async function initier(params = {}, db = defaultPrisma, now = new Date(), opts = {}) {
  const { fournisseur } = params;
  const utiliserSirapay = fournisseur
    ? String(fournisseur).toUpperCase() === 'SIRAPAY'
    : paiementConfig.sirapayEnabled;

  if (utiliserSirapay) {
    return initierSirapay(params, db, now, opts);
  }
  return initierOrangeMoneySms(params, db, now);
}

async function initierSirapay(
  { siteId, profilId, telephone, clientMac, linkLoginOnly, linkOrig, urlRetour },
  db = defaultPrisma,
  now = new Date(),
  opts = {},
) {
  if (!siteId || !profilId) throw httpError(400, 'siteId et profilId obligatoires.');
  const tel = telephone ? normalizePhone(telephone) : null;

  const profil = await db.profil.findUnique({ where: { id: profilId }, include: { site: true } });
  if (!profil || profil.siteId !== siteId) throw httpError(404, 'Forfait introuvable.');
  if (profil.site.statut !== 'ACTIF') throw httpError(409, 'Cette station n\'est pas encore active.');

  const montant = Math.round(Number(profil.prix));
  if (!Number.isFinite(montant) || montant < 100 || montant > 1000000) {
    throw httpError(422, 'Le prix du forfait doit être compris entre 100 et 1 000 000 FCFA pour SiraPay.', 'MONTANT_HORS_LIMITES');
  }

  const mac = clientMac ? String(clientMac).trim().toUpperCase() : null;
  const filtresIdentite = [
    ...(tel ? [{ telephone: tel }] : []),
    ...(mac ? [{ clientMac: mac }] : []),
  ];
  if (filtresIdentite.length > 0) {
    const enAttente = await db.paiement.count({
      where: {
        statut: 'EN_ATTENTE',
        expiresAt: { gt: now },
        OR: filtresIdentite,
      },
    });
    if (enAttente >= paiementConfig.maxEnAttente) {
      const dernier = typeof db.paiement.findFirst === 'function'
        ? await db.paiement.findFirst({
            where: {
              statut: 'EN_ATTENTE',
              expiresAt: { gt: now },
              OR: filtresIdentite,
            },
            orderBy: { createdAt: 'desc' },
          })
        : null;
      const err = httpError(
        429,
        'Vous avez déjà un paiement en cours. Terminez-le ou annulez-le avant de recommencer.',
        'PAIEMENT_EN_COURS',
      );
      if (dernier) {
        err.paiementEnCours = {
          fournisseur: dernier.operateur === 'SIRAPAY' ? 'SIRAPAY' : 'ORANGE_MONEY_SMS',
          operateur: dernier.operateur,
          jeton: dernier.jeton,
          reference: dernier.reference,
          montant: dernier.montant,
          expiresAt: dernier.expiresAt,
          ...(dernier.operateur === 'SIRAPAY'
            ? {
                sirapayId: dernier.sirapayId || null,
                lienPaiement: dernier.lienPaiement || null,
                frais: dernier.frais ?? 0,
                montantTotal: dernier.montantTotal ?? dernier.montant,
                mode: dernier.mode || null,
              }
            : ussdFor(dernier.montant)),
        };
      }
      throw err;
    }
  }

  const jeton = crypto.randomBytes(24).toString('hex');
  const reference = newSirapayReference(now);
  const apiKey = opts.sirapay?.apiKey ?? paiementConfig.sirapay.apiKey;
  const urlRetourFinale = construireUrlRetour(
    { urlRetour, jeton, siteId, clientMac: mac, linkLoginOnly, linkOrig },
    apiKey,
  );
  const expiresAt = new Date(now.getTime() + paiementConfig.sirapay.reservationMinutes * 60 * 1000);

  const paiement = await db.$transaction(async (tx) => {
    const ticketId = await reserverTicket(tx, siteId, profilId);
    if (!ticketId) throw httpError(409, 'Désolé, ce forfait est en rupture de stock sur ce site.', 'STOCK_EPUISE');
    return tx.paiement.create({
      data: {
        jeton,
        reference,
        siteId,
        profilId,
        ticketId,
        montant,
        operateur: 'SIRAPAY',
        telephone: tel,
        clientMac: mac,
        linkLoginOnly: linkLoginOnly ? String(linkLoginOnly).slice(0, 500) : null,
        urlRetour: urlRetourFinale,
        expiresAt,
      },
    });
  });

  let sp;
  try {
    sp = await sirapayClient.creerPaiement(
      {
        montant,
        reference,
        urlRetour: urlRetourFinale,
        description: `${profil.nom} - ${profil.site.nom || 'Nafa WiFi Zone'}`.slice(0, 255),
      },
      opts.sirapay,
    );
  } catch (err) {
    // Aucun ticket ne doit rester bloque si l'appel SiraPay echoue
    await libererReservation(paiement.id, 'ANNULE', db).catch(() => {});
    throw err;
  }

  const expireDate = sp.expire_le ? new Date(sp.expire_le) : expiresAt;
  const validExpiresAt = Number.isNaN(expireDate.getTime()) ? expiresAt : expireDate;

  const maj = await db.paiement.update({
    where: { id: paiement.id },
    data: {
      sirapayId: sp.id,
      lienPaiement: sp.lien_paiement,
      frais: typeof sp.frais === 'number' ? sp.frais : null,
      montantTotal: typeof sp.montant_total === 'number' ? sp.montant_total : montant,
      montantNet: typeof sp.montant_net === 'number' ? sp.montant_net : montant,
      mode: sp.mode || (String(apiKey).startsWith('sk_test_') ? 'test' : 'production'),
      reseau: sp.reseau || null,
      expiresAt: validExpiresAt,
    },
  });

  return {
    fournisseur: 'SIRAPAY',
    operateur: 'SIRAPAY',
    jeton: maj.jeton,
    reference: maj.reference,
    sirapayId: sp.id,
    lienPaiement: sp.lien_paiement,
    urlRetour: urlRetourFinale,
    montant: maj.montant,
    frais: typeof sp.frais === 'number' ? sp.frais : 0,
    montantTotal: typeof sp.montant_total === 'number' ? sp.montant_total : maj.montant,
    fraisPayeur: sp.frais_payeur || null,
    mode: maj.mode,
    expiresAt: maj.expiresAt,
    instructions: 'Réglez votre pass sur la page sécurisée SiraPay avec le réseau Mobile Money de votre choix.',
  };
}

async function initierOrangeMoneySms(
  { siteId, profilId, telephone, clientMac, linkLoginOnly },
  db = defaultPrisma,
  now = new Date(),
) {
  const tel = normalizePhone(telephone);
  if (!siteId || !profilId) throw httpError(400, 'siteId et profilId obligatoires.');
  if (!tel) throw httpError(400, 'Numéro Orange Money invalide (8 chiffres).');

  const profil = await db.profil.findUnique({ where: { id: profilId }, include: { site: true } });
  if (!profil || profil.siteId !== siteId) throw httpError(404, 'Forfait introuvable.');
  if (profil.site.statut !== 'ACTIF') throw httpError(409, 'Cette station n\'est pas encore active.');

  const mac = clientMac ? String(clientMac).trim().toUpperCase() : null;
  const enAttente = await db.paiement.count({
    where: {
      statut: 'EN_ATTENTE',
      expiresAt: { gt: now },
      OR: [{ telephone: tel }, ...(mac ? [{ clientMac: mac }] : [])],
    },
  });
  if (enAttente >= paiementConfig.maxEnAttente) {
    const dernier = typeof db.paiement.findFirst === 'function'
      ? await db.paiement.findFirst({
          where: {
            statut: 'EN_ATTENTE',
            expiresAt: { gt: now },
            OR: [{ telephone: tel }, ...(mac ? [{ clientMac: mac }] : [])],
          },
          orderBy: { createdAt: 'desc' },
        })
      : null;
    const err = httpError(
      429,
      'Vous avez déjà un paiement en cours. Terminez-le ou annulez-le avant de recommencer.',
      'PAIEMENT_EN_COURS',
    );
    if (dernier) {
      err.paiementEnCours = {
        fournisseur: dernier.operateur === 'SIRAPAY' ? 'SIRAPAY' : 'ORANGE_MONEY_SMS',
        operateur: dernier.operateur,
        jeton: dernier.jeton,
        reference: dernier.reference,
        montant: dernier.montant,
        expiresAt: dernier.expiresAt,
        ...(dernier.operateur === 'SIRAPAY'
          ? {
              sirapayId: dernier.sirapayId || null,
              lienPaiement: dernier.lienPaiement || null,
              frais: dernier.frais ?? 0,
              montantTotal: dernier.montantTotal ?? dernier.montant,
              mode: dernier.mode || null,
            }
          : ussdFor(dernier.montant)),
      };
    }
    throw err;
  }

  const expiresAt = new Date(now.getTime() + paiementConfig.reservationMinutes * 60 * 1000);
  const paiement = await db.$transaction(async (tx) => {
    const ticketId = await reserverTicket(tx, siteId, profilId);
    if (!ticketId) throw httpError(409, 'Désolé, ce forfait est en rupture de stock sur ce site.', 'STOCK_EPUISE');
    return tx.paiement.create({
      data: {
        jeton: crypto.randomBytes(24).toString('hex'),
        reference: newReference(),
        siteId,
        profilId,
        ticketId,
        montant: profil.prix,
        operateur: 'ORANGE_MONEY',
        telephone: tel,
        clientMac: mac,
        linkLoginOnly: linkLoginOnly ? String(linkLoginOnly).slice(0, 500) : null,
        expiresAt,
      },
    });
  });

  // Le client a pu payer avant de valider ici : un SMS deja recu peut etre associe tout de suite
  const smsRecent = await db.smsPaiement.findFirst({
    where: {
      statut: 'RECU',
      telephone: tel,
      montant: { gte: paiement.montant },
      recuAt: { gte: new Date(now.getTime() - 10 * 60 * 1000) },
    },
    orderBy: { recuAt: 'asc' },
  });
  if (smsRecent) await confirmer(paiement.id, smsRecent, db, now);

  return {
    fournisseur: 'ORANGE_MONEY_SMS',
    jeton: paiement.jeton,
    reference: paiement.reference,
    montant: paiement.montant,
    operateur: 'ORANGE_MONEY',
    ...ussdFor(paiement.montant),
    expiresAt: paiement.expiresAt,
    instructions: `Composez ${ussdFor(paiement.montant).ussd} depuis le ${tel}, validez avec votre code secret. Votre ticket s'affiche automatiquement dès réception du paiement.`,
  };
}

/**
 * Confirme un paiement (SiraPay, SMS associe ou validation manuelle). Idempotent et sans double livraison.
 * @returns {Promise<object|null>} le paiement confirme, ou null s'il l'etait deja / n'est plus rattrapable
 */
async function confirmer(paiementId, sms, db = defaultPrisma, now = new Date(), transactionId = null, extra = {}) {
  const txnId = transactionId || sms?.transactionId || extra.sirapayId || null;
  const result = await db.$transaction(async (tx) => {
    const paiement = await tx.paiement.findUnique({ where: { id: paiementId } });
    if (!paiement || !STATUTS_RATTRAPABLES.includes(paiement.statut)) return null;

    const modeTicket = extra.modePaiement || (paiement.operateur === 'SIRAPAY' ? 'SIRAPAY' : 'ORANGE_MONEY');
    const champsSup = {};
    if (extra.sirapayId) champsSup.sirapayId = extra.sirapayId;
    if (extra.reseau !== undefined) champsSup.reseau = extra.reseau;
    if (extra.frais !== undefined) champsSup.frais = extra.frais;
    if (extra.montantTotal !== undefined) champsSup.montantTotal = extra.montantTotal;
    if (extra.montantNet !== undefined) champsSup.montantNet = extra.montantNet;
    if (extra.mode !== undefined) champsSup.mode = extra.mode;

    // Verrou logique : un seul confirmateur gagne
    const claimed = await tx.paiement.updateMany({
      where: { id: paiement.id, statut: { in: STATUTS_RATTRAPABLES } },
      data: {
        statut: 'CONFIRME',
        confirmedAt: now,
        transactionId: txnId,
        smsId: sms?.id || null,
        ...champsSup,
      },
    });
    if (claimed.count !== 1) return null;
    if (sms?.id) await tx.smsPaiement.update({ where: { id: sms.id }, data: { statut: 'ASSOCIE' } });

    // Le ticket reserve est-il toujours a nous ? (sinon la reservation a expire : on en reprend un)
    let ticketId = paiement.ticketId;
    if (ticketId) {
      const still = await tx.ticket.updateMany({
        where: { id: ticketId, statut: 'RESERVE' },
        data: { statut: 'VENDU', dateVente: now, modePaiement: modeTicket, clientMac: paiement.clientMac },
      });
      if (still.count !== 1) ticketId = null;
    }
    if (!ticketId) {
      ticketId = await reserverTicket(tx, paiement.siteId, paiement.profilId);
      if (ticketId) {
        await tx.ticket.update({
          where: { id: ticketId },
          data: { statut: 'VENDU', dateVente: now, modePaiement: modeTicket, clientMac: paiement.clientMac },
        });
      }
    }
    if (!ticketId) {
      // Paye mais plus de stock : a rembourser ou servir a la main, jamais perdu
      return tx.paiement.update({ where: { id: paiement.id }, data: { statut: 'A_REMBOURSER', ticketId: null } });
    }

    await tx.vente.create({ data: { ticketId, montant: paiement.montant, siteId: paiement.siteId } });
    return tx.paiement.update({
      where: { id: paiement.id },
      data: { ticketId },
      include: { ticket: { include: { profil: true, site: true } } },
    });
  });

  notifier(result);

  // Sans RADIUS, le ticket doit exister comme utilisateur hotspot sur le routeur
  if (result?.ticket && !radiusConfig.enabled) {
    const { ticket } = result;
    const host = ticket.site.mikrotikHost || (ticket.site.tunnelIp ? ticket.site.tunnelIp.split('/')[0] : null);
    if (host) {
      const commentaire = result.operateur === 'SIRAPAY'
        ? `SiraPay ${result.reseau || ''} ${result.sirapayId || result.reference}`.trim()
        : `Orange Money ${result.telephone || ''} ${result.transactionId || ''}`.trim();
      mikrotikService.addHotspotUser({
        host,
        port: ticket.site.mikrotikPort || 8728,
        user: ticket.site.mikrotikUser || 'nafa_api',
        password: ticket.site.mikrotikPassword || '',
        code: ticket.code,
        profile: slugify(ticket.profil.nom),
        limitUptimeMinutes: ticket.profil.duree,
        comment: commentaire,
      }).catch((err) => console.warn(`[Paiement] Synchro MikroTik ${ticket.code} échouée:`, err.message));
    }
  }
  return result;
}

/**
 * Applique l'etat officiel d'un objet paiement SiraPay (recu par webhook ou GET /v1/paiements/{id}).
 * Seul `confirme` livre le ticket ; `annule` et `expire` remettent le ticket en stock.
 */
async function appliquerPaiementSirapay(localPaiement, sp, evenement = null, db = defaultPrisma, now = new Date()) {
  if (!localPaiement || !sp) return null;
  const statutRemote = String(sp.statut || '').toLowerCase();

  if (evenement === 'paiement.confirme' || statutRemote === 'confirme') {
    if (Number(sp.montant) < Number(localPaiement.montant)) {
      throw httpError(
        409,
        `Montant SiraPay reçu (${sp.montant} FCFA) inférieur au montant attendu (${localPaiement.montant} FCFA).`,
        'MONTANT_INSUFFISANT',
      );
    }
    return confirmer(localPaiement.id, null, db, now, sp.id, {
      modePaiement: 'SIRAPAY',
      sirapayId: sp.id,
      reseau: sp.reseau || null,
      frais: typeof sp.frais === 'number' ? sp.frais : undefined,
      montantTotal: typeof sp.montant_total === 'number' ? sp.montant_total : undefined,
      montantNet: typeof sp.montant_net === 'number' ? sp.montant_net : undefined,
      mode: sp.mode || undefined,
    });
  }

  if (evenement === 'paiement.annule' || statutRemote === 'annule') {
    return libererReservation(localPaiement.id, 'ANNULE', db);
  }

  if (evenement === 'paiement.expire' || statutRemote === 'expire') {
    return libererReservation(localPaiement.id, 'EXPIRE', db);
  }

  return null;
}

/**
 * Traitement d'une notification webhook signee par SiraPay.
 */
async function recevoirWebhookSirapay(rawBody, signatureHeader, db = defaultPrisma, now = new Date(), opts = {}) {
  const notification = sirapayClient.verifierSignatureWebhook(rawBody, signatureHeader, {
    nowMs: now.getTime(),
    ...(opts.sirapay || {}),
  });

  const sp = notification.paiement;
  let local = sp.id ? await db.paiement.findUnique({ where: { sirapayId: sp.id } }) : null;
  if (!local && sp.reference) {
    const candidats = await db.paiement.findMany({ where: { reference: sp.reference }, take: 1 });
    local = candidats[0] || null;
  }

  if (!local) {
    return { recu: true, ignore: true, raison: 'Référence inconnue.' };
  }

  const resultat = await appliquerPaiementSirapay(local, sp, notification.evenement, db, now);
  return {
    recu: true,
    evenement: notification.evenement,
    reference: local.reference,
    statut: resultat?.statut || local.statut,
  };
}

/**
 * Consulte SiraPay par l'API pour synchroniser un paiement en attente
 * (indispensable en mode local sans webhook public ou si une notification tarde).
 */
async function synchroniserAvecSirapay(paiement, db = defaultPrisma, now = new Date(), opts = {}) {
  if (!paiement || paiement.operateur !== 'SIRAPAY' || !paiement.sirapayId) return false;
  const rattrapable = paiement.statut === 'EN_ATTENTE' || (opts.forceSync && STATUTS_RATTRAPABLES.includes(paiement.statut));
  if (!rattrapable) return false;

  const cle = paiement.sirapayId;
  const maintenantMs = Date.now();
  const dernierAppel = dernieresConsultationsSirapay.get(cle) || 0;
  const sansCooldown = Boolean(opts.forceSync || opts.sirapay?.fetchImpl);
  if (!sansCooldown && maintenantMs - dernierAppel < INTERVALLE_SYNC_SIRAPAY_MS) {
    return false;
  }
  dernieresConsultationsSirapay.set(cle, maintenantMs);

  try {
    const sp = await sirapayClient.consulterPaiement(paiement.sirapayId, opts.sirapay);
    const maj = await appliquerPaiementSirapay(paiement, sp, null, db, now);
    return Boolean(maj);
  } catch (err) {
    // En cas d'indisponibilite reseau passagere, on laisse le paiement en attente
    if (process.env.NODE_ENV !== 'test') {
      console.warn(`[SiraPay] Consultation ${paiement.sirapayId} échouée:`, err.message);
    }
    return false;
  }
}

/**
 * Annulation demandee depuis le portail client : verifie d'abord aupres de SiraPay
 * qu'un paiement n'a pas deja abouti, puis libere le ticket reserve.
 */
async function annulerParClient(jeton, db = defaultPrisma, now = new Date(), opts = {}) {
  const p = await db.paiement.findUnique({ where: { jeton } });
  if (!p) throw httpError(404, 'Paiement introuvable.');
  if (p.statut === 'CONFIRME') return etat(jeton, db, now, opts);

  if (p.operateur === 'SIRAPAY' && p.sirapayId) {
    await synchroniserAvecSirapay(p, db, now, { ...opts, forceSync: true });
    const relu = await db.paiement.findUnique({ where: { id: p.id } });
    if (relu?.statut === 'CONFIRME' || relu?.statut === 'A_REMBOURSER') {
      return etat(jeton, db, now, opts);
    }
  }

  if (p.statut === 'EN_ATTENTE') {
    await libererReservation(p.id, 'ANNULE', db);
  }
  return etat(jeton, db, now, opts);
}

/**
 * Etape 2 (mode SMS) : un SMS arrive de la passerelle.
 * @returns {{statut: string, paiementReference?: string, raison?: string}}
 */
async function recevoirSms({ expediteur, contenu, recuAt, appareil }, db = defaultPrisma, now = new Date()) {
  const recu = recuAt ? new Date(recuAt) : now;
  const dateRecu = Number.isNaN(recu.getTime()) ? now : recu;
  const empreinte = fingerprint(expediteur, contenu);

  if (await db.smsPaiement.findUnique({ where: { empreinte } })) {
    return { statut: 'DOUBLON' };
  }
  if (!isAllowedSender(expediteur, paiementConfig.smsSenders)) {
    return { statut: 'IGNORE', raison: 'Expéditeur non reconnu comme Orange Money.' };
  }

  const info = parseOrangeMoneySms(contenu);
  if (info.transactionId && await db.smsPaiement.findUnique({ where: { transactionId: info.transactionId } })) {
    return { statut: 'DOUBLON' };
  }

  const exploitable = info.credit && info.montant;
  const sms = await db.smsPaiement.create({
    data: {
      empreinte,
      expediteur: String(expediteur).slice(0, 60),
      contenu: String(contenu).slice(0, 2000),
      montant: info.montant,
      telephone: info.telephone,
      transactionId: info.transactionId,
      recuAt: dateRecu,
      appareil: appareil ? String(appareil).slice(0, 80) : null,
      statut: exploitable ? 'RECU' : 'IGNORE',
    },
  });
  if (!exploitable) return { statut: 'IGNORE', raison: 'Ce SMS n\'est pas un paiement reçu.' };

  const candidat = await trouverPaiementPourSms(sms, db, now);
  if (!candidat) return { statut: 'EN_ATTENTE_ASSOCIATION', smsId: sms.id };

  const confirme = await confirmer(candidat.id, sms, db, now);
  return confirme
    ? { statut: confirme.statut, paiementReference: confirme.reference }
    : { statut: 'EN_ATTENTE_ASSOCIATION', smsId: sms.id };
}

async function trouverPaiementPourSms(sms, db, now) {
  const depuis = new Date(now.getTime() - paiementConfig.graceMinutes * 60 * 1000);
  const base = {
    operateur: 'ORANGE_MONEY',
    statut: { in: ['EN_ATTENTE', 'EXPIRE'] },
    expiresAt: { gte: depuis },
    montant: { lte: sms.montant },
  };

  if (sms.telephone) {
    const memeNumero = await db.paiement.findMany({
      where: { ...base, telephone: sms.telephone },
      orderBy: { createdAt: 'asc' },
    });
    return memeNumero.find((p) => p.montant === sms.montant) || memeNumero[0] || null;
  }

  const memeMontant = await db.paiement.findMany({
    where: { ...base, montant: sms.montant, statut: 'EN_ATTENTE' },
    take: 2,
  });
  return memeMontant.length === 1 ? memeMontant[0] : null;
}

/**
 * Le client a paye depuis un autre numero (mode SMS) : il saisit l'ID de transaction de son SMS.
 */
async function confirmerParTransaction(jeton, transactionId, db = defaultPrisma, now = new Date()) {
  const txn = String(transactionId || '').trim().toUpperCase();
  if (txn.length < 6) throw httpError(400, 'Identifiant de transaction invalide.');
  const paiement = await db.paiement.findUnique({ where: { jeton } });
  if (!paiement) throw httpError(404, 'Paiement introuvable.');
  if (paiement.statut === 'CONFIRME') return etat(jeton, db, now);

  const sms = await db.smsPaiement.findUnique({ where: { transactionId: txn } });
  const tropAncien = sms && sms.recuAt < new Date(paiement.createdAt.getTime() - 30 * 60 * 1000);
  if (!sms || sms.statut !== 'RECU' || tropAncien) {
    throw httpError(404, 'Paiement pas encore reçu par le marchand. Patientez une minute puis réessayez.', 'SMS_NON_RECU');
  }
  if (sms.montant < paiement.montant) {
    throw httpError(409, `Montant reçu (${sms.montant} FCFA) inférieur au prix du forfait (${paiement.montant} FCFA).`, 'MONTANT_INSUFFISANT');
  }
  await confirmer(paiement.id, sms, db, now);
  return etat(jeton, db, now);
}

/**
 * Suivi cote portail client. Pour SiraPay, interroge aussi GET /v1/paiements/{id}
 * si le paiement est toujours en attente afin de confirmer immediatement au retour du client.
 */
async function etat(jeton, db = defaultPrisma, now = new Date(), opts = {}) {
  let p = await db.paiement.findUnique({
    where: { jeton },
    include: { ticket: { include: { profil: true, site: true } } },
  });
  if (!p) throw httpError(404, 'Paiement introuvable.');

  if (p.operateur === 'SIRAPAY' && (p.statut === 'EN_ATTENTE' || opts.forceSync)) {
    const aChange = await synchroniserAvecSirapay(p, db, now, opts);
    if (aChange) {
      p = await db.paiement.findUnique({
        where: { jeton },
        include: { ticket: { include: { profil: true, site: true } } },
      });
    }
  }

  const estSirapay = p.operateur === 'SIRAPAY';
  const statutEffectif = p.statut === 'EN_ATTENTE' && p.expiresAt <= now ? 'EXPIRE' : p.statut;
  const base = {
    fournisseur: estSirapay ? 'SIRAPAY' : 'ORANGE_MONEY_SMS',
    operateur: p.operateur || 'ORANGE_MONEY',
    jeton: p.jeton,
    reference: p.reference,
    statut: statutEffectif,
    montant: p.montant,
    expiresAt: p.expiresAt,
    ...(estSirapay
      ? {
          sirapayId: p.sirapayId || null,
          lienPaiement: p.lienPaiement || null,
          frais: p.frais ?? 0,
          montantTotal: p.montantTotal ?? p.montant,
          reseau: p.reseau || null,
          mode: p.mode || null,
        }
      : ussdFor(p.montant)),
  };

  if (p.statut === 'CONFIRME') {
    base.confirmedAt = p.confirmedAt;
    base.transactionId = p.transactionId;
    base.message = estSirapay
      ? `Paiement Mobile Money de ${Math.round(p.montant)} FCFA confirmé via SiraPay.`
      : `Paiement Orange Money de ${Math.round(p.montant)} FCFA confirmé sur Nafa`
        + (p.transactionId ? ` (transaction ${p.transactionId}).` : '.');
  }
  if (p.statut !== 'CONFIRME' || !p.ticket) {
    if (p.statut === 'A_REMBOURSER') {
      base.message = `Paiement reçu mais plus de ticket disponible. Montrez la référence ${p.reference} au gérant.`;
    } else if (p.statut === 'ANNULE') {
      base.message = 'Le paiement a été annulé. Vous pouvez choisir un pass et réessayer.';
    } else if (statutEffectif === 'EXPIRE') {
      base.message = 'Le délai de paiement est écoulé. Créez un nouveau paiement pour continuer.';
    }
    return base;
  }

  const t = p.ticket;
  return {
    ...base,
    code: t.code,
    loginUrl: loginUrlFor(p, t),
    ticket: {
      id: t.id,
      code: t.code,
      statut: t.statut,
      nomProfil: t.profil.nom,
      duree: t.profil.duree,
      debit: t.profil.debit,
      prix: t.profil.prix,
      modePaiement: t.modePaiement || (estSirapay ? 'SIRAPAY' : 'ORANGE_MONEY'),
      reseau: p.reseau || null,
      dateVente: t.dateVente,
      transactionId: p.transactionId || p.sirapayId,
    },
  };
}

/**
 * Validation manuelle par l'administrateur (SMS perdu, verification SiraPay...).
 */
async function confirmerManuellement(paiementId, { smsId, transactionId } = {}, db = defaultPrisma, now = new Date()) {
  let sms = null;
  if (smsId) {
    sms = await db.smsPaiement.findUnique({ where: { id: smsId } });
    if (!sms || sms.statut !== 'RECU') throw httpError(409, 'SMS introuvable ou déjà associé.');
  }
  const res = await confirmer(paiementId, sms, db, now, transactionId ? String(transactionId).toUpperCase() : null);
  if (!res) throw httpError(409, 'Paiement déjà confirmé ou introuvable.');
  return res;
}

/**
 * Libere les tickets des paiements non aboutis (lance chaque minute).
 */
async function expirerReservations(db = defaultPrisma, now = new Date()) {
  const expires = await db.paiement.findMany({
    where: { statut: 'EN_ATTENTE', expiresAt: { lte: now } },
    select: { id: true, ticketId: true },
    take: 500,
  });
  for (const p of expires) {
    await db.$transaction(async (tx) => {
      const done = await tx.paiement.updateMany({ where: { id: p.id, statut: 'EN_ATTENTE' }, data: { statut: 'EXPIRE' } });
      if (done.count === 1 && p.ticketId) {
        await tx.ticket.updateMany({ where: { id: p.ticketId, statut: 'RESERVE' }, data: { statut: 'DISPONIBLE' } });
      }
    });
  }
  return expires.length;
}

function demarrerNettoyage(intervalMs = 60 * 1000) {
  const timer = setInterval(() => {
    expirerReservations().catch((e) => console.warn('[Paiement] Nettoyage des réservations:', e.message));
  }, intervalMs);
  timer.unref();
  return timer;
}

module.exports = {
  modeActif,
  ussdFor,
  construireUrlRetour,
  initier,
  confirmer,
  libererReservation,
  appliquerPaiementSirapay,
  recevoirWebhookSirapay,
  synchroniserAvecSirapay,
  annulerParClient,
  recevoirSms,
  confirmerParTransaction,
  confirmerManuellement,
  etat,
  attendreChangement,
  expirerReservations,
  demarrerNettoyage,
};
