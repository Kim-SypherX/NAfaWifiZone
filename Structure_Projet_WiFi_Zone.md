# Structure du projet — Plateforme WiFi Zone (Mikrotik)

Document de référence pour guider le développement (backend Node.js + app Flutter unique).
À utiliser comme base de scaffolding dans Antigravity.

---

## 1. Vue d'ensemble de l'architecture

```
┌─────────────────────┐        REST API (HTTPS)        ┌──────────────────────┐
│   App Flutter        │ ─────────────────────────────► │   Backend Node.js     │
│  (Web + APK, 1 seul   │ ◄───────────────────────────── │  Express + Prisma     │
│   codebase, 3 rôles)  │                                 │  + MySQL              │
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

**3 rôles dans la même app Flutter** :
- **Admin** — vue globale, gestion des sites, statistiques, validation des inscriptions propriétaires
- **Agent** — génération de tickets pour son site, consultation de ses ventes
- **Propriétaire** — inscription de son site, choix des profils, téléchargement du script d'onboarding, suivi de son site

---

## 2. Structure du backend (Node.js)

```
backend/
├── prisma/
│   └── schema.prisma              # Modèles : Site, Ticket, User, Vente, Profil
├── src/
│   ├── config/
│   │   ├── database.js            # Connexion Prisma/MySQL
│   │   └── wireguard.js           # Clés/config serveur WireGuard central
│   ├── middlewares/
│   │   ├── auth.js                # Vérification JWT
│   │   └── roleGuard.js           # Restriction par rôle (admin/agent/proprio)
│   ├── routes/
│   │   ├── auth.routes.js         # Login, inscription
│   │   ├── sites.routes.js        # CRUD sites, inscription propriétaire
│   │   ├── tickets.routes.js      # Génération, historique
│   │   ├── onboarding.routes.js   # Génération script .rsc + webhook check-in
│   │   └── stats.routes.js        # Statistiques globales/par site
│   ├── services/
│   │   ├── mikrotikService.js     # Connexion + actions API RouterOS
│   │   ├── onboardingService.js   # Génération du script .rsc (Handlebars)
│   │   ├── ticketService.js       # Génération code, QR, PDF
│   │   └── wireguardService.js    # Génération paires de clés, attribution IP tunnel
│   ├── templates/
│   │   └── onboarding-template.rsc
│   └── app.js                     # Point d'entrée Express
├── .env
└── package.json
```

**Modèles Prisma à prévoir (résumé)** :
- `Site` (nom, adresse, subnetOctet, mikrotikHost/tunnelIp, statut : en_attente/actif)
- `Profil` (nom, durée, débit, prix, siteId)
- `Ticket` (code, profilId, statut, modePaiement, siteId)
- `User` (nom, email, password, rôle : admin/agent/proprietaire, siteId)
- `Vente` (ticketId, montant, date)

---

## 3. Structure de l'app Flutter

```
lib/
├── main.dart
├── core/
│   ├── api/
│   │   ├── api_client.dart        # Client HTTP (dio ou http)
│   │   └── endpoints.dart         # URLs des endpoints backend
│   ├── auth/
│   │   ├── auth_service.dart      # Login, gestion du token JWT
│   │   └── role_guard.dart        # Redirection selon le rôle
│   ├── models/
│   │   ├── site_model.dart
│   │   ├── ticket_model.dart
│   │   ├── profil_model.dart
│   │   └── user_model.dart
│   └── theme/
│       └── app_theme.dart
├── features/
│   ├── auth/
│   │   └── login_screen.dart
│   ├── admin/
│   │   ├── dashboard_admin_screen.dart
│   │   ├── sites_list_screen.dart
│   │   ├── validation_inscription_screen.dart
│   │   └── stats_globales_screen.dart
│   ├── agent/
│   │   ├── generation_ticket_screen.dart
│   │   ├── historique_ventes_screen.dart
│   │   └── impression_ticket_widget.dart
│   └── proprietaire/
│       ├── inscription_site_screen.dart      # Formulaire : nom, profils souhaités
│       ├── telechargement_script_screen.dart # Bouton "Télécharger le script .rsc"
│       └── suivi_site_screen.dart            # Statut : en attente / actif
├── shared/
│   ├── widgets/
│   │   ├── ticket_card.dart
│   │   ├── qr_code_widget.dart
│   │   └── profil_form_widget.dart
│   └── utils/
│       └── formatters.dart
└── routes/
    └── app_router.dart             # Routing + garde par rôle
```

**Packages Flutter à prévoir** :
```yaml
dependencies:
  dio: ^5.x                # appels API
  provider: ^6.x           # ou riverpod, selon préférence
  qr_flutter: ^4.x         # affichage QR code ticket
  pdf: ^3.x                # génération PDF côté client si besoin
  shared_preferences: ^2.x # stockage token JWT local
  flutter_secure_storage: ^9.x  # stockage sécurisé du token
```

---

## 4. Contrat API (endpoints principaux à développer en premier)

| Méthode | Endpoint | Rôle | Description |
|---|---|---|---|
| POST | `/auth/login` | Tous | Connexion, retourne JWT + rôle |
| POST | `/sites/inscription` | Propriétaire | Crée un site en statut `en_attente` |
| GET | `/sites/:id/script-onboarding` | Propriétaire | Génère et retourne le fichier `.rsc` |
| POST | `/onboarding/checkin` | Public (appelé par le Mikrotik) | Marque le site `actif` |
| GET | `/sites` | Admin | Liste tous les sites |
| POST | `/tickets/generer` | Agent | Crée un ticket en DB + sur le Mikrotik |
| GET | `/tickets?siteId=` | Agent/Admin | Historique des tickets |
| GET | `/stats/site/:id` | Admin/Propriétaire | Statistiques d'un site |
| GET | `/stats/globales` | Admin | Statistiques toutes plateformes |

---

## 5. Ordre de développement recommandé

1. **Backend** : modèles Prisma + migrations MySQL
2. **Backend** : `/auth/login` + JWT + rôles
3. **Flutter** : écran de login + routing par rôle (squelette des 3 espaces)
4. **Backend** : `/sites/inscription` + `/sites/:id/script-onboarding`
5. **Flutter** : écran inscription propriétaire + téléchargement script
6. **Backend** : `mikrotikService` (test sur un Mikrotik réel) + `/tickets/generer`
7. **Flutter** : écran génération de ticket (agent) + affichage QR code
8. **Backend** : `/onboarding/checkin` (webhook)
9. **Flutter + Backend** : dashboards stats (admin)
10. Tests de bout en bout sur un site pilote réel

---

## 6. Notes pour Antigravity

- Démarrer par un `flutter create` standard, puis reproduire l'arborescence `lib/` ci-dessus
- Démarrer le backend séparément (`npm init`, Express, Prisma), le connecter en dernier une fois les 2 squelettes prêts
- Le script `.rsc` (section onboarding) reste côté backend uniquement — Flutter ne fait que déclencher le téléchargement du fichier généré
