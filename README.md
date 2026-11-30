# FinTrack

Application mobile de gestion financière personnelle, **offline first**, conforme au
cahier des charges `chatgpt-exports/cahier-des-charges-financier-6b0d3489/`.

Décisions produit retenues (§23, options recommandées) : nom **FinTrack** · Drive
manuel + automatique · propriétaires multiples · multi-devises · PIN + biométrie ·
périmètre **V1 complète**.

## Démarrer

```bash
cd app
flutter pub get
dart run build_runner build      # régénère database.g.dart après toute modif du schéma
flutter run                      # ou : flutter build apk --release
flutter test                     # 26 tests du moteur financier
```

Flutter 3.47 / Dart 3.13 · `minSdk 23` (exigé par Keystore, biométrie et sqlite3).

## Architecture

```
lib/
├── core/
│   ├── database/      schéma Drift complet (20 tables du §13) + enums métier
│   ├── ledger/        moteur financier : drafts, double écriture, requêtes réactives
│   ├── money/         type Money en unités mineures entières, devises, formatage
│   ├── backup/        archive chiffrée AES-256 + vérification d'intégrité
│   ├── security/      PIN salé/étiré, biométrie, verrouillage par inactivité
│   ├── providers/     graphe Riverpod (streams Drift → UI)
│   └── theme/         design system (couleurs, typographie, rayons, espacements)
├── features/          dashboard, wallets, persons, transactions, goals, reports, settings
├── shared/widgets/    primitives UI réutilisées partout
├── app_router.dart    go_router, 4 onglets à piles indépendantes
└── main.dart          amorçage, locale fr, verrou applicatif
```

### Le point central : le moteur financier

Tout changement d'état financier passe par `LedgerService`. Rien d'autre n'écrit
dans `transactions`, `transaction_entries` ou le solde caché d'un portefeuille.

* **Montants entiers.** `Money` encapsule des unités mineures (`int`) + une devise.
  Additionner deux devises différentes lève une exception au lieu de produire un
  total faux. Aucun `double` ne touche un solde.
* **Double écriture.** Une opération logique produit N mouvements débit/crédit
  écrits dans une seule transaction SQL : soit tout est enregistré, soit rien.
* **Frais séparés.** Un frais est une écriture distincte (`entry_kind = 'fee'`),
  jamais fondue dans le principal. Les rapports distinguent donc ce qui a été
  dépensé de ce que les opérations ont coûté.
* **Solde dérivé.** `solde = solde initial + crédits − débits` sur les seules
  écritures `posted`. La colonne `cached_balance_minor` n'est qu'un cache,
  recalculable à tout moment (`recomputeAllBalances`).
* **Rien ne disparaît.** Une opération validée est *annulée* (statut `voided`,
  motif obligatoire) ou *contre-passée* (écriture inverse, les deux restent
  visibles). Jamais supprimée.

Exemple du cahier, vérifié par test : retirer 100 000 BIF avec 2 000 BIF de frais
débite **102 000 BIF**, et les rapports affichent 100 000 en dépense + 2 000 en
frais, séparément.

## Couverture du cahier des charges

| Module | État |
|---|---|
| 1. Tableau de bord | ✅ patrimoine multi-devises, masquage par défaut, revenus/dépenses/frais du mois avec delta M-1, carrousel de cartes, objectifs, activité récente |
| 2. Cartes et portefeuilles | ✅ création/édition, propriétaire, type, devise, solde initial, dégradés, icônes, numéro associé masqué, recherche multi-critères, groupement par propriétaire, archivage |
| 3. Transactions | ✅ dépense, revenu, transfert, retrait, dépôt, réception, remboursement, transfert externe, correction, contre-passation — avec frais, calcul de débit total en direct, taux daté pour les transferts inter-devises |
| 4. Personnes | ✅ fiches, relation, couleur, totaux par devise, portefeuilles et opérations associés, séparation stricte du patrimoine |
| 5. Objectifs d'épargne | ✅ cible, échéance, priorité, suivi manuel ou adossé à un portefeuille, calculateur d'effort mensuel |
| 6. Catégories | ✅ 20 catégories système (13 dépenses, 7 revenus) avec icône et couleur |
| 7. Statistiques et rapports | ✅ donut par catégorie, tendance 6 mois (dépenses + frais empilés), comparaison mensuelle, répartition par portefeuille, jauge de taux d'épargne |
| 8. Hors ligne | ✅ SQLite local, aucune dépendance réseau pour quoi que ce soit d'opérationnel |
| 9. Sécurité | ✅ PIN (SHA-256 salé, 20 000 itérations, coffre système), biométrie, verrouillage par inactivité, masquage en arrière-plan, journal d'audit consultable |

### Sauvegarde — partiellement livrée

L'archive chiffrée est **complète et fonctionnelle** : export de toutes les tables,
chiffrement AES-256-CBC avec clé en coffre système, en-tête en clair portant
l'empreinte SHA-256, refus de restauration si l'empreinte ne correspond pas,
copie de sécurité automatique avant tout remplacement, confirmation explicite
exigée, recalcul des soldes après restauration, historique des versions.

**Ce qui manque :** l'envoi automatique dans `appDataFolder` de Google Drive. Il
exige des identifiants OAuth créés dans la console Google Cloud et liés à
l'empreinte de signature de l'APK — des éléments propres à votre compte, que le
code ne peut pas inventer. En attendant, l'écran Sauvegarde expose « Partager »,
qui envoie le fichier déjà chiffré vers Drive ou ailleurs via le système.

Pour l'activer : créer le projet Google Cloud, activer l'API Drive, générer un
client OAuth Android avec le SHA-1 de votre keystore, ajouter `google_sign_in` et
`googleapis`, puis brancher l'upload dans `BackupService.createBackup`.

### Reste à faire (V2/V3 du §19)

Budgets avec alertes 70/90/100 %, dettes et créances, justificatifs photo,
dépenses récurrentes, export PDF/Excel/CSV, assistant financier, traductions
Kirundi/English/Kiswahili (les chaînes sont actuellement en français en dur, à
extraire vers des fichiers ARB).

Les tables `budgets`, `budget_categories`, `debts`, `debt_payments`,
`attachments` et `recurring_transactions` existent déjà dans le schéma : seules
leurs interfaces restent à écrire.

## Tests

`app/test/ledger_test.dart` transpose en tests exécutables le tableau de
validation du §17 : retrait avec frais, cohérence débit/crédit d'un transfert,
refus des devises incompatibles, atomicité en cas d'échec, annulation,
contre-passation, réparation d'un cache corrompu, unicité des références,
rapprochement de solde, séparation des patrimoines.
