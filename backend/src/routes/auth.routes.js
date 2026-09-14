const express = require('express');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const prisma = require('../config/database');
const authMiddleware = require('../middlewares/auth');

const router = express.Router();

/**
 * POST /auth/login
 * Connexion générale (Admin, Agent, Propriétaire)
 */
router.post('/login', async (req, res) => {
  try {
    const { email, password } = req.body;

    if (!email || !password) {
      return res.status(400).json({
        success: false,
        message: 'Email et mot de passe requis.',
      });
    }

    const user = await prisma.user.findUnique({
      where: { email: email.toLowerCase().trim() },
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

    const token = jwt.sign(
      {
        userId: user.id,
        role: user.role,
        siteId: user.siteId,
      },
      process.env.JWT_SECRET || 'secret',
      { expiresIn: process.env.JWT_EXPIRES_IN || '7d' }
    );

    return res.json({
      success: true,
      message: 'Connexion réussie.',
      token,
      user: {
        id: user.id,
        nom: user.nom,
        email: user.email,
        role: user.role,
        siteId: user.siteId,
        site: user.site,
      },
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

    return res.json({
      success: true,
      user: {
        id: user.id,
        nom: user.nom,
        email: user.email,
        role: user.role,
        siteId: user.siteId,
        site: user.site,
        proprietaireSites: user.proprietaireSites,
      },
    });
  } catch (error) {
    return res.status(500).json({ success: false, message: 'Erreur serveur.' });
  }
});

/**
 * POST /auth/register
 * Inscription / création d'un utilisateur
 */
router.post('/register', async (req, res) => {
  try {
    const { nom, email, password, role = 'AGENT', siteId } = req.body;

    if (!nom || !email || !password) {
      return res.status(400).json({
        success: false,
        message: 'Nom, email et mot de passe obligatoires.',
      });
    }

    const existing = await prisma.user.findUnique({
      where: { email: email.toLowerCase().trim() },
    });

    if (existing) {
      return res.status(409).json({
        success: false,
        message: 'Cet email est déjà utilisé.',
      });
    }

    const salt = await bcrypt.genSalt(10);
    const hashedPassword = await bcrypt.hash(password, salt);

    const user = await prisma.user.create({
      data: {
        nom,
        email: email.toLowerCase().trim(),
        password: hashedPassword,
        role,
        siteId: siteId || null,
      },
      select: {
        id: true,
        nom: true,
        email: true,
        role: true,
        siteId: true,
      },
    });

    return res.status(201).json({
      success: true,
      message: 'Compte créé avec succès.',
      user,
    });
  } catch (error) {
    console.error('Erreur inscription:', error);
    return res.status(500).json({ success: false, message: 'Erreur lors de la création du compte.' });
  }
});

module.exports = router;
