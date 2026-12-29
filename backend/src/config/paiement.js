const path = require('path');
const dotenv = require('dotenv');

const envPath = path.resolve(__dirname, '../../.env');
dotenv.config({ path: envPath });

/**
 * Configuration des paiements Mobile Money :
 *  - Mode principal : SiraPay (actif des que SIRAPAY_API_KEY est renseignee).
 *  - Mode de repli : Orange Money par compte marchand USSD + passerelle SMS (APK).
 */
const list = (v, def) => String(v || def).split(',').map((x) => x.trim()).filter(Boolean);

function normalizeSirapayBaseUrl(raw) {
  const trimmed = String(raw || 'https://api.sirapay.cloud').trim().replace(/\/+$/, '');
  return trimmed.replace(/\/v1(?:\/.*)?$/i, '') || 'https://api.sirapay.cloud';
}

function reloadEnvIfMasked(val) {
  if (!val || /[^\x21-\x7E]|[•*…]/.test(val)) {
    dotenv.config({ path: envPath, override: true });
  }
}

const sirapayConfig = {
  _apiKeyOverride: null,
  _webhookSecretOverride: null,
  get apiKey() {
    if (this._apiKeyOverride !== null) return this._apiKeyOverride;
    let v = (process.env.SIRAPAY_API_KEY || process.env.SIRAPAY_CLE || '').trim();
    reloadEnvIfMasked(v);
    v = (process.env.SIRAPAY_API_KEY || process.env.SIRAPAY_CLE || '').trim();
    return v;
  },
  set apiKey(val) {
    this._apiKeyOverride = val;
  },
  get webhookSecret() {
    if (this._webhookSecretOverride !== null) return this._webhookSecretOverride;
    let v = (process.env.SIRAPAY_WEBHOOK_SECRET || process.env.SIRAPAY_SECRET || '').trim();
    reloadEnvIfMasked(v);
    v = (process.env.SIRAPAY_WEBHOOK_SECRET || process.env.SIRAPAY_SECRET || '').trim();
    return v;
  },
  set webhookSecret(val) {
    this._webhookSecretOverride = val;
  },
  get baseUrl() {
    return normalizeSirapayBaseUrl(process.env.SIRAPAY_BASE_URL);
  },
  reservationMinutes: 30,
  webhookToleranceSeconds: 300,
  timeoutMs: 20000,
};

const config = {
  sirapay: sirapayConfig,
  get sirapayEnabled() {
    return Boolean(this.sirapay.apiKey);
  },
  clientAppUrl: (process.env.CLIENT_APP_URL || 'http://localhost:8080').trim().replace(/\/+$/, ''),

  // Repli Orange Money par SMS
  merchantCode: process.env.OM_MERCHANT_CODE || '06600379',
  // Expediteurs autorises (nom ou numero). Tout autre SMS est ignore : un client ne peut pas
  // simuler un paiement en envoyant un faux SMS depuis son propre numero.
  smsSenders: list(process.env.OM_SMS_SENDERS, 'OrangeMoney,Orange Money,ORANGE MONEY,OMoney,Orange'),
  // Jeton partage avec l'APK passerelle (en-tete X-Passerelle-Token)
  gatewayToken: process.env.SMS_GATEWAY_TOKEN || '',
  // Duree de reservation du ticket pendant que le client paie (mode USSD/SMS)
  reservationMinutes: parseInt(process.env.PAIEMENT_RESERVATION_MINUTES, 10) || 15,
  // Un SMS ou webhook arrive en retard est encore accepte pour un paiement expire depuis moins de :
  graceMinutes: parseInt(process.env.PAIEMENT_GRACE_MINUTES, 10) || 120,
  // Paiements en attente maximum par numero / appareil (evite de bloquer tout le stock)
  maxEnAttente: parseInt(process.env.PAIEMENT_MAX_EN_ATTENTE, 10) || 2,
};

config.normalizeSirapayBaseUrl = normalizeSirapayBaseUrl;

module.exports = config;
