---
name: Numéro d’inscription pour PPay
description: Règle choisie pour le téléphone transmis lors de l’ouverture d’un pay-in PPay.
---

Pour les pay-in PPay, transmettre le numéro local du compte d’inscription dans `customerPhone`, après validation du format exigé pour le pays. En Côte d’Ivoire, transmettre également ce numéro dans `extParam`.

**Why:** l’utilisateur a demandé que PPay reçoive le numéro d’inscription pour ouvrir la page de paiement et a choisi de le transmettre aussi dans `extParam` en Côte d’Ivoire, même si le fournisseur peut s’en servir comme compte de paiement.

**How to apply:** conserver cette règle quand le flux de pay-in PPay ou le formulaire d’inscription change; ne pas remplacer le numéro par WhatsApp ou un numéro de paiement saisi sur la page de dépôt.
