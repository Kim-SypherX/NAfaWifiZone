# Serveur RADIUS Central & Roaming Inter-Stations — Nafa WiFi Zone

Ce document détaille l'architecture et la mise en service du serveur **FreeRADIUS central** connecté aux routeurs MikroTik via **WireGuard**, permettant à un ticket vendu sur une station (ex: Secteur 10) de fonctionner sur n'importe quelle autre station active du même propriétaire (ex: Secteur 25).

---

## 1. Architecture

```
[ Client WiFi ]
       │
       ▼
[ MikroTik Secteur 10 ]  (IP Tunnel 10.99.10.2)
[ MikroTik Secteur 25 ]  (IP Tunnel 10.99.25.2)
       │  (Tunnel WireGuard 10.99.0.0/16)
       ▼
[ Serveur Central Linux ]
   ├── Port UDP 1812/1813 : FreeRADIUS 3 (Serveur virtuel "nafa")
   │         │
   │         ▼ (Module rlm_rest HTTP POST)
   └── Port TCP 3000      : Backend Nafa (/radius/authorize, /radius/accounting)
             │
             ▼
       [ Base MySQL / Prisma ] (Tickets, Sites, Sessions RADIUS)
```

### Principes Clés
1. **Cloisonnement par propriétaire** : Un ticket est valable uniquement sur les stations appartenant au **même propriétaire** (`Site.proprietaireId`). Deux propriétaires distincts restent strictement isolés.
2. **Identification de la station** : Le routeur envoie ses requêtes depuis son adresse tunnel WireGuard (`10.99.X.2`). Le sous-réseau `X` identifie de façon certaine la station (`Site.subnetOctet`).
3. **Moteur d'autorisation** :
   - Statut requis : `VENDU` ou `ACTIF` (les tickets en stock `DISPONIBLE` sont rejetés).
   - Première connexion : enregistrement de `usedAt`, `expiresAt` (durée de la formule) et `usedSiteId`.
   - Anti-partage / Fraude : un seul appareil connecté à la fois par ticket (contrôle par adresse MAC).
4. **Comptabilité (Accounting)** : Suivi en direct du temps de connexion et des octets consommés (`RadiusSession`).

---

## 2. Prérequis Base de Données MySQL

Sur Kali Linux / Ubuntu, MySQL root utilise souvent `auth_socket`. Pour que le backend puisse persister les tickets et sessions :

```bash
# 1. Ouvrir le prompt MySQL en root
sudo mysql

# 2. Créer la base et un utilisateur dédié
CREATE DATABASE IF NOT EXISTS nafa_wifi CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS 'nafa'@'localhost' IDENTIFIED BY 'nafa_secret_pass';
GRANT ALL PRIVILEGES ON nafa_wifi.* TO 'nafa'@'localhost';
FLUSH PRIVILEGES;
EXIT;
```

Mettre à jour `backend/.env` :
```env
DATABASE_URL="mysql://nafa:nafa_secret_pass@localhost:3306/nafa_wifi"
```

Appliquer le schéma Prisma et charger les données :
```bash
cd backend
npx prisma db push
npm run prisma:seed
```

---

## 3. Installation Automatisée de FreeRADIUS

Le script `radius/install.sh` est entièrement **idempotent**. Il installe les paquets nécessaires, configure le module REST, le serveur virtuel `nafa`, et insère les clients WireGuard dans `clients.conf` :

```bash
cd /home/le_vide/Desktop/NafaWifiZone
sudo ./radius/install.sh
```

Le script effectue automatiquement :
- `apt install -y freeradius freeradius-rest freeradius-utils`
- La génération sécurisée de `RADIUS_SECRET` et `RADIUS_API_TOKEN` dans `backend/.env`.
- Le déploiement de `nafa_rest` et du serveur virtuel `nafa`.
- L'autorisation du bloc WireGuard `10.99.0.0/16` dans `clients.conf`.
- La validation de la syntaxe (`freeradius -C`) et le démarrage du service.

Après l'installation, redémarrer le backend Node.js :
```bash
cd backend
node src/app.js
```

---

## 4. Déploiement sur les Routeurs MikroTik

Lorsque `RADIUS_ENABLED=true` est activé dans `.env`, tout nouveau script d'onboarding généré via la plateforme intègre automatiquement la section **11b** :

```routeros
# Client RADIUS Nafa central
/radius remove [find comment="Nafa RADIUS central"]
/radius add service=hotspot address=10.99.X.1 secret="<RADIUS_SECRET>" src-address=10.99.X.2 timeout=3s comment="Nafa RADIUS central"
/ip hotspot profile set [find name="nafa-hs-profile"] use-radius=yes radius-accounting=yes radius-interim-update=received
```

- Le profil permanent `famille` du gérant reste stocké en local sur le routeur et continue de fonctionner même en cas de coupure du tunnel VPN.
- Les tickets clients sont validés dynamiquement auprès du serveur central.

---

## 5. Tests et Diagnostic

### Test unitaire local (sans FreeRADIUS actif)
Pour valider toute la logique de décision, de roaming et d'accounting :
```bash
cd backend
node test-radius.js
```

### Test d'authentification en ligne de commande (avec FreeRADIUS actif)
Simuler une requête émise par le routeur de la station 25 (`10.99.25.2`) pour le ticket `222222` :
```bash
echo "User-Name=222222,User-Password=222222,NAS-IP-Address=10.99.25.2,Calling-Station-Id=AA-BB-CC-DD-EE-01" \
  | radclient -x 127.0.0.1:1812 auth $(grep RADIUS_SECRET backend/.env | cut -d= -f2 | tr -d '"')
```
Une réponse `Received Access-Accept` confirme la validité.

### Mode Debug interactif FreeRADIUS
Pour visualiser en temps réel les échanges de paquets RADIUS et les appels HTTP REST :
```bash
sudo systemctl stop freeradius
sudo freeradius -X
```

### Consultation des sessions actives
Le backend expose un point d'entrée pour suivre les sessions RADIUS en temps réel :
```bash
curl -H "Authorization: Bearer <TOKEN>" http://localhost:3000/radius/sessions
```
