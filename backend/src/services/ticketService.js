const crypto = require('crypto');
const QRCode = require('qrcode');
const prisma = require('../config/database');
const mikrotikService = require('./mikrotikService');
const { slugify } = require('./onboardingService');

/**
 * Génère un code alphanumérique lisible (évite 0, O, 1, I pour éviter toute confusion)
 */
function generateSecureCode(length = 6) {
  const chars = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
  let result = '';
  const bytes = crypto.randomBytes(length);
  for (let i = 0; i < length; i++) {
    result += chars[bytes[i] % chars.length];
  }
  return result;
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
async function createTicket({ siteId, profilId, agentId, modePaiement = 'ESPECES' }) {
  // 1. Récupération du site et du profil
  const [site, profil] = await Promise.all([
    prisma.site.findUnique({ where: { id: siteId } }),
    prisma.profil.findUnique({ where: { id: profilId } }),
  ]);

  if (!site) throw new Error('Site introuvable');
  if (!profil) throw new Error('Profil tarifaire introuvable');

  // 2. Génération d'un code unique
  let code;
  let exists = true;
  while (exists) {
    code = generateSecureCode(6);
    const existing = await prisma.ticket.findUnique({ where: { code } });
    if (!existing) exists = false;
  }

  // 3. Date d'expiration calculée
  const expiresAt = new Date(Date.now() + profil.duree * 60 * 1000);

  // 4. Enregistrement transactionnel (Ticket + Vente)
  const result = await prisma.$transaction(async (tx) => {
    const ticket = await tx.ticket.create({
      data: {
        code,
        profilId,
        siteId,
        agentId,
        modePaiement,
        statut: 'DISPONIBLE',
        expiresAt,
      },
      include: {
        profil: true,
        site: {
          select: { id: true, nom: true },
        },
      },
    });

    const vente = await tx.vente.create({
      data: {
        ticketId: ticket.id,
        montant: profil.prix,
        siteId,
        agentId,
      },
    });

    return { ticket, vente };
  });

  // 5. Génération du QR code contenant le code ou l'URL de connexion Hotspot
  const qrCodeDataUrl = await generateQrCodeDataUrl(code);

  // 6. Synchronisation asynchrone avec le routeur Mikrotik
  let mikrotikSyncStatus = { synced: false };
  if (site.tunnelIp || site.mikrotikHost) {
    const host = site.mikrotikHost || (site.tunnelIp ? site.tunnelIp.split('/')[0] : null);
    mikrotikSyncStatus = await mikrotikService.addHotspotUser({
      host,
      port: site.mikrotikPort || 8728,
      user: site.mikrotikUser || 'nafa_api',
      password: site.mikrotikPassword || '',
      code,
      profile: slugify(profil.nom),
      limitUptimeMinutes: profil.duree,
    });
  }

  return {
    ...result.ticket,
    qrCodeDataUrl,
    mikrotikSyncStatus,
  };
}

module.exports = {
  generateSecureCode,
  generateQrCodeDataUrl,
  createTicket,
};
