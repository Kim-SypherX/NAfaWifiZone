const prisma = require('../config/database');

/**
 * Sites sur lesquels l'utilisateur peut agir (null = tous, pour ADMIN).
 */
async function accessibleSiteIds(user, db = prisma) {
  if (user.role === 'ADMIN') return null;
  if (user.role === 'AGENT') return user.siteId ? [user.siteId] : [];
  const sites = await db.site.findMany({ where: { proprietaireId: user.id }, select: { id: true } });
  return sites.map((s) => s.id);
}

/**
 * Charge un site si l'utilisateur y a acces, sinon leve une erreur 404.
 */
async function loadAccessibleSite(user, siteId, db = prisma) {
  const ids = await accessibleSiteIds(user, db);
  if (!siteId || (ids && !ids.includes(siteId))) {
    throw Object.assign(new Error('Site introuvable.'), { status: 404 });
  }
  const site = await db.site.findUnique({ where: { id: siteId } });
  if (!site) throw Object.assign(new Error('Site introuvable.'), { status: 404 });
  return site;
}

module.exports = { accessibleSiteIds, loadAccessibleSite };
