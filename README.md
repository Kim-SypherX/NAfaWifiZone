# Plateforme Nafa WiFi Zone (Mikrotik)

Plateforme centralisée de gestion et de monétisation de points d'accès WiFi Mikrotik Hotspot via tunnel WireGuard.
Composée d'un **Backend Node.js (Express + Prisma + MySQL)** et d'une **Application Flutter unique multi-rôles (Admin, Agent, Propriétaire)** supportant Web, Desktop (Linux) et Mobile (Android APK).

---

## 1. Architecture Générale

```
┌─────────────────────┐        REST API (HTTPS/JSON)   ┌──────────────────────┐
│   App Flutter        │ ─────────────────────────────► │   Backend Node.js     │
│  (Web + APK + Linux, │ ◄───────────────────────────── │  Express + Prisma     │
│   1 seul codebase)   │                                 │  + MariaDB / MySQL    │
└─────────────────────┘                                 └──────────┬───────────┘
                                                                     │
                                            ┌────────────────────────┼────────────────────────┐
                                            │                        │                        │
                                     API RouterOS              Génération .rsc          Webhook check-in
                                    (node-routeros)           (Handlebars template)     (onboarding)
                                            │                        │                        │
                                            ▼                        ▼                        ▼
                                  ┌───────────────────────────────────────────────────────────┐
                                  │        Mikrotik (site 1, 2, 3...) — via tunnel WireGuard     │
                                  └───────────────────────────────────────────────────────────┘
```

### 3 Rôles disponibles dans l'application :
- **👑 Admin** : Supervision globale du réseau, liste des sites, validation des inscriptions de sites en attente, statistiques financières globales.
- **🏪 Propriétaire** : Inscription de son site, configuration des tarifs & débits (Pass 1h, 3h, 24h, 7j), téléchargement du script RouterOS `.rsc`, suivi des ventes.
- **🎟️ Agent** : Guichet de vente, sélection de la formule, encaissement (Espèces, Wave, Orange Money), génération instantanée de tickets avec QR code et impression thermique.

---

## 2. Structure du Projet

```
NafaWifiZone/
├── backend/                       # Serveur Backend Node.js
│   ├── prisma/
│   │   ├── schema.prisma          # Modèles relationnels (User, Site, Profil, Ticket, Vente)
│   │   └── seed.js                # Données initiales et comptes de démo
│   ├── src/
│   │   ├── config/
│   │   │   ├── database.js        # Singleton PrismaClient
│   │   │   └── wireguard.js       # Paramètres du serveur central WireGuard
│   │   ├── middlewares/
│   │   │   ├── auth.js            # Vérification du token Bearer JWT
│   │   │   └── roleGuard.js       # Contrôle d'accès par rôle (ADMIN, AGENT, PROPRIETAIRE)
│   │   ├── routes/
│   │   │   ├── auth.routes.js     # /auth/login, /auth/me, /auth/register
│   │   │   ├── sites.routes.js    # /sites, /sites/inscription, /sites/:id/test-connexion
│   │   │   ├── onboarding.routes.js # /sites/:id/script-onboarding, /onboarding/checkin
│   │   │   ├── tickets.routes.js  # /tickets/generer, /tickets (historique)
│   │   │   └── stats.routes.js    # /stats/globales, /stats/site/:id
│   │   ├── services/
│   │   │   ├── wireguardService.js # Allocation de sous-réseaux et clés Curve25519
│   │   │   ├── onboardingService.js # Compilation template RouterOS (.rsc)
│   │   │   ├── mikrotikService.js # Pilotage API RouterOS (/ip/hotspot/user/add)
│   │   │   └── ticketService.js   # Code unique sécurisé, QR Code PNG, vente
│   │   ├── templates/
│   │   │   └── onboarding-template.rsc # Template RouterOS complet
│   │   └── app.js                 # Application Express principale
│   ├── .env.example
│   └── package.json
│
├── lib/                           # Application Flutter
│   ├── main.dart                  # Point d'entrée avec MultiProvider et AuthState
│   ├── core/
│   │   ├── api/
│   │   │   ├── api_client.dart    # Client Dio avec intercepteur JWT
│   │   │   └── endpoints.dart     # URLs backend
│   │   ├── auth/
│   │   │   ├── auth_service.dart  # Gestion de session, token et accès démo
│   │   │   └── role_guard.dart    # Garde d'accès par rôle
│   │   ├── models/
│   │   │   ├── site_model.dart    # Modèle de site Mikrotik
│   │   │   ├── ticket_model.dart  # Modèle de ticket WiFi
│   │   │   ├── profil_model.dart  # Modèle de pass tarifaire
│   │   │   └── user_model.dart    # Modèle utilisateur et rôles
│   │   └── theme/
│   │       └── app_theme.dart     # Thème moderne Indigo / Cyan / Dark Slate
│   ├── features/
│   │   ├── auth/
│   │   │   └── login_screen.dart  # Écran de connexion avec boutons démo rapide
│   │   ├── admin/
│   │   │   ├── dashboard_admin_screen.dart # Navigation et indicateurs clés
│   │   │   ├── sites_list_screen.dart      # Liste complète et test ping
│   │   │   ├── validation_inscription_screen.dart # Validation sites en attente
│   │   │   └── stats_globales_screen.dart  # Statistiques globales et ventes en direct
│   │   ├── agent/
│   │   │   ├── generation_ticket_screen.dart # Vente et génération instantanée
│   │   │   ├── historique_ventes_screen.dart # Historique des ventes de l'agent
│   │   │   └── impression_ticket_widget.dart # Impression thermique et PDF (80mm)
│   │   └── proprietaire/
│   │       ├── inscription_site_screen.dart  # Formulaire d'ajout de site
│   │       ├── telechargement_script_screen.dart # Copie et export du script .rsc
│   │       └── suivi_site_screen.dart        # Suivi en attente / actif
│   ├── shared/
│   │   ├── widgets/
│   │   │   ├── ticket_card.dart        # Carte visuelle du ticket
│   │   │   ├── qr_code_widget.dart     # Widget QR code
│   │   │   └── profil_form_widget.dart # Formulaire d'édition de profil
│   │   └── utils/
│   │       └── formatters.dart         # Formatage monnaie (FCFA), dates et durées
│   └── routes/
│       └── app_router.dart             # Routing dynamique selon le rôle
├── pubspec.yaml
└── test/
    └── widget_test.dart
```

