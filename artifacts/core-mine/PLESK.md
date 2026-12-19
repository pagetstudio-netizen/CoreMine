# Déploiement de CoreMine sur Plesk

## Préparer l'archive

Depuis l'espace de développement, exécutez :

```sh
pnpm --filter @workspace/core-mine run build:plesk
```

Cette commande compile Flutter Web puis crée l'archive :

```text
generated-artifacts/coremine-plesk.zip
```

L'archive contient le site compilé, le serveur Node.js et les instructions de mise en service.

## Configurer Plesk

1. Décompressez l'archive dans le répertoire de l'application Node.js du domaine.
2. Choisissez une version Node.js 18 ou plus récente.
3. Définissez le fichier de démarrage sur `server.js`.
4. Démarrez ou redémarrez l'application dans Plesk. Aucun paquet npm externe n'est nécessaire.

Le dossier `public/` contient le site Flutter prêt à servir. Le serveur utilise le port fourni par Plesk et renvoie les routes de l'application vers `index.html`.

## Autoriser l'inscription sans code de parrainage

Avant d'accepter des inscriptions sans code, appliquez le fichier
`database-migrations/20261219120000_optional_referral_code.sql` dans l'éditeur SQL
du projet Supabase. Sans cette migration, la base continuera à exiger un code,
même si le formulaire le présente comme facultatif.
