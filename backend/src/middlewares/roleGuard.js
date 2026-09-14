/**
 * Middleware de restriction par rôle.
 * Usage: roleGuard(['ADMIN']) ou roleGuard(['ADMIN', 'PROPRIETAIRE'])
 */
const roleGuard = (allowedRoles = []) => {
  return (req, res, next) => {
    if (!req.user) {
      return res.status(401).json({
        success: false,
        message: 'Utilisateur non authentifié.',
      });
    }

    if (!allowedRoles.includes(req.user.role)) {
      return res.status(403).json({
        success: false,
        message: `Accès refusé. Réservé aux rôles : ${allowedRoles.join(', ')}.`,
      });
    }

    next();
  };
};

module.exports = roleGuard;
