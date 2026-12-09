# OmniStay — hôtels & résidences

> **Dépôt privé (code source).** Les installateurs (.apk, .exe, .dmg) et le site sont publiés automatiquement dans le dépôt public **gorane675-ship-it/omnistay-telechargements** (page des versions + GitHub Pages : https://gorane675-ship-it.github.io/omnistay-telechargements/). Secrets requis : `ANDROID_KEYSTORE_B64`, `ANDROID_KS_PASS`, `PUBLIC_REPO_TOKEN`.

Recherche d’hôtels et de résidences (le plus proche et disponible), réservation à distance avec formule nuit (pièce d’identité + paiement mobile), QR d’accueil vérifié en vert chez le gérant, clé digitale, portes à déverrouillage QR et extinction automatique de l’éclairage — sur la base de la gestion hôtelière sans papier OmniStay.

Ce dépôt fabrique automatiquement, à chaque envoi de fichiers :

| Fichier | Pour quoi |
|---|---|
| `OmniStay-x.y.z.apk` | Téléphones et tablettes Android 7 ou plus |
| `OmniStay-x.y.z.exe` | Ordinateurs Windows 10 / 11 |
| `OmniStay-web-x.y.z.zip` | Site web installable (à mettre en ligne) |

Les fichiers prêts apparaissent dans **Releases** (colonne de droite), environ 5 minutes après l'envoi.

## Mettre à jour OmniStay
1. Remplacez `web/index.html` par le nouveau fichier `OmniStay.html` (renommé en `index.html`).
2. Validez (« Commit changes »). Le numéro de version est lu dans le fichier.
3. Téléchargez le nouvel APK / EXE dans **Releases**. Sur Android, installez-le par-dessus : les données sont conservées.

## Important
- **Dépôt privé obligatoire** : il contient la clé de signature Android (`android/app/release.keystore`) et son mot de passe (dans `.github/workflows/build.yml`).
  Sans cette clé, impossible de publier une mise à jour qui s'installe par-dessus l'ancienne. Gardez-en une copie hors de GitHub.
- La clé d'administrateur des mises à jour (`OmniStay-cle-admin.json`) ne doit **jamais** être mise dans ce dépôt.
- En cas d'échec de construction, le journal est enregistré dans la branche `build-logs`.

## Structure
- `web/` : l'application (fichier unique `index.html`), le manifeste et le service hors ligne.
- `android/` : application Android (WebView + passerelle : fichiers, partage WhatsApp, impression PDF, notifications).
- `exe/` : lanceur Windows (Go) qui ouvre OmniStay dans une fenêtre Edge/Chrome dédiée ; données dans `%LOCALAPPDATA%\OmniStay`.

## Ce que fabrique GitHub à chaque envoi
| Fichier | Pour quoi |
|---|---|
| `OmniStay-x.y.z.apk` | Android 7 ou plus |
| `OmniStay-x.y.z.exe` | Windows 10 / 11 |
| `OmniStay-x.y.z-mac.zip` | Mac (Intel et Apple Silicon), macOS 11 ou plus |
| `OmniStay-web-x.y.z.zip` | Le site : application + page `telecharger.html` + dossier `telecharger/` avec l'APK, l'EXE et le Mac |

**iPhone / iPad** : l'application s'installe depuis le site (Safari › Partager › Sur l'écran d'accueil). Une version App Store demande un Mac avec Xcode et un compte Apple Developer (99 $/an).

## Serveur commun
**Déjà en place** : projet Supabase `omnistay` (qmqjupowvamlhdjuikah), schéma installé, fonction `cinetpay` déployée (vérification JWT désactivée), adresse et clé publique renseignées dans `web/index.html`.

### Pour le refaire ailleurs — 15 minutes
1. Créez un projet gratuit sur **supabase.com** (région Europe).
2. **SQL Editor** › New query › collez `supabase/schema.sql` › **Run**.
3. **Project Settings › API** : copiez l'**URL** et la clé **anon public**.
4. Dans `web/index.html`, remplissez `<meta name="omnistay-serveur" content="URL|CLÉ-ANON">` puis envoyez : l'application publique (site, APK, EXE, Mac) cherche alors dans tous les hôtels inscrits.
5. Dans chaque hôtel : Direction › Réglages › **Serveur commun** › Enregistrer et publier (un secret propre à l'hôtel est généré ; ne le donnez à personne).

## Paiement en ligne automatique (CinetPay)
1. Ouvrez un compte marchand sur **cinetpay.com** ; notez l'**API KEY** et le **SITE ID**.
2. Installez l'outil Supabase puis :
   ```
   supabase login
   supabase link --project-ref VOTRE_REF
   supabase secrets set CINETPAY_APIKEY=... CINETPAY_SITE_ID=...
   supabase functions deploy cinetpay --no-verify-jwt
   ```
3. Dans l'hôtel : Réglages › Serveur commun › cochez **Paiement en ligne automatique**.
Le client paie (Wave, Orange Money, MTN, Moov, carte) ; CinetPay prévient le serveur, qui revérifie la transaction ; le billet passe au vert chez le gérant sans vérification manuelle. La clé CinetPay ne quitte jamais le serveur.

## Version 2.1
- Android : autorisations caméra (lecture des QR) et position (établissement le plus proche) demandées à la première utilisation.
- Les serrures et l’éclairage se pilotent par adresses https (webhooks) à renseigner dans Direction › Réglages › Portes QR & éclairage.
