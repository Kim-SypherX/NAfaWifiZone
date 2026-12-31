const express = require('express');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const prisma = require('../config/database');
const authMiddleware = require('../middlewares/auth');
const roleGuard = require('../middlewares/roleGuard');

const router = express.Router();

const ALLOWED_ROLES = ['ADMIN', 'PROPRIETAIRE', 'AGENT'];
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const PHONE_DOMAIN = '@tel.nafawifi.local';

function signToken(user) {
  return jwt.sign(
    {
      userId: user.id,
      role: user.role,
      siteId: user.siteId,
    },
    process.env.JWT_SECRET || 'secret',
    { expiresIn: process.env.JWT_EXPIRES_IN || '7d' }
  );
}

/**
 * Accepte soit un email classique, soit un numéro de téléphone (8 à 15 chiffres).
 * Pour rester 100 % compatible avec la colonne `User.email @unique` existante sans
 * migration SQL, un téléphone est stocké sous la forme `<chiffres>@tel.nafawifi.local`
 * et réaffiché en `+chiffres` côté client.
 */
function normalizeIdentifier(raw) {
  const cleaned = typeof raw === 'string' ? raw.trim() : '';
  if (!cleaned) return null;

  if (cleaned.includes('@')) {
    const email = cleaned.toLowerCase();
    if (!EMAIL_RE.test(email)) return null;
    return { value: email, type: 'email' };
  }

  let digits = cleaned.replace(/[\s\-().+]/g, '');
  if (digits.startsWith('00')) digits = digits.slice(2);
  if (!/^\d{8,15}$/.test(digits)) return null;
  if (digits.length === 8) digits = `226${digits}`;
  return { value: `${digits}${PHONE_DOMAIN}`, type: 'phone' };
}

function formatDisplayIdentifier(storedEmail) {
  const s = String(storedEmail || '');
  if (s.endsWith(PHONE_DOMAIN)) {
    return `+${s.slice(0, -PHONE_DOMAIN.length)}`;
  }
  return s;
}

function formatUserForClient(user) {
  if (!user) return user;
  const display = formatDisplayIdentifier(user.email);
  return {
    ...user,
    email: display,
    identifiant: display,
  };
}

function publicSignupEnabled() {
  return String(process.env.ALLOW_PUBLIC_SIGNUP || 'true').toLowerCase() !== 'false';
}

/**
 * POST /auth/login
 * Connexion générale (Admin, Agent, Propriétaire)
 */
router.post('/login', async (req, res) => {
  try {
    const rawIdent = req.body?.identifiant ?? req.body?.email;
    const password = req.body?.password;

    if (!rawIdent || !password) {
      return res.status(400).json({
        success: false,
        message: 'Identifiant (téléphone ou email) et mot de passe requis.',
      });
    }

    const parsed = normalizeIdentifier(rawIdent);
    if (!parsed) {
      return res.status(401).json({
        success: false,
        message: 'Identifiants invalides.',
      });
    }

    const user = await prisma.user.findUnique({
      where: { email: parsed.value },
      include: {
        site: {
          select: { id: true, nom: true, statut: true },
        },
      },
    });

    if (!user) {
      return res.status(401).json({
        success: false,
        message: 'Identifiants invalides.',
      });
    }

    const isMatch = await bcrypt.compare(password, user.password);
    if (!isMatch) {
      return res.status(401).json({
        success: false,
        message: 'Identifiants invalides.',
      });
    }

    const token = signToken(user);

    return res.json({
      success: true,
      message: 'Connexion réussie.',
      token,
      user: formatUserForClient({
        id: user.id,
        nom: user.nom,
        email: user.email,
        role: user.role,
        siteId: user.siteId,
        site: user.site,
      }),
    });
  } catch (error) {
    console.error('Erreur login:', error);
    return res.status(500).json({
      success: false,
      message: 'Erreur interne du serveur lors de la connexion.',
    });
  }
});

/**
 * GET /auth/me
 * Profil de l'utilisateur connecté
 */
router.get('/me', authMiddleware, async (req, res) => {
  try {
    const user = await prisma.user.findUnique({
      where: { id: req.user.id },
      include: {
        site: true,
        proprietaireSites: true,
      },
    });

    if (!user) {
      return res.status(404).json({ success: false, message: 'Utilisateur introuvable.' });
    }

    return res.json({
      success: true,
      user: formatUserForClient({
        id: user.id,
        nom: user.nom,
        email: user.email,
        role: user.role,
        siteId: user.siteId,
        site: user.site,
        proprietaireSites: user.proprietaireSites,
      }),
    });
  } catch (error) {
    return res.status(500).json({ success: false, message: 'Erreur serveur.' });
  }
});

/**
 * POST /auth/register
 * Inscription publique sécurisée : crée UNIQUEMENT un compte PROPRIETAIRE (jamais ADMIN/AGENT).
 * Désactivable côté serveur via ALLOW_PUBLIC_SIGNUP=false.
 */
