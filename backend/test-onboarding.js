const { generateOnboardingScript, generateCaptiveLoginHtml } = require('./src/services/onboardingService');

const mockSite = {
  id: 'site-dakar-plateau-01',
  nom: 'WiFi Zone Dakar Plateau',
  adresse: 'Avenue Georges Pompidou, Dakar',
  subnetOctet: 10,
  mikrotikHost: '10.99.10.2',
  mikrotikUser: 'nafa_api',
  mikrotikPassword: 'secretpassword123',
  onboardingToken: 'a1b2c3d4e5f67890abcdef1234567890',
  wireguardPrivateKey: 'aBcDeFgHiJkLmNoPqRsTuVwXyZ0123456789+/=dynamic',
  wireguardPublicKey: 'pubKeyCentralServerExampleForTest12345678=',
  profils: [
    { nom: 'Pass 1 Heure', duree: 60, debit: '2M/2M', prix: 100 },
    { nom: 'Pass 3 Heures', duree: 180, debit: '3M/3M', prix: 250 },
    { nom: 'Pass 24 Heures', duree: 1440, debit: '5M/5M', prix: 500 },
    { nom: 'Pass 1 Mois', duree: 43200, debit: '10M/10M', prix: 10000 },
  ],
};

const script = generateOnboardingScript(mockSite, 'http://localhost:3000');

console.log('--- SCRIPT GÉNÉRÉ ---');
console.log(script);
console.log('--- FIN DU SCRIPT ---');

