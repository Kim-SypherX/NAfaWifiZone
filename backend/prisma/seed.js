const { PrismaClient } = require('@prisma/client');
const bcrypt = require('bcryptjs');

const prisma = new PrismaClient();

async function main() {
  console.log('🌱 Démarrage du seed de la base de données Nafa Wifi Zone...');

  // Hash mot de passe par défaut
  const salt = await bcrypt.genSalt(10);
  const defaultPasswordHash = await bcrypt.hash('password123', salt);
  const adminPasswordHash = await bcrypt.hash('admin123', salt);
  const proprioPasswordHash = await bcrypt.hash('proprio123', salt);
  const agentPasswordHash = await bcrypt.hash('agent123', salt);

  // 1. Création de l'Administrateur
  const admin = await prisma.user.upsert({
    where: { email: 'admin@nafawifi.com' },
    update: {},
    create: {
      nom: 'Administrateur Principal',
      email: 'admin@nafawifi.com',
      password: adminPasswordHash,
      role: 'ADMIN',
    },
  });
  console.log(`👤 Admin créé/trouvé: ${admin.email}`);

  // 2. Création du Propriétaire
  const proprio = await prisma.user.upsert({
    where: { email: 'proprio@nafawifi.com' },
    update: {},
    create: {
      nom: 'Mamadou Diop',
      email: 'proprio@nafawifi.com',
      password: proprioPasswordHash,
      role: 'PROPRIETAIRE',
    },
  });
  console.log(`👤 Propriétaire créé/trouvé: ${proprio.email}`);

  // 3. Création du premier Site Pilote
  let site = await prisma.site.findFirst({
    where: { subnetOctet: 10 },
  });

  if (!site) {
    site = await prisma.site.create({
      data: {
        nom: 'WiFi Zone Dakar Plateau',
        adresse: 'Avenue Pompidou, Dakar',
        subnetOctet: 10,
        mikrotikHost: '10.99.10.2',
        mikrotikUser: 'admin',
        mikrotikPassword: '',
        mikrotikPort: 8728,
        statut: 'ACTIF',
        wireguardPublicKey: 'CLIENT_PILOTE_PUBLIC_KEY_EXAMPLE_AAAAB3NzaC1yc2EA',
        tunnelIp: '10.99.10.2/30',
        onboardingToken: 'token_pilote_dakar_123456',
        proprietaireId: proprio.id,
      },
    });
    console.log(`📡 Site pilote créé: ${site.nom}`);
  }

  // 4. Création de l'Agent rattaché au site
  const agent = await prisma.user.upsert({
    where: { email: 'agent@nafawifi.com' },
    update: { siteId: site.id },
    create: {
      nom: 'Fatou Ndiaye (Agent Guichet)',
      email: 'agent@nafawifi.com',
      password: agentPasswordHash,
      role: 'AGENT',
      siteId: site.id,
    },
  });
  console.log(`👤 Agent créé/trouvé: ${agent.email}`);

  // 5. Création des profils tarifaires par défaut pour le site
  const existingProfils = await prisma.profil.findMany({ where: { siteId: site.id } });
  const profilsData = [
    { nom: 'Pass 1 Heure', duree: 60, debit: '2M/2M', prix: 100 },
    { nom: 'Pass 3 Heures', duree: 180, debit: '2M/2M', prix: 250 },
    { nom: 'Pass 24 Heures', duree: 1440, debit: '3M/3M', prix: 500 },
    { nom: 'Pass 7 Jours', duree: 10080, debit: '5M/5M', prix: 2500 },
    { nom: 'Pass 1 Mois', duree: 43200, debit: '10M/10M', prix: 10000 },
  ];

  for (const p of profilsData) {
    const exists = existingProfils.some((ep) => ep.nom === p.nom);
    if (!exists) {
      await prisma.profil.create({
        data: {
          ...p,
          siteId: site.id,
        },
      });
      console.log(`🏷️  Profil ${p.nom} créé pour le site ${site.nom}`);
    }
  }

  console.log('✅ Base de données initialisée avec succès !');
}

main()
  .catch((e) => {
    console.error('❌ Erreur lors du seed:', e);
    process.exit(1);
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