router.post('/register', async (req, res) => {
  try {
    if (!publicSignupEnabled()) {
      return res.status(403).json({
        success: false,
        message: 'La création de compte publique est désactivée. Contactez un administrateur.',
      });
    }

    const nom = typeof req.body?.nom === 'string' ? req.body.nom.trim() : '';
    const parsedIdent = normalizeIdentifier(req.body?.identifiant ?? req.body?.email);
    const password = typeof req.body?.password === 'string' ? req.body.password : '';

    if (!nom || nom.length < 2 || nom.length > 100) {
      return res.status(400).json({
        success: false,
        message: 'Veuillez saisir un nom complet valide (2 à 100 caractères).',
      });
    }
    if (!parsedIdent) {
      return res.status(400).json({
        success: false,
        message: 'Saisissez un numéro de téléphone valide (8 chiffres min.) ou une adresse email.',
      });
    }
    if (password.length < 8) {
      return res.status(400).json({
        success: false,
        message: 'Le mot de passe doit contenir au moins 8 caractères.',
      });
    }

    const existing = await prisma.user.findUnique({ where: { email: parsedIdent.value } });
    if (existing) {
      return res.status(409).json({
        success: false,
        message: parsedIdent.type === 'phone'
          ? 'Ce numéro de téléphone est déjà utilisé.'
          : 'Cet email est déjà utilisé.',
      });
    }

    const salt = await bcrypt.genSalt(10);
    const hashedPassword = await bcrypt.hash(password, salt);

    // Sécurité : rôle figé à PROPRIETAIRE et siteId toujours null sur inscription publique
    const user = await prisma.user.create({
      data: {
        nom,
        email: parsedIdent.value,
        password: hashedPassword,
        role: 'PROPRIETAIRE',
        siteId: null,
      },
      select: {
        id: true,
        nom: true,
        email: true,
        role: true,
        siteId: true,
      },
    });

    const formattedUser = formatUserForClient(user);
    const token = signToken(user);

    return res.status(201).json({
      success: true,
      message: 'Compte propriétaire créé avec succès.',
      token,
      user: formattedUser,
    });
  } catch (error) {
    console.error('Erreur inscription:', error);
    return res.status(500).json({ success: false, message: 'Erreur lors de la création du compte.' });
  }
});

// ============================================================================
// Gestion des comptes utilisateurs (ADMIN uniquement)
// ============================================================================

const USER_SAFE_SELECT = {
  id: true,
  nom: true,
  email: true,
  role: true,
  siteId: true,
  createdAt: true,
  updatedAt: true,
  site: { select: { id: true, nom: true } },
  _count: { select: { proprietaireSites: true, ventes: true } },
};

/** GET /auth/users : liste de tous les comptes */
router.get('/users', authMiddleware, roleGuard(['ADMIN']), async (_req, res) => {
  try {
    const users = await prisma.user.findMany({
      select: USER_SAFE_SELECT,
      orderBy: [{ role: 'asc' }, { createdAt: 'desc' }],
    });
    return res.json({ success: true, users: users.map(formatUserForClient) });
  } catch (error) {
    console.error('Erreur liste utilisateurs:', error);
    return res.status(500).json({ success: false, message: 'Erreur lors de la récupération des comptes.' });
  }
});

/** POST /auth/users : création d'un compte par un administrateur */
router.post('/users', authMiddleware, roleGuard(['ADMIN']), async (req, res) => {
  try {
    const nom = typeof req.body?.nom === 'string' ? req.body.nom.trim() : '';
    const parsedIdent = normalizeIdentifier(req.body?.identifiant ?? req.body?.email);
    const password = typeof req.body?.password === 'string' ? req.body.password : '';
    const role = typeof req.body?.role === 'string' ? req.body.role.toUpperCase().trim() : 'PROPRIETAIRE';
    const rawSiteId = req.body?.siteId ? String(req.body.siteId).trim() : null;

    if (!nom || nom.length < 2 || nom.length > 100) {
      return res.status(400).json({ success: false, message: 'Nom complet obligatoire (2 à 100 caractères).' });
    }
    if (!parsedIdent) {
      return res.status(400).json({ success: false, message: 'Téléphone (8 chiffres min.) ou adresse email invalide.' });
    }
    if (password.length < 8) {
      return res.status(400).json({ success: false, message: 'Le mot de passe doit contenir au moins 8 caractères.' });
    }
    if (!ALLOWED_ROLES.includes(role)) {
      return res.status(400).json({ success: false, message: 'Rôle invalide (ADMIN, PROPRIETAIRE ou AGENT).' });
    }

    const existing = await prisma.user.findUnique({ where: { email: parsedIdent.value } });
    if (existing) {
      return res.status(409).json({
        success: false,
        message: parsedIdent.type === 'phone'
          ? 'Ce numéro de téléphone est déjà utilisé.'
          : 'Cet email est déjà utilisé.',
      });
    }

    let siteId = null;
    if (role === 'AGENT' && rawSiteId) {
      const site = await prisma.site.findUnique({ where: { id: rawSiteId }, select: { id: true } });
      if (!site) {
        return res.status(404).json({ success: false, message: 'Station rattachée introuvable.' });
      }
      siteId = site.id;
    }

    const salt = await bcrypt.genSalt(10);
    const hashedPassword = await bcrypt.hash(password, salt);

    const user = await prisma.user.create({
      data: { nom, email: parsedIdent.value, password: hashedPassword, role, siteId },
      select: USER_SAFE_SELECT,
    });

    return res.status(201).json({
      success: true,
      message: 'Compte créé avec succès.',
      user: formatUserForClient(user),
    });
  } catch (error) {
    console.error('Erreur création utilisateur:', error);
    return res.status(500).json({ success: false, message: 'Erreur lors de la création du compte.' });
  }
});

