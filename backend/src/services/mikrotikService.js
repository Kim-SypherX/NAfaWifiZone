const { RouterOSAPI } = require('node-routeros');

/**
 * Création d'un client API RouterOS
 */
function createApiConnection({ host, port = 8728, user = 'admin', password = '', timeout = 5 }) {
  return new RouterOSAPI({
    host,
    port: parseInt(port, 10),
    user,
    password,
    timeout: parseInt(timeout, 10),
  });
}

/**
 * Crée un utilisateur Hotspot sur le routeur Mikrotik
 * @param {Object} options
 * @param {string} options.host - IP du routeur (ex: 10.99.x.2)
 * @param {number} options.port - Port API (8728)
 * @param {string} options.user - Login admin Mikrotik
 * @param {string} options.password - Mot de passe admin Mikrotik
 * @param {string} options.code - Code du ticket (servant de login/password)
 * @param {string} options.profile - Nom du profil Hotspot (ex: "nafa-default")
 * @param {number} options.limitUptimeMinutes - Limite de temps en minutes
 */
async function addHotspotUser({ host, port, user, password, code, profile = 'nafa-default', limitUptimeMinutes }) {
  if (!host) {
    console.warn('[MikrotikService] Aucun host configuré pour ce site. Action ignorée.');
    return { synced: false, reason: 'Aucune adresse IP configurée' };
  }

  const conn = createApiConnection({ host, port, user, password });

  try {
    await conn.connect();

    const uptimeStr = limitUptimeMinutes ? `${limitUptimeMinutes}m` : '0';

    // Commande /ip/hotspot/user/add
    await conn.write('/ip/hotspot/user/add', [
      `=name=${code}`,
      `=password=${code}`,
      `=profile=${profile}`,
      `=limit-uptime=${uptimeStr}`,
      `=comment=Nafa Ticket ${code}`,
    ]);

    await conn.close();
    return { synced: true };
  } catch (error) {
    console.error(`[MikrotikService] Erreur lors de l'ajout de l'utilisateur ${code} sur ${host}:`, error.message);
    try {
      await conn.close();
    } catch (_) {}
    return { synced: false, error: error.message };
  }
}

/**
 * Supprime ou désactive un utilisateur Hotspot sur le routeur Mikrotik
 */
async function removeHotspotUser({ host, port, user, password, code }) {
  if (!host) return { synced: false };
  const conn = createApiConnection({ host, port, user, password });

  try {
    await conn.connect();

    // Recherche de l'utilisateur
    const users = await conn.write('/ip/hotspot/user/print', [`?name=${code}`]);
    if (users && users.length > 0) {
      const id = users[0]['.id'];
      await conn.write('/ip/hotspot/user/remove', [`=.id=${id}`]);
    }

    await conn.close();
    return { synced: true };
  } catch (error) {
    console.error(`[MikrotikService] Erreur suppression utilisateur ${code}:`, error.message);
    try {
      await conn.close();
    } catch (_) {}
    return { synced: false, error: error.message };
  }
}

/**
 * Teste la connectivité avec un routeur Mikrotik
 */
async function pingRouter({ host, port, user, password }) {
  if (!host) return { online: false, reason: 'Pas d\'adresse IP' };
  const conn = createApiConnection({ host, port, user, password, timeout: 3 });

  try {
    await conn.connect();
    const identity = await conn.write('/system/identity/print');
    const resource = await conn.write('/system/resource/print');
    await conn.close();

    return {
      online: true,
      identity: identity[0]?.name || 'Mikrotik',
      version: resource[0]?.version,
      uptime: resource[0]?.uptime,
      boardName: resource[0]?.['board-name'],
    };
  } catch (error) {
    try {
      await conn.close();
    } catch (_) {}
    return { online: false, error: error.message };
  }
}

module.exports = {
  addHotspotUser,
  removeHotspotUser,
  pingRouter,
};
