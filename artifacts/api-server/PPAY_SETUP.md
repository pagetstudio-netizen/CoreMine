# Configuration PPay

L’API PPay est appelée uniquement par le serveur Node.js. Ne placez jamais les
clés privées dans Flutter, le dépôt Git ou une variable exposée au navigateur.

## Identifiants marchands

Le panneau interroge un compte marchand par pays afin d’afficher un solde
distinct pour chacun. Ajouter les trois valeurs PPay comme secrets du serveur :

| Pays | Marchand | Application | Clé privée |
| --- | --- | --- | --- |
| Togo | `PPAY_TG_MCH_NO` | `PPAY_TG_APP_ID` | `PPAY_TG_PRIVATE_KEY` |
| Bénin | `PPAY_BJ_MCH_NO` | `PPAY_BJ_APP_ID` | `PPAY_BJ_PRIVATE_KEY` |
| Côte d’Ivoire | `PPAY_CI_MCH_NO` | `PPAY_CI_APP_ID` | `PPAY_CI_PRIVATE_KEY` |
| Cameroun | `PPAY_CM_MCH_NO` | `PPAY_CM_APP_ID` | `PPAY_CM_PRIVATE_KEY` |

Ces secrets doivent être configurés séparément dans Replit et dans les variables
d’environnement du processus Node.js sur Plesk.

## Notifications et retraits Togo

- `PPAY_NOTIFY_BASE_URL` est l’origine publique du serveur API, sans `/api` à
  la fin. PPay ajoutera `/api/ppay/callback/payin` ou
  `/api/ppay/callback/payout`.
- Pour les retraits Togo, la documentation générale PPay demande `BANK_CARD`
  et indique `bank` comme valeur fixe de `accountCode` quand aucun code bancaire
  n’est fourni. Aucun code TMoney/Flooz distinct n’est publié dans la liste des
  38 pages de documentation consultées; le serveur utilise donc `bank` pour les
  opérateurs Togo pris en charge.
- Les codes de paiement documentés sont 710 (Togo), 850 (Bénin), 837 (Côte
  d’Ivoire) et 890 (Cameroun) pour les dépôts. La documentation indique aussi
  Wave comme code de retrait `6` en Côte d’Ivoire; Bénin utilise `Bank` et le
  Cameroun `MTN` ou `ORANGE`.

Références officielles :

- [Paiement sortant](https://docs.ppaypros.com/showdoc/prefix_payout.md)
- [Codes de paiement entrant](https://docs.ppaypros.com/showdoc/prefix_387a11530b476fe1c8946b32e796795c.md)

Les montants PPay sont convertis en unités mineures selon la documentation du
fournisseur. Après configuration, faire d’abord un dépôt et un retrait de faible
montant par pays, puis contrôler les références et les statuts avant l’usage
courant.
