# CoreMine

Application Flutter CoreMine exécutée en aperçu web sur Replit, sans modification du design ni de l'interface.

## Run & Operate

- Workflow principal : `artifacts/core-mine: web` (`pnpm --filter @workspace/core-mine run dev`) — sert le build Flutter Web sur le port `PORT` via le serveur Node.js `artifacts/core-mine/server.js`.
- Réinstaller les dépendances Flutter : `cd artifacts/core-mine/core_mine && flutter pub get`
- Recompiler la version web après modification Dart : `cd artifacts/core-mine/core_mine && taskset -c 0 flutter build web --release --no-web-resources-cdn --pwa-strategy=none`
- Build de production : `pnpm --filter @workspace/core-mine run build` (compile Flutter web et copie le résultat dans `artifacts/core-mine/dist/public`).

## Stack

- Flutter 3.32.0 (Dart 3.8.0) via dépendance système Nix `flutter`
- Backend & Auth : projet Supabase externe déjà configuré dans le client Flutter (ne pas remplacer ni migrer)
- Serveur web de prévisualisation : Node.js (`artifacts/core-mine/server.js`) avec support des routes GoRouter
- Préparer un paquet déployable sur Plesk : `pnpm --filter @workspace/core-mine run build:plesk` (archive dans `generated-artifacts/coremine-plesk.zip`)

## Where things live

- `artifacts/core-mine/core_mine/` — code source Flutter intact (`lib/`, `assets/`, `web/`, `android/`, `ios/`, `pubspec.yaml`)
- `artifacts/core-mine/flutter-scripts/serve_web.py` — serveur HTTP de prévisualisation web pour Flutter
- `artifacts/core-mine/supabase/` — fichiers Supabase d'origine

## User preferences

- Ne rien modifier au code, au design ni à l'interface sans permission explicite.
- Toujours exécuter le travail directement ici sans créer de tâches.