---

## 3. Démarrage Rapide

### A. Démarrer le Backend Node.js

1. Rendez-vous dans le dossier `backend/` :
   ```bash
   cd backend
   ```
2. Configurez votre chaîne de connexion MariaDB / MySQL dans `.env` :
   ```bash
   DATABASE_URL="mysql://root:votre_mot_de_passe@localhost:3306/nafa_wifi"
   ```
3. Exécutez les migrations et le seed initial :
   ```bash
   npx prisma db push
   npm run prisma:seed
   ```
4. Lancez le serveur :
   ```bash
   npm start
   # ou en mode développement watch :
   npm run dev
   ```
   L'API sera accessible sur `http://localhost:3000` (Healthcheck : `http://localhost:3000/health`).

#### Comptes de démonstration inclus dans le seed :
- **Admin** : `admin@nafawifi.com` / `admin123`
- **Propriétaire** : `proprio@nafawifi.com` / `proprio123`
- **Agent** : `agent@nafawifi.com` / `agent123`

---

### B. Lancer l'Application Flutter

1. À la racine du projet :
   ```bash
   flutter pub get
   ```
2. Lancer sur Chrome (Web) :
   ```bash
   flutter run -d chrome
   ```
3. Lancer sur Linux Desktop :
   ```bash
   flutter run -d linux
   ```
4. Générer l'APK Android :
   ```bash
   flutter build apk --release
   ```

*Note : L'écran de connexion dispose de boutons d'accès rapide (**Admin**, **Proprio**, **Agent**) permettant de tester l'interface même hors connexion.*

---

## 4. Onboarding d'un Routeur Mikrotik

1. Le propriétaire inscrit son site sur l'application (`Espace Propriétaire` > `Nouveau Site`).
2. Le backend alloue automatiquement un sous-réseau privé WireGuard (ex: `10.99.10.2/30`) et compile le script RouterOS `.rsc`.
3. Le propriétaire copie le script depuis l'écran `Téléchargement du script`.
4. Sur le Mikrotik (via Winbox ou SSH), il ouvre le **Terminal** et colle le script :
   - L'interface WireGuard `wg-nafa` est créée avec le keepalive 25s.
   - L'adresse IP du tunnel est affectée.
   - Le service API RouterOS (port 8728) est activé.
   - Un webhook de check-in est immédiatement envoyé au backend pour passer le site en statut **ACTIF**.
# NAfaWifiZone
