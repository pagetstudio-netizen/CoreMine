# CoreMine

Application Flutter CoreMine exécutée en aperçu web sur Replit, sans modification du design ni de l'interface.

## Run & Operate

- Workflow principal : `artifacts/core-mine: web` (`pnpm --filter @workspace/core-mine run dev`) — sert le build Flutter Web sur le port `PORT` via le serveur Node.js `artifacts/core-mine/server.js`.
- Réinstaller les dépendances Flutter : `cd artifacts/core-mine/core_mine && flutter pub get`
- Recompiler la version web après modification Dart : `cd artifacts/core-mine/core_mine && taskset -c 0 flutter build web --release --no-web-resources-cdn --pwa-strategy=none`
- Build de production : `pnpm --filter @workspace/core-mine run build` (compile Flutter web et copie le résultat dans `artifacts/core-mine/dist/public`).

## Stack

- Flutter 3.32.0 (Dart 3.8.0) via dépendance système Nix `flutter`
- Backend & Auth actifs : API Node.js CoreMine + PostgreSQL Replit, avec connexion téléphone et mot de passe
- Supabase : configuration cliente et migrations conservées pour une reconnexion future (`USE_SUPABASE_BACKEND=true`)
- Schéma Replit : `pnpm --filter @workspace/db run push` (base de développement vide au démarrage)
- Premier administrateur : définir les secrets `INITIAL_ADMIN_PHONE` (numéro local), `INITIAL_ADMIN_COUNTRY_ISO` (code ISO, indicatif ou nom du pays actif), `INITIAL_ADMIN_PASSWORD` (12 caractères minimum) et `INITIAL_ADMIN_PIN` (6 chiffres), puis lancer une seule fois `pnpm --filter @workspace/api-server run bootstrap-admin`. La commande crée le compte, le profil et les accès admin; elle refuse de modifier un compte ou s’il existe déjà un administrateur.
- Accès admin : le logo de la page d’accueil ouvre le panneau uniquement après vérification du rôle; le serveur continue d’exiger le rôle admin et le PIN. Le chemin du panneau reste visible dans l’application web et n’est pas traité comme un secret de sécurité.
- Pays et opérateurs : configuration stockée dans PostgreSQL, chargée dynamiquement par le site et modifiable dans l’onglet « Pays » du panel admin.
- Service client : canal Telegram ou WhatsApp configurable dans « Réglages » admin; aucune URL de contact par défaut dans le code, et le bouton reste masqué tant qu’il est désactivé ou sans lien valide.
- Gains produits : crédit automatique côté serveur toutes les 24 heures, à partir de l’heure d’achat, jusqu’à la fin du cycle; aucun bouton de réclamation manuelle.
- Catalogue initial vide : `pnpm --filter @workspace/api-server run seed-country-catalog` ajoute Togo, Bénin, Côte d’Ivoire et Cameroun avec les opérateurs validés. La commande ne remplace jamais un catalogue déjà présent; le bootstrap du premier admin initialise aussi les valeurs absentes.
- Destinations de paiement (numéro marchand / lien) : à saisir dans le panel admin. Le catalogue `Produits` reste à remplir avec les valeurs approuvées.
- Serveur web de prévisualisation : Node.js (`artifacts/core-mine/server.js`) avec support des routes GoRouter
- Sécurité API : régler `TRUST_PROXY_HOPS` selon le nombre de reverse proxies (1 par défaut) ; définir `CORS_ALLOWED_ORIGINS` avec les origines exactes si le site et l’API sont sur des domaines différents.
- Contrôles API : RPC privés authentifiés par défaut; seules la validation du code de parrainage, la liste des pays et le lien du service client sont des lectures RPC publiques. Les écritures REST directes sont désactivées, les tables privées sont limitées au propriétaire, et les opérations admin passent par les RPC avec rôle et code d’accès. Les callbacks PPay vérifient la signature puis confirment tout succès auprès de PPay avant mise à jour.
- Préparer un paquet déployable sur Plesk : `pnpm --filter @workspace/core-mine run build:plesk` (archive dans `generated-artifacts/coremine-plesk.zip`)

## Where things live

- `artifacts/core-mine/core_mine/` — code source Flutter intact (`lib/`, `assets/`, `web/`, `android/`, `ios/`, `pubspec.yaml`)
- `artifacts/core-mine/flutter-scripts/serve_web.py` — serveur HTTP de prévisualisation web pour Flutter
- `artifacts/core-mine/supabase/` — fichiers Supabase d'origine

## User preferences

- Ne rien modifier au code, au design ni à l'interface sans permission explicite.
- Toujours exécuter le travail directement ici sans créer de tâches.
