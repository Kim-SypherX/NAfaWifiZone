const { generateOnboardingScript } = require('./src/services/onboardingService');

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

// Vérification des 9 blocs
const tests = [
  { name: '1. Adressage LAN (ether2)', pattern: /\/ip address add address=10\.10\.1\.1\/24 interface=ether2/ },
  { name: '2. Pool IP + DHCP Server', pattern: /\/ip pool add name="nafa-pool" ranges=10\.10\.1\.10-10\.10\.1\.254/ },
  { name: '2b. DHCP Server add', pattern: /\/ip dhcp-server add name="dhcp-nafa" interface=ether2/ },
  { name: '2c. DHCP Server network', pattern: /\/ip dhcp-server network add address=10\.10\.1\.0\/24 gateway=10\.10\.1\.1/ },
  { name: '3. NAT Masquerade (ether1)', pattern: /\/ip firewall nat add chain=srcnat out-interface=ether1 action=masquerade/ },
  { name: '4. Utilisateur API Dédié', pattern: /\/user group add name="nafa-api-group"/ },
  { name: '4b. Utilisateur nafa_api', pattern: /\/user add name="nafa_api" group="nafa-api-group"/ },
  { name: '5. Profil Pass 1 Heure', pattern: /\/ip hotspot user profile add name="pass-1-heure" rate-limit="2M\/2M" session-timeout=1h00m00s/ },
  { name: '5b. Profil Pass 3 Heures', pattern: /\/ip hotspot user profile add name="pass-3-heures" rate-limit="3M\/3M" session-timeout=3h00m00s/ },
  { name: '5c. Profil Pass 24 Heures', pattern: /\/ip hotspot user profile add name="pass-24-heures" rate-limit="5M\/5M" session-timeout=1d00h00m00s/ },
  { name: '5d. Profil Pass 1 Mois', pattern: /\/ip hotspot user profile add name="pass-1-mois" rate-limit="10M\/10M" session-timeout=30d00h00m00s/ },
  { name: '6. Hotspot Profile (Portail)', pattern: /\/ip hotspot profile add name="nafa-hs-profile" hotspot-address=10\.10\.1\.1 dns-name="wifi-zone-dakar-plateau\.nafa\.lan"/ },
  { name: '6b. Hotspot Server add (ether2)', pattern: /\/ip hotspot add name="nafa-hotspot" interface=ether2 address-pool="nafa-pool" profile="nafa-hs-profile"/ },
  { name: '7. Walled Garden', pattern: /\/ip hotspot walled-garden add dst-host="client\.nafawifi\.com"/ },
  { name: '8. Client WireGuard', pattern: /\/interface wireguard add name=wg-nafa/ },
  { name: '8b. Wireguard Peer', pattern: /\/interface wireguard peers add interface=wg-nafa/ },
  { name: '9. Checkin Webhook (pas de localhost)', pattern: /\/tool fetch mode=http url="http:\/\/10\.99\.10\.1:3000\/onboarding\/checkin"/ },
  { name: 'Fin avec nom du site', pattern: /=== Configuration Nafa WiFi Zone terminée avec succès pour WiFi Zone Dakar Plateau ! ===/ },
];

let allPassed = true;
console.log('\n--- VÉRIFICATION DE CONFORMITÉ ---');
for (const t of tests) {
  const match = t.pattern.test(script);
  console.log(`${match ? '✅' : '❌'} ${t.name}`);
  if (!match) allPassed = false;
}

// Vérifier l'absence formelle de localhost dans les URLs
if (script.includes('localhost') || script.includes('CLIENT_PRIVATE_KEY_EXAMPLE')) {
  console.log('❌ Échec : contient "localhost" ou "CLIENT_PRIVATE_KEY_EXAMPLE" !');
  allPassed = false;
} else {
  console.log('✅ Garanti sans "localhost" et sans placeholder statique de clé WireGuard.');
}

if (!allPassed) {
  process.exit(1);
} else {
  console.log('\n🎉 TOUS LES 9 BLOCS SONT STRICTEMENT VALIDES ET CONFORMES !');
}
