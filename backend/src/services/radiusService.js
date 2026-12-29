const defaultPrisma = require('../config/database');
const radiusConfig = require('../config/radius');
const { createAttemptLimiter } = require('./attemptLimiter');

// Motifs qui trahissent une tentative de devinette de code
const GUESS_REASONS = new Set(['Ticket inconnu.', 'Ticket non active : il doit etre achete.']);
const defaultLimiter = createAttemptLimiter();

/**
 * Logique de decision du serveur RADIUS central.
 *
 * FreeRADIUS (rlm_rest) appelle ces fonctions via les routes /radius/* :
 *  - authorize  : un ticket est-il valable sur la station (NAS) qui le presente ?
 *  - accounting : suivi des sessions (Start / Interim-Update / Stop)
 *
 * Regle de roaming : un ticket vendu sur une station est valable sur toutes les
 * stations ACTIVES du meme proprietaire. Sans proprietaire, il reste limite a sa station.
 *
 * Toutes les fonctions acceptent `db` (client Prisma) et `now` pour rester testables.
 */

const ACCEPTABLE_STATUTS = ['VENDU', 'ACTIF'];

function escapeRegex(text) {
  return text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

/**
 * Extrait l'octet de sous-reseau d'une IP tunnel (ex: 10.99.25.2 -> 25)
 */
function parseSubnetOctet(ip, subnetBase = radiusConfig.subnetBase) {
  if (!ip) return null;
  const match = new RegExp(`^${escapeRegex(subnetBase)}\\.(\\d{1,3})\\.\\d{1,3}$`).exec(String(ip).trim());
  if (!match) return null;
  const octet = parseInt(match[1], 10);
  return octet >= 1 && octet <= 254 ? octet : null;
}

/**
 * Normalise une adresse MAC (AA-BB-CC... ou aa:bb:cc...) en AA:BB:CC:DD:EE:FF
 */
function normalizeMac(mac) {
  if (!mac) return null;
  const clean = String(mac).trim().toUpperCase().replace(/[^0-9A-F]/g, '');
  if (clean.length !== 12) return null;
  return clean.match(/.{2}/g).join(':');
}

/**
 * Identifie la station (NAS) emettrice : l'IP source du paquet est l'IP tunnel du routeur.
 */
async function findNasSite(db, { srcIp, nasIp }) {
  const octet = parseSubnetOctet(srcIp) ?? parseSubnetOctet(nasIp);
  if (octet === null) return null;
  return db.site.findUnique({ where: { subnetOctet: octet } });
}

/**
 * Un ticket emis par `ticketSite` est-il utilisable sur `nasSite` ?
 */
function isSameNetwork(ticketSite, nasSite) {
  if (!ticketSite || !nasSite) return false;
  if (ticketSite.id === nasSite.id) return true;
  return Boolean(ticketSite.proprietaireId) && ticketSite.proprietaireId === nasSite.proprietaireId;
}

function reject(reason) {
  return { accepted: false, reason };
}

/**
 * Decision d'acces pour un ticket presente par un routeur.
 *
 * @returns {{accepted: boolean, reason?: string, code?: string, sessionTimeout?: number, rateLimit?: string, interim?: number, ticket?: object}}
 */
async function authorize(params, db = defaultPrisma, now = new Date(), limiter = defaultLimiter) {
  const nasKey = String(params.srcIp || params.nasIp || '');
  const deviceKey = `${nasKey}|${normalizeMac(params.mac) || 'sans-mac'}`;
  const blockedMs = limiter.blockedFor(deviceKey, now.getTime());
  if (blockedMs > 0) {
    return reject(`Trop de codes invalides : reessayez dans ${Math.ceil(blockedMs / 60000)} min.`);
  }

  const result = await authorizeInner(params, db, now);
  if (result.accepted) limiter.reset(deviceKey);
  else if (GUESS_REASONS.has(result.reason)) limiter.fail(deviceKey, now.getTime());
  return result;
}

async function authorizeInner({ code, srcIp, nasIp, mac }, db, now) {
  const username = String(code || '').trim();
  if (!username) return reject('Code du ticket manquant.');

  const nasSite = await findNasSite(db, { srcIp, nasIp });
  if (!nasSite) return reject('Station inconnue.');
  if (nasSite.statut !== 'ACTIF') return reject('Station non active.');

  let ticket = await db.ticket.findUnique({
    where: { code: username },
    include: { profil: true, site: true },
  });
  if (!ticket) return reject('Ticket inconnu.');

  if (ticket.statut === 'DISPONIBLE') return reject('Ticket non active : il doit etre achete.');
  if (ticket.statut === 'EXPIRE') return reject('Ticket expire.');
  if (!ACCEPTABLE_STATUTS.includes(ticket.statut)) return reject('Ticket invalide.');

  if (!isSameNetwork(ticket.site, nasSite)) {
    return reject('Ticket non valable sur cette station.');
  }

  const clientMac = normalizeMac(mac);

  // Premiere utilisation : la duree de validite demarre maintenant (wall-clock)
  if (!ticket.usedAt) {
    const expiresAt = new Date(now.getTime() + ticket.profil.duree * 60 * 1000);
    // Un autre routeur a pu revendiquer le ticket entre-temps : on relit l'etat reel
    await db.ticket.updateMany({
      where: { id: ticket.id, usedAt: null, statut: { in: ACCEPTABLE_STATUTS } },
      data: {
        usedAt: now,
        dateUtilisation: now,
        expiresAt,
        statut: 'ACTIF',
        usedSiteId: nasSite.id,
        ...(clientMac ? { clientMac } : {}),
      },
    });
    ticket = await db.ticket.findUnique({
      where: { id: ticket.id },
      include: { profil: true, site: true },
    });
    if (!ticket) return reject('Ticket inconnu.');
  }


  const expiry = ticket.expiresAt ? new Date(ticket.expiresAt) : null;
  if (!expiry || isNaN(expiry.getTime()) || expiry.getTime() <= now.getTime()) {
    await db.ticket.update({ where: { id: ticket.id }, data: { statut: 'EXPIRE' } });
    return reject('Ticket expire.');
  }

  // Un seul appareil a la fois, toutes stations confondues
  const staleBefore = new Date(now.getTime() - radiusConfig.staleSessionSeconds * 1000);
  const openSessions = await db.radiusSession.findMany({
    where: { code: username, stoppedAt: null, lastUpdateAt: { gte: staleBefore } },
  });

  const otherDevice = openSessions.find(
    (s) => s.clientMac && clientMac && s.clientMac !== clientMac,
  );
  if (otherDevice) return reject('Ticket deja utilise sur un autre appareil.');

  if (openSessions.length > 0) {
    // Meme appareil qui se reconnecte (autre station ou session non fermee)
    await db.radiusSession.updateMany({
      where: { id: { in: openSessions.map((s) => s.id) } },
      data: { stoppedAt: now, terminateCause: 'Roaming' },
    });
  }

  const remaining = Math.max(1, Math.floor((expiry.getTime() - now.getTime()) / 1000));

  return {
    accepted: true,
    code: username,
    sessionTimeout: remaining,
    rateLimit: ticket.profil.debit,
    interim: radiusConfig.interimSeconds,
    ticket: { id: ticket.id, siteId: ticket.siteId, nasSiteId: nasSite.id },
  };
}

function toBigInt(value, giga) {
  const base = BigInt(Math.max(0, parseInt(value, 10) || 0));
  const high = BigInt(Math.max(0, parseInt(giga, 10) || 0));
  return base + high * 4294967296n;
}

/**
 * Enregistre un paquet d'accounting (Start, Interim-Update, Stop).
 */
async function processAccounting(payload, db = defaultPrisma, now = new Date()) {
  const status = String(payload.status || '').trim();
  const sessionId = String(payload.sessionId || '').trim();
  const code = String(payload.code || '').trim();
  if (!sessionId || !code) return { recorded: false, reason: 'sessionId ou code manquant.' };

  const nasSite = await findNasSite(db, { srcIp: payload.srcIp, nasIp: payload.nasIp });
  const nasIp = String(payload.srcIp || payload.nasIp || '').trim();
  const ticket = await db.ticket.findUnique({ where: { code }, select: { id: true } });

  const counters = {
    sessionTime: Math.max(0, parseInt(payload.sessionTime, 10) || 0),
    inputOctets: toBigInt(payload.inOctets, payload.inGiga),
    outputOctets: toBigInt(payload.outOctets, payload.outGiga),
  };
  const mac = normalizeMac(payload.mac);
  const framedIp = payload.framedIp ? String(payload.framedIp).trim() : null;

  const key = { sessionId_nasIp: { sessionId, nasIp } };

  if (status === 'Stop') {
    await db.radiusSession.upsert({
      where: key,
      create: {
        sessionId, nasIp, code, ticketId: ticket?.id ?? null, siteId: nasSite?.id ?? null,
        clientMac: mac, framedIp, startedAt: now, lastUpdateAt: now, stoppedAt: now,
        terminateCause: payload.cause || null, ...counters,
      },
      update: {
        lastUpdateAt: now, stoppedAt: now, terminateCause: payload.cause || null, ...counters,
      },
    });
    return { recorded: true, status };
  }

  if (status === 'Start' || status === 'Interim-Update' || status === 'Alive') {
    await db.radiusSession.upsert({
      where: key,
      create: {
        sessionId, nasIp, code, ticketId: ticket?.id ?? null, siteId: nasSite?.id ?? null,
        clientMac: mac, framedIp, startedAt: now, lastUpdateAt: now, stoppedAt: null, ...counters,
      },
      update: {
        lastUpdateAt: now, stoppedAt: null,
        ...(mac ? { clientMac: mac } : {}),
        ...(framedIp ? { framedIp } : {}),
        ...counters,
      },
    });
    return { recorded: true, status };
  }

  // Accounting-On / Accounting-Off : le routeur redemarre, ses sessions ouvertes sont mortes
  if (status === 'Accounting-On' || status === 'Accounting-Off') {
    if (nasIp) {
      await db.radiusSession.updateMany({
        where: { nasIp, stoppedAt: null },
        data: { stoppedAt: now, terminateCause: 'NAS-Reboot' },
      });
    }
    return { recorded: true, status };
  }

  return { recorded: false, reason: `Statut accounting ignore : ${status || 'vide'}` };
}

/**
 * Convertit une session pour la reponse JSON (BigInt non serialisable)
 */
function serializeSession(session) {
  return {
    ...session,
    inputOctets: Number(session.inputOctets),
    outputOctets: Number(session.outputOctets),
  };
}

module.exports = {
  parseSubnetOctet,
  normalizeMac,
  findNasSite,
  isSameNetwork,
  authorize,
  processAccounting,
  serializeSession,
};