/** PATCH /auth/users/:id : modifier un compte ou réinitialiser son mot de passe */
router.patch('/users/:id', authMiddleware, roleGuard(['ADMIN']), async (req, res) => {
  try {
    const targetId = req.params.id;
    const existant = await prisma.user.findUnique({ where: { id: targetId } });
    if (!existant) {
      return res.status(404).json({ success: false, message: 'Utilisateur introuvable.' });
    }

    const data = {};

    if (Object.prototype.hasOwnProperty.call(req.body || {}, 'nom')) {
      const nom = typeof req.body.nom === 'string' ? req.body.nom.trim() : '';
      if (!nom || nom.length < 2 || nom.length > 100) {
        return res.status(400).json({ success: false, message: 'Nom invalide (2 à 100 caractères).' });
      }
      data.nom = nom;
    }

    if (Object.prototype.hasOwnProperty.call(req.body || {}, 'email') ||
        Object.prototype.hasOwnProperty.call(req.body || {}, 'identifiant')) {
      const parsedIdent = normalizeIdentifier(req.body?.identifiant ?? req.body?.email);
      if (!parsedIdent) {
        return res.status(400).json({ success: false, message: 'Téléphone (8 chiffres min.) ou adresse email invalide.' });
      }
      if (parsedIdent.value !== existant.email) {
        const dup = await prisma.user.findUnique({ where: { email: parsedIdent.value } });
        if (dup) {
          return res.status(409).json({
            success: false,
            message: parsedIdent.type === 'phone'
              ? 'Ce numéro de téléphone est déjà utilisé.'
              : 'Cet email est déjà utilisé.',
          });
        }
        data.email = parsedIdent.value;
      }
    }

    const nextRole = Object.prototype.hasOwnProperty.call(req.body || {}, 'role')
      ? String(req.body.role || '').toUpperCase().trim()
      : existant.role;
    if (!ALLOWED_ROLES.includes(nextRole)) {
      return res.status(400).json({ success: false, message: 'Rôle invalide.' });
    }
    if (req.user.id === targetId && nextRole !== 'ADMIN') {
      return res.status(400).json({ success: false, message: 'Vous ne pouvez pas retirer votre propre rôle administrateur.' });
    }
    data.role = nextRole;

    if (nextRole === 'AGENT') {
      if (Object.prototype.hasOwnProperty.call(req.body || {}, 'siteId')) {
        const rawSiteId = req.body.siteId ? String(req.body.siteId).trim() : null;
        if (rawSiteId) {
          const site = await prisma.site.findUnique({ where: { id: rawSiteId }, select: { id: true } });
          if (!site) {
            return res.status(404).json({ success: false, message: 'Station introuvable.' });
          }
          data.siteId = site.id;
        } else {
          data.siteId = null;
        }
      }
    } else {
      data.siteId = null;
    }

    if (typeof req.body?.password === 'string' && req.body.password.length > 0) {
      if (req.body.password.length < 8) {
        return res.status(400).json({ success: false, message: 'Le nouveau mot de passe doit contenir au moins 8 caractères.' });
      }
      const salt = await bcrypt.genSalt(10);
      data.password = await bcrypt.hash(req.body.password, salt);
    }

    const user = await prisma.user.update({
      where: { id: targetId },
      data,
      select: USER_SAFE_SELECT,
    });

    return res.json({
      success: true,
      message: 'Compte mis à jour.',
      user: formatUserForClient(user),
    });
  } catch (error) {
    console.error('Erreur mise à jour utilisateur:', error);
    return res.status(500).json({ success: false, message: 'Erreur lors de la mise à jour du compte.' });
  }
});

/** DELETE /auth/users/:id : supprimer un compte */
router.delete('/users/:id', authMiddleware, roleGuard(['ADMIN']), async (req, res) => {
  try {
    const targetId = req.params.id;
    if (req.user.id === targetId) {
      return res.status(400).json({ success: false, message: 'Vous ne pouvez pas supprimer votre propre compte connecté.' });
    }
    const existant = await prisma.user.findUnique({ where: { id: targetId } });
    if (!existant) {
      return res.status(404).json({ success: false, message: 'Utilisateur introuvable.' });
    }
    await prisma.user.delete({ where: { id: targetId } });
    return res.json({ success: true, message: 'Compte supprimé.' });
  } catch (error) {
    console.error('Erreur suppression utilisateur:', error);
    return res.status(500).json({ success: false, message: 'Erreur lors de la suppression du compte.' });
  }
});

module.exports = router;
