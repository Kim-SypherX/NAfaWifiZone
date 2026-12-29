# Lab Virtuel Multi-Routeurs MikroTik CHR (RouterOS v7 + WireGuard)

Ce laboratoire fait tourner **3 vrais routeurs virtuels MikroTik CHR 7.16.2** (accélérés par KVM, ~192 Mo RAM chacun) reliés à votre backend local via un **vrai concentrateur WireGuard (`wg-nafa-hub`)**, sans nécessiter `sudo`.

## Topologie déployée

| Routeur VM | Station Nafa | Propriétaire | SSH local | WebFig local | Rôle de test |
|---|---|---|---|---|---|
| `chr-1` | **Lab CHR-1 Centre-Ville** | `proprio@nafawifi.com` | `127.0.0.1:2211` | `http://127.0.0.1:18081` | Station principale |
| `chr-2` | **Lab CHR-2 Grand-Marche** | `proprio@nafawifi.com` | `127.0.0.1:2212` | `http://127.0.0.1:18082` | Roaming & multi-stations même propriétaire |
| `chr-3` | **Lab CHR-3 Concurrent** | `proprio2.lab@nafawifi.com` | `127.0.0.1:2213` | `http://127.0.0.1:18083` | Isolation stricte entre propriétaires |

- **Identifiants admin local des VMs CHR** : `admin` / `NafaLab2026!`
- **Pilotage plateforme Nafa** : utilisateur restreint `nafa_api` sur le port `8728` à travers le tunnel WireGuard `10.99.X.2`.

## Commandes

```bash
# 1. Démarrer le hub WireGuard + les 3 MikroTik CHR + exécuter l'onboarding .rsc réel
./lab/lab.sh up

# 2. Afficher l'état des tunnels WireGuard et le ping API 8728 des 3 routeurs
./lab/lab.sh status

# 3. Lancer la suite complète de tests E2E multi-routeurs (API 8728, SiraPay -> Hotspot, Roaming RADIUS)
./lab/lab.sh test

# 4. Si vous inscrivez un nouveau site depuis l'interface Flutter, synchroniser sa clé sur le hub WireGuard :
./lab/lab.sh sync-wg

# 5. Arrêter les 3 VMs et retirer l'interface wg-nafa-hub (ajouter --clean pour réinitialiser les disques)
./lab/lab.sh down
```