// Vérification de la couverture complète de la configuration MikroTik
const tests = [
  { name: '1. Bridge Hotspot (bridge1)', pattern: /\/interface bridge add name=bridge1 port-cost-mode=short/ },
  { name: '1b. Regroupement ports LAN & WLAN sur bridge1', pattern: /\/interface bridge port add bridge=bridge1 interface=ether2/ },
  { name: '1c. Interface Lists WAN & LAN', pattern: /\/interface list add name=WAN/ },
  { name: '2. WAN DHCP Client sur ether1', pattern: /\/ip dhcp-client add interface=ether1/ },
  { name: '3. Point d\'accès sans-fil wlan1 avec SSID', pattern: /\/interface wireless set \[ find default-name=wlan1 \] band=2ghz-b\/g\/n.*ssid=\\?"WiFi Zone Dakar Plateau/ },
  { name: '3b. Radios WiFi 6 (pilote wifi) via :parse', pattern: /\/interface wifi set .*configuration\.ssid=/ },
  { name: '7b. IP antennes exemptees du portail', pattern: /\/ip hotspot ip-binding add address=10\.10\.1\.2 type=bypassed/ },
  { name: '7b. Controleur CAPsMAN', pattern: /\/caps-man manager set enabled=yes/ },
  { name: '13. Check-in remonte modele et version', pattern: /board-name/ },
  { name: '4. Adressage LAN sur bridge1', pattern: /\/ip address add address=10\.10\.1\.1\/24 network=10\.10\.1\.0 interface=bridge1/ },
  { name: '4b. Pool IP nafa-pool', pattern: /\/ip pool add name="nafa-pool" ranges=10\.10\.1\.10-10\.10\.1\.254/ },
  { name: '4c. Serveur DHCP sur bridge1 (add-arp & always-broadcast)', pattern: /\/ip dhcp-server add name="dhcp-nafa" interface=bridge1 address-pool="nafa-pool" add-arp=yes always-broadcast=yes/ },
  { name: '4d. DHCP Server network', pattern: /\/ip dhcp-server network add address=10\.10\.1\.0\/24 gateway=10\.10\.1\.1/ },
  { name: '5. Mangle TTL=1 Anti-partage tethering', pattern: /\/ip firewall mangle add action=change-ttl chain=postrouting new-ttl=set:1 out-interface=bridge1/ },
  { name: '5b. NAT Masquerade (ether1 + hotspot network)', pattern: /\/ip firewall nat add chain=srcnat out-interface=ether1 action=masquerade/ },
  { name: '6. Fuseau horaire (/system clock)', pattern: /\/system clock set time-zone-name="Africa\/Ouagadougou"/ },
  { name: '6b. Journalisation sur disque (/system logging)', pattern: /\/system logging add action=disk prefix="->" topics=hotspot,info,debug/ },
  { name: '7. Hotspot Profile (Portail)', pattern: /\/ip hotspot profile add name="nafa-hs-profile" hotspot-address=10\.10\.1\.1 dns-name="wifi-zone-dakar-plateau\.wifi"/ },
  { name: '7b. Hotspot Server sur bridge1 (addresses-per-mac=1)', pattern: /\/ip hotspot add name="nafa-hotspot" interface=bridge1 address-pool="nafa-pool" profile="nafa-hs-profile" addresses-per-mac=1/ },
  { name: '8. Profil permanent famille / staff', pattern: /\/ip hotspot user profile add name="famille" address-pool="nafa-pool" shared-users=5/ },
  { name: '8b. Profil Pass 1 Heure avec on-login Mikhmon', pattern: /\/ip hotspot user profile add name="pass-1-heure" address-pool="nafa-pool" rate-limit="2M\/2M".*on-login=.*remc,100,1h,100.*Disable/ },
  { name: '8c. Profil Pass 24 Heures avec on-login Mikhmon', pattern: /\/ip hotspot user profile add name="pass-24-heures" address-pool="nafa-pool" rate-limit="5M\/5M".*on-login=.*remc,500,24h,500.*Disable/ },
  { name: '8d. Schedulers autonomes de purge par profil', pattern: /\/system scheduler add name="pass-1-heure".*comment="Monitor Profile pass-1-heure"/ },
  { name: '9. Utilisateur API Dédié', pattern: /\/user group add name="nafa-api-group"/ },
  { name: '9b. Utilisateur nafa_api', pattern: /\/user add name="nafa_api" group="nafa-api-group"/ },
  { name: '10. Walled Garden (client.nafawifi.com)', pattern: /\/ip hotspot walled-garden add dst-host="client\.nafawifi\.com"/ },
  { name: '10b. Walled Garden SiraPay (*.sirapay.cloud)', pattern: /\/ip hotspot walled-garden add dst-host="\*\.sirapay\.cloud"/ },
  { name: '11. Client WireGuard (wg-nafa)', pattern: /\/interface wireguard add name=wg-nafa/ },
  { 
    name: '11b. Wireguard Peer — Vraie clé publique serveur central (pas de placeholder)', 
    pattern: /public-key="h6l48arjSfnS7v7cCmbHgcZ8Oxpp233ztFfJCydFZSE="/ 
  },
  { 
    name: '11c. Wireguard Peer — Endpoint public vpn.nafawifi.com (pas d\'IP privée 192.168.1.100)', 
    pattern: /endpoint-address="vpn\.nafawifi\.com"/ 
  },
  { 
    name: '12. Installation Portail Captif — /tool fetch hotspot/login.html', 
    pattern: /\/tool fetch mode=http url="http:\/\/10\.99\.10\.1:3000\/onboarding\/login-template\/site-dakar-plateau-01" dst-path="hotspot\/login\.html"/ 
  },
  { 
    name: '12b. Installation Portail Captif — Fallback local /file add hotspot/login.html', 
    pattern: /\/file add name="hotspot\/login\.html" contents=/ 
  },
  { 
    name: '13. Checkin Webhook & Heartbeat (pas de localhost)', 
    pattern: /\/tool fetch mode=http url="http:\/\/10\.99\.10\.1:3000\/onboarding\/checkin"/ 
  },
  { 
    name: 'Message final avec nom du site', 
    pattern: /=== Configuration Nafa WiFi Zone terminée avec succès pour WiFi Zone Dakar Plateau ! ===/ 
  },
];

let allPassed = true;
console.log('\n--- VÉRIFICATION DE CONFORMITÉ DU SCRIPT .RSC ---');
for (const t of tests) {
  const match = t.pattern.test(script);
  console.log(`${match ? '✅' : '❌'} ${t.name}`);
  if (!match) allPassed = false;
}

// Vérifications d'interdiction strictes
const forbiddenPatterns = [
  { label: 'PLACEHOLDER dans le script', test: (s) => s.includes('PLACEHOLDER') },
  { label: 'IP privée 192.168.1.100 dans endpoint-address', test: (s) => s.includes('192.168.1.100') },
  { label: 'localhost dans les URLs fetch', test: (s) => s.includes('localhost') },
  { label: 'Clé d\'exemple statique CLIENT_PRIVATE_KEY_EXAMPLE', test: (s) => s.includes('CLIENT_PRIVATE_KEY_EXAMPLE') },
];

console.log('\n--- VÉRIFICATION DES RESTRICTIONS STRICTES ---');
for (const f of forbiddenPatterns) {
  const hasForbidden = f.test(script);
  if (hasForbidden) {
    console.log(`❌ Échec : ${f.label} a été détecté !`);
    allPassed = false;
  } else {
    console.log(`✅ Absence validée : aucun ${f.label}`);
  }
}

// Test de la page captive HTML personnalisée
console.log('\n--- VÉRIFICATION DE LA PAGE CAPTIVE LOGIN.HTML ---');
const captiveHtml = generateCaptiveLoginHtml(mockSite, 'https://client.nafawifi.com');

const htmlTests = [
  { name: 'Redirection HTTP-EQUIV', test: captiveHtml.includes('http-equiv="refresh"') },
  { name: 'Variable $(hotspot-id)', test: captiveHtml.includes('$(hotspot-id)') },
  { name: 'Variable $(mac-esc)', test: captiveHtml.includes('$(mac-esc)') },
  { name: 'Variable $(link-login-only)', test: captiveHtml.includes('$(link-login-only)') },
  { name: 'Variable $(link-orig-esc)', test: captiveHtml.includes('$(link-orig-esc)') },
  { name: 'Nom du site dans le titre', test: captiveHtml.includes('WiFi Zone Dakar Plateau') },
];

for (const ht of htmlTests) {
  console.log(`${ht.test ? '✅' : '❌'} [HTML Captif] ${ht.name}`);
  if (!ht.test) allPassed = false;
}

// Test du bloc RADIUS quand RADIUS est activé
console.log('\n--- VÉRIFICATION DE LA SECTION RADIUS CONDITIONNELLE ---');
process.env.RADIUS_ENABLED = 'true';
process.env.RADIUS_SECRET = 'secret_test_radius_123';
delete require.cache[require.resolve('./src/config/radius')];
delete require.cache[require.resolve('./src/services/onboardingService')];
const serviceWithRadius = require('./src/services/onboardingService');
const scriptWithRadius = serviceWithRadius.generateOnboardingScript(mockSite);

const radiusTests = [
  { name: '11b. Bloc /radius add', test: scriptWithRadius.includes('/radius add service=hotspot address=10.99.10.1 secret="secret_test_radius_123" src-address=10.99.10.2') },
  { name: '11b. Activation use-radius sur nafa-hs-profile', test: scriptWithRadius.includes('use-radius=yes radius-accounting=yes radius-interim-update=received') },
];

for (const rt of radiusTests) {
  console.log(`${rt.test ? '✅' : '❌'} ${rt.name}`);
  if (!rt.test) allPassed = false;
}

if (allPassed) {
  console.log('\n🎉 TOUS LES TESTS SONT VALIDES À 100% SANS AUCUN PLACEHOLDER !');
  process.exit(0);
} else {
  console.error('\n💥 CERTAINS TESTS ONT ÉCHOUÉ ! VEUILLEZ CORRIGER LE SCRIPT.');
  process.exit(1);
}
