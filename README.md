# FinTrack

Application mobile de gestion financière personnelle, **offline first**, conforme au
cahier des charges `chatgpt-exports/cahier-des-charges-financier-6b0d3489/`.

Décisions produit (§23, options recommandées) : nom **FinTrack** · Drive manuel +
automatique · propriétaires multiples · multi-devises · PIN + biométrie.
Les trois versions du §19 (V1 essentielle, V2 avancée, V3 premium) sont implémentées.

## Démarrer

```bash
cd app
flutter pub get
dart run build_runner build      # après toute modification du schéma Drift
flutter run                      # ou : flutter build apk --release
flutter test                     # 62 tests
```

Flutter 3.47 / Dart 3.13 · Android `minSdk 23` · package `dev.jospindev.fintrack`.

## Architecture

```
lib/
├── core/
│   ├── database/      schéma Drift (20 tables du §13), migrations v1 → v2
│   ├── ledger/        moteur financier : drafts, double écriture, requêtes réactives
│   ├── money/         Money en unités mineures entières, devises, formatage
│   ├── recurring/     opérations récurrentes et frais bancaires mensuels
│   ├── budgets/       budgets et alertes 70 / 90 / 100 %
│   ├── debts/         dettes et créances
│   ├── insights/      assistant financier (règles locales)
│   ├── analytics/     patrimoine sur 12 mois, jours de dépense, coût des frais
│   ├── export/        PDF, Excel, CSV
│   ├── attachments/   justificatifs photo
│   ├── backup/        archive chiffrée + transport Google Drive
│   ├── security/      PIN, biométrie, verrouillage par inactivité
│   └── providers/     graphe Riverpod
├── features/          un dossier par écran
├── shared/widgets/    primitives UI et animations
├── app_router.dart    go_router, transitions de page
└── main.dart          amorçage, verrou, tâches de fond
```

### Le moteur financier

Tout changement d'état financier passe par `LedgerService`.

* **Montants entiers.** `Money` = unités mineures (`int`) + devise. Additionner deux
  devises lève une exception au lieu de produire un faux total.
* **Double écriture atomique.** Une opération = N mouvements débit/crédit dans une
  seule transaction SQL.
* **Frais séparés.** Un frais est une écriture distincte (`entry_kind = 'fee'`),
  jamais fondue dans le principal.
* **Solde dérivé.** `solde = initial + crédits − débits` sur les écritures validées ;
  la colonne de solde n'est qu'un cache recalculable.
* **Rien ne disparaît.** Une opération validée est annulée (motif obligatoire) ou
  contre-passée, jamais supprimée.
* **Dettes et transferts** déplacent l'argent sans compter en revenu ni en dépense.

Vérifié par test : retirer 100 000 BIF avec 2 000 de frais débite 102 000, et les
rapports montrent 100 000 de dépense et 2 000 de frais, séparément.

## Écran de lancement

Deux couches, pour un enchaînement sans éclair blanc :

1. **Fenêtre native Android** (`android/app/src/main/res`) : un simple fond bleu nuit
   `#00143A`, sans l'icône Flutter par défaut qu'Android 12+ afficherait sinon.
2. **Écran Flutter** (`features/splash/`) dans le même bleu, affiché pendant le vrai
   travail de démarrage orchestré par `core/bootstrap/app_bootstrap.dart` :
   ouverture de SQLite (et migration éventuelle), chargement des paramètres,
   décision du verrouillage PIN, rattrapage des opérations récurrentes. La barre
   avance à chaque étape et l'écran disparaît dès la dernière, **sans délai
   artificiel** : moins d'une seconde, fondu compris, sur une base saine.

Si une étape échoue (stockage plein pendant une migration, par exemple), l'écran
affiche l'erreur et un bouton « Réessayer » au lieu de tourner indéfiniment, et le
tableau de bord n'est jamais construit sur une base illisible.

Seuls le logo et l'illustration centrale sont des images (`assets/splash/`),
détourées de la maquette ; le nom, les textes, les pictogrammes, le fond et la
progression sont dessinés par Flutter pour rester nets sur tout écran. Sur les
petits téléphones, le sous-titre puis la rangée d'atouts s'effacent pour garder
les illustrations lisibles.

## Frais bancaires mensuels

Sur un portefeuille de type banque, carte ou épargne, la section **Frais mensuels**
permet d'indiquer un montant et un jour (le 1er par défaut). Le moteur récurrent
prélève ce montant chaque mois et l'enregistre dans l'historique **comme frais**,
daté du bon jour.

Android ne garde pas une application active en permanence : rien ne peut s'exécuter
« à minuit le 1er ». Le prélèvement est donc fait **à la prochaine ouverture** de
l'application (ou à son retour au premier plan), daté du 1er. Si l'application n'a
pas été ouverte pendant trois mois, les trois mois sont rattrapés, un prélèvement
chacun. Garanties testées : jamais deux fois le même mois, même avec deux
exécutions simultanées ; un nouveau montant ne s'applique qu'aux mois suivants ;
un portefeuille archivé n'est plus prélevé ; le 31 devient le 30 ou le 28 les mois
courts, puis revient au 31.

## Google Drive

L'application utilise le client OAuth **Android** du projet Google Cloud (package
`dev.jospindev.fintrack` + SHA-1 de la clé de signature). Aucun identifiant n'est
placé dans le code : Google reconnaît l'application par sa signature. Seule la
permission `drive.appdata` est demandée — un dossier caché propre à l'application,
sans accès aux fichiers de l'utilisateur.

Pour que la connexion fonctionne, dans la console Google Cloud :

