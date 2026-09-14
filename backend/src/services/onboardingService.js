const fs = require('fs');
const path = require('path');
const handlebars = require('handlebars');
const wgConfig = require('../config/wireguard');
const { calculateTunnelIps } = require('./wireguardService');

const templatePath = path.join(__dirname, '../templates/onboarding-template.rsc');
let compiledTemplate = null;

function getCompiledTemplate() {
  if (!compiledTemplate) {
    const templateSource = fs.readFileSync(templatePath, 'utf8');
    compiledTemplate = handlebars.compile(templateSource);
  }
  return compiledTemplate;
}

/**
 * Génère le script .rsc pour un site spécifique
 */
function generateOnboardingScript(site, appUrl = process.env.APP_URL || 'http://localhost:3000') {
  const template = getCompiledTemplate();
  const tunnelIps = calculateTunnelIps(site.subnetOctet);

  const [serverHost, serverPort] = wgConfig.serverEndpoint.split(':');

  const context = {
    siteId: site.id,
    siteNom: site.nom,
    generatedDate: new Date().toISOString(),
    clientPrivateKey: site.wireguardPrivateKey,
    tunnelIp: tunnelIps.clientIp,
    tunnelNetwork: tunnelIps.clientNetwork,
    serverPublicKey: wgConfig.serverPublicKey,
    serverEndpointHost: serverHost || '127.0.0.1',
    serverEndpointPort: serverPort || 51820,
    allowedAddress: wgConfig.allowedSubnet,
    backendCheckinUrl: `${appUrl}/onboarding/checkin`,
    onboardingToken: site.onboardingToken,
  };

  return template(context);
}

module.exports = {
  generateOnboardingScript,
};
