require('dotenv').config();
const express = require('express');
const cors = require('cors');
const morgan = require('morgan');

const authRoutes = require('./routes/auth.routes');
const sitesRoutes = require('./routes/sites.routes');
const onboardingRoutes = require('./routes/onboarding.routes');
const ticketsRoutes = require('./routes/tickets.routes');
const statsRoutes = require('./routes/stats.routes');
const radiusRoutes = require('./routes/radius.routes');
const equipementsRoutes = require('./routes/equipements.routes');
const reseauRoutes = require('./routes/reseau.routes');
const paiementsRoutes = require('./routes/paiements.routes');
const paiementService = require('./services/paiementService');

const app = express();
const PORT = process.env.PORT || 3000;

// Middlewares globaux
app.use(cors({
  origin: '*', // Permettre les requêtes depuis l'app Flutter (Web/Desktop/Mobile)
  methods: ['GET', 'POST', 'PUT', 'PATCH', 'DELETE', 'OPTIONS'],
  allowedHeaders: ['Content-Type', 'Authorization', 'X-Passerelle-Token', 'SiraPay-Signature', 'SiraPay-Evenement', 'SiraPay-Notification-Id'],
}));
app.use(express.json({
  // Conserve les octets exacts de la requête pour vérifier le HMAC-SHA256 SiraPay
  verify: (req, _res, buf) => {
    req.rawBody = buf;
  },
}));
app.use(express.urlencoded({ extended: true }));

if (process.env.NODE_ENV !== 'test') {
  app.use(morgan('dev'));
}

const { startDiscoveryService, getLocalIps } = require('./services/discoveryService');

// Route de santé / ping
app.get('/health', (req, res) => {
  res.json({
    status: 'ok',
    service: 'Nafa Wifi Zone API',
    localIps: getLocalIps().map((i) => i.ip),
    timestamp: new Date().toISOString(),
  });
});

// Enregistrement des routes de l'API
app.use('/auth', authRoutes);
app.use('/sites', sitesRoutes);
app.use('/onboarding', onboardingRoutes);
app.use('/tickets', ticketsRoutes);
app.use('/stats', statsRoutes);
app.use('/radius', radiusRoutes);
app.use('/equipements', equipementsRoutes);
app.use('/reseau', reseauRoutes);
app.use('/paiements', paiementsRoutes);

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
  app.listen(PORT, '0.0.0.0', () => {
    const localIps = getLocalIps();
    console.log(`===============================================`);
    console.log(`Nafa WiFi Zone Backend demarre sur 0.0.0.0:${PORT}`);
    console.log(`Acces local : http://localhost:${PORT}`);
    localIps.forEach((item) => {
      console.log(`Acces reseau (${item.interface}) : http://${item.ip}:${PORT}`);
    });
    console.log(`Health Check : http://localhost:${PORT}/health`);
    console.log(`===============================================`);

    // Démarrage du service de découverte automatique Wi-Fi
    startDiscoveryService(PORT);

    // Remise en stock des tickets reserves pour des paiements non aboutis
    paiementService.demarrerNettoyage();
  });
}

module.exports = app;
