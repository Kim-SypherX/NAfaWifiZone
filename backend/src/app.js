require('dotenv').config();
const express = require('express');
const cors = require('cors');
const morgan = require('morgan');

const authRoutes = require('./routes/auth.routes');
const sitesRoutes = require('./routes/sites.routes');
const onboardingRoutes = require('./routes/onboarding.routes');
const ticketsRoutes = require('./routes/tickets.routes');
const statsRoutes = require('./routes/stats.routes');

const app = express();
const PORT = process.env.PORT || 3000;

// Middlewares globaux
app.use(cors({
  origin: '*', // Permettre les requêtes depuis l'app Flutter (Web/Desktop/Mobile)
  methods: ['GET', 'POST', 'PUT', 'PATCH', 'DELETE', 'OPTIONS'],
  allowedHeaders: ['Content-Type', 'Authorization'],
}));
app.use(express.json());
app.use(express.urlencoded({ extended: true }));

if (process.env.NODE_ENV !== 'test') {
  app.use(morgan('dev'));
}

// Route de santé / ping
app.get('/health', (req, res) => {
  res.json({
    status: 'ok',
    service: 'Nafa Wifi Zone API',
    timestamp: new Date().toISOString(),
  });
});

// Enregistrement des routes de l'API
app.use('/auth', authRoutes);
app.use('/sites', sitesRoutes);
app.use('/onboarding', onboardingRoutes);
app.use('/tickets', ticketsRoutes);
app.use('/stats', statsRoutes);

// Gestion des routes inexistantes (404)
app.use((req, res) => {
  res.status(404).json({
    success: false,
    message: `Route non trouvée: ${req.method} ${req.originalUrl}`,
  });
});

// Gestionnaire d'erreurs global
app.use((err, req, res, next) => {
  console.error('[Unhandled Error]', err);
  res.status(err.status || 500).json({
    success: false,
    message: err.message || 'Erreur interne du serveur.',
  });
});

// Démarrage du serveur si exécuté directement
if (require.main === module) {
  app.listen(PORT, () => {
    console.log(`===============================================`);
    console.log(`🚀 Nafa WiFi Zone Backend démarré sur le port ${PORT}`);
    console.log(`📡 URL API : http://localhost:${PORT}`);
    console.log(`🩺 Health Check : http://localhost:${PORT}/health`);
    console.log(`===============================================`);
  });
}

module.exports = app;