1. **API Google Drive** activée.
2. **Client OAuth Android** avec le package `dev.jospindev.fintrack` et le SHA-1 de
   la clé qui signe l'APK. Il en faut un par clé : celui du keystore de debug
   (`78:F0:FF:25:23:48:1B:46:F8:18:99:B3:82:B2:A3:B9:3A:DE:B9:97` sur ce poste) et
   celui du keystore de release.
3. **Écran de consentement** : tant qu'il est en mode « Test », ajouter l'adresse
   Gmail utilisée comme *utilisateur test*.

Le `GOOGLE_DRIVE_ID_CLIENT_AUTH` du fichier `.env` n'est lu par rien : un client
Android ne s'utilise pas par son identifiant. Il ne servirait que si un client Web
était ajouté plus tard.

### Mot de passe de sauvegarde

Les archives sont chiffrées en AES-256 avec une clé **dérivée d'un mot de passe**
(PBKDF2-HMAC-SHA256, 120 000 itérations, sel aléatoire dans l'en-tête). Sur le
téléphone, la clé dérivée est mémorisée dans le coffre sécurisé : les sauvegardes
automatiques ne demandent rien. Sur un nouveau téléphone, il suffit de saisir le
mot de passe pour restaurer.

Une restauration : vérifie l'empreinte SHA-256 et refuse toute archive corrompue,
d'un mauvais mot de passe ou d'une version de schéma plus récente ; exige une
confirmation ; crée une copie de sécurité de l'état actuel ; conserve les réglages
propres au téléphone (PIN, empreinte, liaison Drive) ; recalcule les soldes depuis
les écritures.

## Couverture du cahier des charges

| Module | Contenu |
|---|---|
| Tableau de bord | patrimoine multi-devises animé, masquage par défaut, revenus / dépenses / frais avec delta M-1, alertes de budget, aperçu de l'assistant, carrousel de cartes |
| Portefeuilles | création, propriétaire, type, devise, solde initial, frais mensuels, dégradés, icônes, numéro masqué, recherche, groupement par propriétaire, rapprochement, archivage |
| Transactions | dépense, revenu, transfert, retrait, dépôt, réception, remboursement, transfert externe, frais, correction, contre-passation ; frais séparés ; débit total en direct ; taux daté inter-devises ; justificatifs photo |
| Personnes | fiches, totaux par devise, séparation stricte du patrimoine |
| Objectifs | cible, échéance, priorité, suivi manuel ou adossé à un portefeuille, effort mensuel calculé |
| Budgets (V2) | global (frais inclus) ou par catégories ; hebdo / mensuel / annuel ; alertes 70 / 90 / 100 % une fois par période ; reste par jour ; projection de fin de période |
| Dettes (V2) | prêts et emprunts, échéances, remboursements partiels, mouvement de portefeuille facultatif, retard signalé |
| Récurrentes (V2) | automatiques ou sur confirmation ; quotidien à annuel ; pause, saut, rattrapage |
| Justificatifs (V2) | photo ou galerie, stockage privé, visionneuse plein écran |
| Rapports | donut par catégorie, tendance 6 mois, comparaison mensuelle, répartition par portefeuille, export PDF / Excel / CSV |
| Assistant (V3) | taux d'épargne, frais excessifs, hausse d'une catégorie, dépense inhabituelle, budget à risque, objectif hors de portée, dette en retard, argent dormant, projection de fin de mois, jour de dépense dominant |
| Analyses (V3) | patrimoine sur 12 mois, dépenses par jour de semaine, coût réel des frais par portefeuille, principaux bénéficiaires |
| Hors ligne | tout fonctionne sans réseau ; seul Drive en a besoin |
| Sécurité | PIN salé et étiré, empreinte, verrouillage par inactivité, masquage en arrière-plan, journal d'audit |

## Limites connues

* **Langues.** Les textes sont en français dans le code. Le Kirundi, l'anglais et le
  Kiswahili demandés au §16 nécessitent d'extraire les chaînes vers des fichiers ARB.
* **Alertes de budget.** Elles s'affichent dans l'application (au moment de la
  dépense et sur le tableau de bord), pas en notification système.
* **Justificatifs et sauvegarde.** Les photos restent sur le téléphone : l'archive
  contient les données, pas les images.
* **Empreinte digitale.** Une application Android ne peut pas enregistrer une
  empreinte elle-même. FinTrack ouvre l'écran d'enregistrement du système, puis
  demande l'empreinte pour activer le déverrouillage.

## Tests

| Fichier | Couvre |
|---|---|
| `ledger_test.dart` | tableau de validation du §17 : frais, transferts, devises, atomicité, annulation, contre-passation, cache, rapprochement |
| `recurring_test.dart` | frais mensuels : premier prélèvement, rattrapage, jamais deux fois, exécutions concurrentes, archivage, jour 31 |
| `v2_features_test.dart` | budgets et alertes, dettes, frais sans principal |
| `backup_test.dart` | mot de passe, restauration sur un autre téléphone, archive corrompue, confirmation, schéma futur, réglages préservés |
| `migration_test.dart` | une vraie base v1 sur disque rouverte en v2 : colonnes ajoutées, données intactes, fonctions v2 opérationnelles |
| `splash_test.dart` | écran de lancement sans débordement sur Galaxy A13, petit téléphone 360 × 640 et police à 130 % ; erreur avec « Réessayer » ; base illisible ; disparition dès la fin du démarrage, sans délai ajouté |
| `app_layout_test.dart` | l'app complète sur un écran de Galaxy A13, avec des données réalistes : les 20 écrans en mode masqué et révélé, plus la feuille « + », sans débordement ni plantage |
