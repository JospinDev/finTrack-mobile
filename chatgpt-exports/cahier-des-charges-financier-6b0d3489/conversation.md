# Cahier des charges financier

- **Title:** Cahier des charges financier

---

# CAHIER DES CHARGES FONCTIONNEL ET TECHNIQUE
## Application mobile de gestion financière personnelle – Offline First avec sauvegarde Google Drive

<box gap={2}>
  <AsyncImage query="premium personal finance mobile application UI dashboard dark navy bank cards colorful wallet cards balance expense tracking modern fintech app design" aspectRatio="16:9" width="100%"/>
  <row wrap="wrap" gap={2}>
    <badge color="success">Projet Flutter</badge>
    <badge color="info">Offline First</badge>
    <badge color="discovery">Google Drive Backup</badge>
    <badge color="secondary">Personal Finance</badge>
  </row>
  | Élément | Description |
  |---|---|
  | Type | Application mobile de gestion financière personnelle |
  | Plateforme initiale | Android (APK) |
  | Framework | Flutter |
  | Base de données locale | SQLite |
  | Architecture | Offline First |
  | Sauvegarde distante | Google Drive |
  | Utilisateurs | Gestion personnelle et multi-personnes |
  | Zone de lancement | Burundi, avec possibilité d'internationalisation |
  | Devises | BIF et autres devises |
  | Connexion Internet | Facultative pour les opérations quotidiennes |
</box>

Je te propose de concevoir cette application comme un véritable outil de gestion financière personnelle, et non comme une simple application qui affiche un solde et une liste de dépenses.

L'objectif est de permettre à un utilisateur de connaître précisément :

- Combien d'argent il possède réellement.
- Dans quels comptes ou portefeuilles cet argent est conservé.
- À quelle personne appartient chaque somme.
- Quel numéro de téléphone ou compte bancaire est associé à chaque portefeuille.
- Combien il a dépensé, retiré, reçu ou transféré.
- Combien les frais de retrait lui ont coûté.
- Quels sont ses objectifs financiers.
- Comment son patrimoine évolue au fil du temps.

Je vais structurer le cahier des charges en modules fonctionnels, règles métier, modèle de données, architecture technique, sécurité et plan de développement.

---

# 1. Vision et objectifs du projet

## 1.1. Vision générale

Développer une application mobile permettant de centraliser la gestion de plusieurs portefeuilles financiers, même lorsque l'utilisateur ne dispose pas d'une connexion Internet.

Chaque portefeuille représente une source réelle d'argent :

- Lumicash.
- EcoCash.
- Compte bancaire.
- Argent liquide.
- Compte mobile money.
- Compte d'une autre personne.
- Autre source financière personnalisée.

L'utilisateur doit pouvoir créer, personnaliser et suivre autant de portefeuilles qu'il le souhaite.

**Principe fondamental : toutes les opérations doivent fonctionner sans Internet.**

La connexion Internet sert uniquement aux fonctionnalités qui en ont besoin, notamment la sauvegarde et la restauration Google Drive.

## 1.2. Objectifs spécifiques

1. Centraliser tous les portefeuilles financiers.
2. Identifier facilement le propriétaire de chaque portefeuille.
3. Suivre les soldes disponibles en temps réel.
4. Enregistrer les revenus et les dépenses.
5. Distinguer les dépenses des frais de transaction.
6. Suivre les transferts entre portefeuilles.
7. Définir des objectifs d'épargne.
8. Produire des statistiques et rapports financiers.
9. Sauvegarder les données dans Google Drive.
10. Protéger les informations financières personnelles.

# 2. Module 1 – Tableau de bord (Dashboard)

<AsyncImageGroup query={["modern fintech personal finance dashboard mobile app dark UI balance cards spending chart","personal finance mobile app dashboard multiple colorful wallet cards interface","expense tracker app monthly income expenses analytics dashboard mobile UI"]} aspectRatio="5:4" layout="bento"/>

Le tableau de bord constitue l'écran principal de l'application.

## 2.1. Carte principale : solde total

L'utilisateur doit voir une grande carte affichant :

- Solde total disponible.
- Devise principale.
- Nombre de portefeuilles.
- Évolution financière.
- Date de dernière mise à jour.

Exemple :

<box border radius="2xl" padding={3} gap={3}>
  <row align="center" justify="between">
    **Mon patrimoine**
    <badge color="success">À jour</badge>
  </row>
  <title size="2xl" color="success" tabularNums>1 850 000 BIF</title>
  <row justify="between">
    <text color="secondary" size="xs">Solde total de mes portefeuilles</text>
    <icon name="wallet" color="secondary" size="xl"/>
  </row>
  <divider color="subtle"/>
  <grid columns={2}>
    <grid-item>
      <text color="secondary" size="xs">Revenus du mois</text>
      **+ 450 000 BIF**
    </grid-item>
    <grid-item>
      <text color="secondary" size="xs">Dépenses du mois</text>
      **- 120 000 BIF**
    </grid-item>
  </grid>
  <row align="center" justify="between">
    <text color="secondary" size="xs">Visibilité du solde</text>
    <badge color="success">Protégé</badge>
  </row>
</box>

## 2.2. Masquer et afficher le solde

Par défaut, le solde doit être masqué.

Exemple :

<box border radius="2xl" padding={3} gap={2}>
  <row justify="between" align="center">
    **Solde total**
    <icon name="eye-off" color="secondary" size="lg"/>
  </row>
  <title size="2xl" tabularNums>•••••••• BIF</title>
  <caption color="secondary">Appuyer sur l'icône pour afficher le montant</caption>
</box>

Fonctionnalités :

- Masquage automatique à l'ouverture.
- Affichage temporaire.
- Possibilité de protéger l'affichage par PIN ou biométrie.
- Masquage également disponible sur chaque carte.

## 2.3. Résumé des activités

Le dashboard présente :

- Dernières transactions.
- Revenus récents.
- Dépenses récentes.
- Frais de retrait.
- Portefeuilles les plus utilisés.
- Progression des objectifs.

## 2.4. Actions rapides

L'utilisateur doit pouvoir accéder rapidement à :

- Ajouter une dépense.
- Ajouter un revenu.
- Effectuer un transfert.
- Ajouter un portefeuille.
- Consulter les rapports.

# 3. Module 2 – Gestion des cartes et portefeuilles

<AsyncImageGroup query={["fintech mobile app colorful virtual wallet cards blue purple green premium UI","modern digital banking wallet multiple account cards mobile app design","personal finance app wallet cards carousel colorful gradients UI"]} aspectRatio="5:4"/>

C'est le module central de ton application.

Il faut comprendre que les cartes présentées dans l'application sont des représentations virtuelles des comptes et des endroits où l'argent est conservé. Elles ne sont pas nécessairement des cartes bancaires physiques.

## 3.1. Création d'un portefeuille

L'utilisateur peut ajouter autant de cartes qu'il souhaite.

Chaque carte doit contenir les informations suivantes :

| Champ | Description |
|---|---|
| Nom du portefeuille | Exemple : Mon EcoCash |
| Propriétaire | Personne à qui appartient l'argent |
| Type | Mobile Money, banque, cash, autre |
| Solde initial | Montant disponible au moment de la création |
| Devise | BIF, USD, EUR, etc. |
| Couleur | Personnalisable |
| Icône | Personnalisable |
| Numéro associé | Téléphone ou compte bancaire |
| Nom du titulaire | Nom inscrit sur le compte |
| Objectif | Épargne, dépenses, salaire, etc. |
| Description | Informations complémentaires |
| Statut | Actif ou archivé |

## 3.2. Gestion des propriétaires

L'utilisateur peut enregistrer plusieurs personnes.

Exemple :

- Moi-même.
- Mon frère.
- Ma sœur.
- Mon père.
- Ma mère.
- Autre personne.

Un portefeuille peut être associé à n'importe quelle personne enregistrée.

Important : une personne enregistrée dans l'application ne signifie pas nécessairement qu'elle possède un compte utilisateur dans l'application.

## 3.3. Gestion des numéros associés

Cette fonctionnalité est particulièrement importante.

Lorsqu'un utilisateur possède plusieurs comptes, il doit pouvoir identifier rapidement à qui appartient chaque compte.

Exemple :

<box border radius="2xl" padding={3} gap={3}>
  <box background="#176B87" theme="dark" radius="xl" padding={3} gap={2}>
    <row justify="between">
      <text color="#FFFFFF" weight="semibold">EcoCash Personnel</text>
      <icon name="wallet" color="#FFFFFF" size="xl"/>
    </row>
    <title color="#FFFFFF" size="2xl" tabularNums>350 000 BIF</title>
    <divider color="#FFFFFF55"/>
    <text color="#FFFFFF" size="xs">TITULAIRE</text>
    **<text color="#FFFFFF">Jospin</text>**
    <text color="#FFFFFF" size="xs">NUMÉRO DE TÉLÉPHONE</text>
    **<text color="#FFFFFF">+257 79 XX XX XX</text>**
    <text color="#FFFFFF" size="xs">OBJECTIF</text>
    **<text color="#FFFFFF">Dépenses personnelles</text>**
  </box>
  <box background="#6046A8" theme="dark" radius="xl" padding={3} gap={2}>
    <row justify="between">
      <text color="#FFFFFF" weight="semibold">Lumicash – Famille</text>
      <icon name="wallet" color="#FFFFFF" size="xl"/>
    </row>
    <title color="#FFFFFF" size="2xl" tabularNums>500 000 BIF</title>
    <divider color="#FFFFFF55"/>
    <text color="#FFFFFF" size="xs">TITULAIRE</text>
    **<text color="#FFFFFF">Mon frère</text>**
    <text color="#FFFFFF" size="xs">NUMÉRO DE TÉLÉPHONE</text>
    **<text color="#FFFFFF">+257 68 XX XX XX</text>**
    <text color="#FFFFFF" size="xs">OBJECTIF</text>
    **<text color="#FFFFFF">Épargne familiale</text>**
  </box>
</box>

L'application doit permettre de retrouver un portefeuille à partir :

- Du nom du propriétaire.
- Du nom du portefeuille.
- Du numéro de téléphone.
- Du numéro bancaire.
- Du type de compte.

Pour la confidentialité, les numéros doivent être masqués dans les vues générales et affichés intégralement uniquement sur demande.

## 3.4. Personnalisation visuelle

L'utilisateur peut :

- Choisir une couleur.
- Choisir un dégradé.
- Choisir une icône.
- Définir un nom personnalisé.
- Définir une image facultative.
- Modifier l'ordre d'affichage des cartes.

## 3.5. Détail d'un portefeuille

Lorsqu'on clique sur une carte, l'application affiche :

1. Solde actuel.
2. Nom du propriétaire.
3. Numéro associé.
4. Type de portefeuille.
5. Solde initial.
6. Revenus.
7. Dépenses.
8. Frais payés.
9. Transferts entrants.
10. Transferts sortants.
11. Historique complet.

# 4. Module 3 – Gestion des transactions

Ce module constitue le moteur financier de l'application.

Il doit prendre en charge plusieurs types d'opérations.

## 4.1. Enregistrement d'une dépense

L'utilisateur doit pouvoir enregistrer chaque fois qu'il utilise de l'argent provenant d'un portefeuille.

Informations nécessaires :

| Champ | Description |
|---|---|
| Portefeuille | Source de l'argent |
| Montant | Montant utilisé |
| Catégorie | Nourriture, transport, santé, etc. |
| Description | Motif de la dépense |
| Date | Date et heure |
| Frais | Frais éventuels |
| Justificatif | Photo ou document facultatif |
| Notes | Informations complémentaires |

Exemple concret :

Un utilisateur retire 100 000 BIF de son compte EcoCash.

L'opérateur prélève 2 000 BIF de frais.

<box border radius="xl" padding={3} gap={3}>
  **Détail du retrait**
  <row justify="between">
    Montant retiré
    **100 000 BIF**
  </row>
  <row justify="between">
    Frais de retrait
    **2 000 BIF**
  </row>
  <divider color="subtle"/>
  <row justify="between">
    **Débit total du portefeuille**
    <title color="danger" size="xl" tabularNums>102 000 BIF</title>
  </row>
  <badge color="success">Exemple de calcul</badge>
  <text color="secondary" size="xs">Le solde diminue de 102 000 BIF. Les frais sont comptabilisés séparément du montant retiré.</text>
</box>

L'utilisateur peut indiquer :

- Pourquoi il a retiré cet argent.
- Ce qu'il a fait avec l'argent.
- Si les frais ont été prélevés.
- Le montant exact des frais.
- Le lieu ou l'opérateur, facultativement.

**Règle importante :** les frais doivent être comptabilisés séparément pour permettre de connaître le coût réel des opérations financières.

## 4.2. Dépenses sans frais

Si l'utilisateur dépense 20 000 BIF sans frais :

- Dépense : 20 000 BIF.
- Frais : 0 BIF.
- Débit total : 20 000 BIF.

## 4.3. Enregistrement d'un revenu

L'utilisateur peut ajouter de l'argent à un portefeuille.

Exemples :

- Salaire.
- Vente.
- Cadeau.
- Transfert reçu.
- Activité commerciale.
- Autre revenu.

Champs :

- Portefeuille bénéficiaire.
- Montant.
- Catégorie.
- Description.
- Date.
- Origine de l'argent.
- Frais éventuels.

## 4.4. Transfert entre portefeuilles

Fonctionnalité indispensable.

Exemple :

Tu transfères 50 000 BIF de ton EcoCash vers ton Lumicash.

L'application doit enregistrer une opération liée composée de :

- Un débit sur EcoCash.
- Un crédit sur Lumicash.
- Les frais éventuels du transfert.

Il ne faut jamais considérer un transfert interne comme un revenu ou une dépense globale.

Si le transfert entraîne 1 000 BIF de frais :

| Opération | Montant |
|---|---:|
| Débit EcoCash | 51 000 BIF |
| Crédit Lumicash | 50 000 BIF |
| Frais | 1 000 BIF |

Les deux mouvements doivent être enregistrés dans une seule transaction logique et validés ensemble.

## 4.5. Autres opérations

Prévoir également :

- Dépôt d'argent.
- Retrait d'argent.
- Correction de solde.
- Remboursement.
- Annulation d'une transaction.
- Réception d'argent d'une autre personne.
- Transfert externe.

# 5. Module 4 – Gestion des personnes

Ce module permet d'organiser les portefeuilles selon les personnes auxquelles appartient l'argent.

Chaque personne possède une fiche.

### Informations d'une personne

- Nom complet.
- Téléphone facultatif.
- Photo facultative.
- Relation avec l'utilisateur.
- Description.
- Liste des portefeuilles associés.

### Fonctionnalités

- Ajouter une personne.
- Modifier ses informations.
- Consulter tous ses portefeuilles.
- Voir son argent réparti sur les différents comptes.
- Consulter ses transactions.
- Archiver une personne.

### Exemple

Si une personne possède trois portefeuilles :

| Portefeuille | Solde |
|---|---:|
| EcoCash | 100 000 BIF |
| Lumicash | 200 000 BIF |
| Banque | 500 000 BIF |
| **Total** | **800 000 BIF** |

L'application doit afficher le total par propriétaire.

Attention : les sommes appartenant à différentes personnes doivent rester identifiables. Le patrimoine personnel de l'utilisateur ne doit pas être confondu avec les fonds des autres personnes.

# 6. Module 5 – Objectifs financiers et épargne

<AsyncImage query="modern savings goals personal finance mobile app interface progress circles savings target colorful design" aspectRatio="16:9" width="100%"/>

Cette fonctionnalité permettra à l'application de dépasser les simples applications de suivi des dépenses.

L'utilisateur pourra créer plusieurs objectifs.

Exemples :

- Acheter un ordinateur.
- Acheter une moto.
- Construire une maison.
- Financer un voyage.
- Constituer une épargne.
- Préparer un événement.
- Financer un projet personnel.

### Informations d'un objectif

| Champ | Description |
|---|---|
| Nom | Nom de l'objectif |
| Montant cible | Somme à atteindre |
| Montant actuel | Progression |
| Date limite | Facultative |
| Portefeuille associé | Facultatif |
| Couleur | Personnalisable |
| Priorité | Faible, moyenne, élevée |
| Statut | En cours, atteint, suspendu |

### Exemple d'affichage

<box border radius="2xl" padding={3} gap={3}>
  <row justify="between" align="center">
    **Acheter un ordinateur**
    <badge color="success">En cours</badge>
  </row>
  <title size="2xl" tabularNums>600 000 BIF</title>
  <text color="secondary" size="xs">Objectif : 1 500 000 BIF</text>
  <box background="surface-tertiary" radius="full" height="10px" clip>
    <box background="#16A34A" height="10px" width="40%" radius="full"/>
  </box>
  <row justify="between">
    <text color="success" weight="semibold">40 % atteint</text>
    <text color="secondary" size="xs">900 000 BIF restants</text>
  </row>
</box>

L'application peut également proposer un calculateur :

« Pour atteindre mon objectif de 1 500 000 BIF dans six mois, combien dois-je épargner chaque mois ? »

# 7. Module 6 – Catégories financières

Les dépenses et revenus doivent être classés automatiquement ou manuellement.

## Catégories de dépenses

- Alimentation.
- Transport.
- Santé.
- Éducation.
- Logement.
- Communication.
- Famille.
- Loisirs.
- Vêtements.
- Factures.
- Investissement.
- Frais bancaires.
- Autres.

## Catégories de revenus

- Salaire.
- Commerce.
- Freelance.
- Cadeau.
- Investissement.
- Remboursement.
- Autres.

L'utilisateur peut créer ses propres catégories avec une couleur et une icône.

# 8. Module 7 – Statistiques et rapports financiers

<AsyncImageGroup query={["personal finance expense analytics mobile app donut chart dashboard dark theme","monthly income expenses bar chart finance app mobile UI","financial spending categories reports mobile app premium design"]} aspectRatio="5:4"/>

Ce module doit aider l'utilisateur à comprendre son comportement financier.

### 8.1. Rapports disponibles

- Dépenses quotidiennes.
- Dépenses hebdomadaires.
- Dépenses mensuelles.
- Dépenses annuelles.
- Revenus par période.
- Frais payés par période.
- Soldes par portefeuille.
- Répartition de l'argent par personne.
- Répartition par catégorie.
- Évolution du patrimoine.

### 8.2. Comparaison mensuelle

Exemple :

| Indicateur | Octobre | Novembre |
|---|---:|---:|
| Revenus | 500 000 | 600 000 |
| Dépenses | 200 000 | 250 000 |
| Frais | 5 000 | 8 000 |

L'application peut calculer automatiquement :

- Le montant économisé.
- Le pourcentage des revenus dépensés.
- L'évolution des dépenses.
- Les catégories les plus coûteuses.
- Les frais cumulés.

### 8.3. Exportation

Possibilité d'exporter les rapports en :

- PDF.
- Excel.
- CSV.

# 9. Module 8 – Fonctionnement hors ligne (Offline First)

<badge color="success">Fonctionnalité fondamentale</badge>

C'est une décision architecturale essentielle.

Il ne faut pas construire une application qui dépend d'un serveur distant pour fonctionner.

Je recommande une architecture entièrement locale avec synchronisation ou sauvegarde facultative.

## 9.1. Principe de fonctionnement

<box border radius="xl" padding={3} gap={3}>
  <box align="center" gap={1}>
    <icon name="smartphone" size="3xl" color="success"/>
    **Application Flutter**
    <caption>Interface utilisateur</caption>
  </box>
  <box align="center">
    <icon name="arrow-down-up" color="secondary" size="xl"/>
  </box>
  <box background="rgba(22,163,74,0.08)" radius="lg" padding={3} gap={1} align="center">
    <icon name="database" color="success" size="2xl"/>
    **SQLite local**
    <text size="xs" color="secondary">Stockage permanent des données</text>
    <badge color="success">Fonctionne sans Internet</badge>
  </box>
  <box align="center">
    <icon name="arrow-down-up" color="secondary" size="xl"/>
  </box>
  <box border radius="lg" padding={3} gap={2} align="center">
    <icon name="cloud" color="info" size="2xl"/>
    **Google Drive**
    <text size="xs" color="secondary">Sauvegarde et restauration facultatives</text>
    <badge color="info">Connexion Internet nécessaire</badge>
  </box>
</box>

## 9.2. Fonctionnement sans connexion

Lorsque l'utilisateur n'a pas Internet, il peut :

- Ajouter un portefeuille.
- Modifier un portefeuille.
- Enregistrer une dépense.
- Ajouter un revenu.
- Effectuer un transfert.
- Consulter ses rapports.
- Créer des objectifs.
- Consulter tout son historique.

Toutes les données sont enregistrées directement dans SQLite.

Aucune connexion Internet ne doit être nécessaire pour ces opérations.

## 9.3. Sauvegarde Google Drive

<AsyncImage query="Google Drive backup mobile app cloud backup restore settings modern interface smartphone" aspectRatio="16:9" width="100%"/>

L'utilisateur pourra connecter son compte Google et choisir :

- Sauvegarder maintenant.
- Sauvegarde automatique.
- Restaurer une sauvegarde.
- Consulter la date de la dernière sauvegarde.
- Télécharger une sauvegarde.
- Supprimer une ancienne sauvegarde.

### Fonctionnement recommandé

1. L'utilisateur crée ses données hors ligne.
2. Les données sont enregistrées dans SQLite.
3. Lorsqu'il retrouve Internet, il ouvre le module Sauvegarde.
4. Il clique sur « Sauvegarder maintenant ».
5. L'application prépare une copie cohérente de la base de données.
6. Elle chiffre les données.
7. Elle envoie le fichier sur Google Drive.
8. Elle affiche la confirmation de sauvegarde.

**Important : sauvegarde et synchronisation ne sont pas la même chose.**

Pour la première version, je recommande une sauvegarde/restauration complète, plutôt qu'une synchronisation bidirectionnelle complexe.

Le stockage peut utiliser le dossier privé `appDataFolder` de Google Drive. Cela évite de mélanger les sauvegardes financières avec les documents personnels de l'utilisateur.

Il faudra prévoir une gestion des versions, une vérification d'intégrité et une confirmation avant toute restauration qui remplace des données locales.

# 10. Module 9 – Sécurité et confidentialité

Une application qui contient les informations financières de plusieurs personnes doit avoir un niveau de sécurité élevé.

### 10.1. Authentification locale

L'utilisateur peut choisir :

- Code PIN.
- Mot de passe local.
- Empreinte digitale.
- Reconnaissance faciale si le téléphone la prend en charge.

### 10.2. Protection des données

Recommandations :

- Chiffrement de la base de données locale.
- Clés de chiffrement conservées dans Android Keystore via un mécanisme sécurisé.
- Chiffrement des sauvegardes avant leur envoi sur Google Drive.
- Protection des informations sensibles.
- Masquage des soldes.
- Déconnexion du compte Google.
- Verrouillage automatique après une période d'inactivité.

### 10.3. Historique des modifications

Une opération financière ne doit pas disparaître silencieusement.

Prévoir :

- Date de création.
- Date de modification.
- Ancienne valeur.
- Nouvelle valeur.
- Motif de modification.
- Historique des annulations.

Pour les opérations déjà validées, privilégier les écritures correctives ou les contre-passations plutôt que la suppression directe.

---

# 11. Fonctionnalités professionnelles qui différencieront l'application

Je recommande d'intégrer les fonctionnalités suivantes pour obtenir un produit plus avancé que les gestionnaires de dépenses classiques.

<box gap={3}>
  <row align=start gap={3}>
    <AsyncImage query="personal finance mobile app transaction receipt photo scanning interface" aspectRatio="1:1" maxWidth="104px"/>
    <box flex="1" gap={1}>
      **1. Coffre-fort de justificatifs**

      Photographier les reçus, factures ou preuves de transaction et les associer à une dépense.
    </box>
  </row>
  <divider color="subtle"/>
  <row align=start gap={3}>
    <AsyncImage query="finance mobile app spending budget limit notification interface" aspectRatio="1:1" maxWidth="104px"/>
    <box flex="1" gap={1}>
      **2. Alertes de budget**

      Recevoir une alerte lorsque les dépenses dépassent 70 %, 90 % ou 100 % du budget.
    </box>
  </row>
  <divider color="subtle"/>
  <row align=start gap={3}>
    <AsyncImage query="personal finance mobile app recurring payments calendar interface" aspectRatio="1:1" maxWidth="104px"/>
    <box flex="1" gap={1}>
      **3. Dépenses récurrentes**

      Enregistrer les loyers, abonnements, factures et autres dépenses régulières.
    </box>
  </row>
  <divider color="subtle"/>
  <row align=start gap={3}>
    <AsyncImage query="personal finance app multiple currency conversion interface" aspectRatio="1:1" maxWidth="104px"/>
    <box flex="1" gap={1}>
      **4. Gestion multi-devises**

      Gérer BIF, USD, EUR et autres devises, avec des taux de conversion datés et configurables.
    </box>
  </row>
  <divider color="subtle"/>
  <row align=start gap={3}>
    <AsyncImage query="financial app money lending debt tracking interface mobile" aspectRatio="1:1" maxWidth="104px"/>
    <box flex="1" gap={1}>
      **5. Gestion des dettes et créances**

      Suivre l'argent prêté, l'argent emprunté, les remboursements et les échéances.
    </box>
  </row>
  <divider color="subtle"/>
  <row align=start gap={3}>
    <AsyncImage query="financial app bank account balance reconciliation interface" aspectRatio="1:1" maxWidth="104px"/>
    <box flex="1" gap={1}>
      **6. Rapprochement des soldes**

      Comparer le solde calculé par l'application avec le solde réellement affiché sur EcoCash, Lumicash ou la banque.
    </box>
  </row>
  <divider color="subtle"/>
  <row align=start gap={3}>
    <AsyncImage query="personal finance app financial insights monthly spending analysis interface" aspectRatio="1:1" maxWidth="104px"/>
    <box flex="1" gap={1}>
      **7. Assistant financier intelligent**

      Identifier les habitudes de dépenses, les frais excessifs et les possibilités d'épargne à partir des données locales.
    </box>
  </row>
  <divider color="subtle"/>
  <row align=start gap={3}>
    <AsyncImage query="personal finance app data export encrypted backup version history interface" aspectRatio="1:1" maxWidth="104px"/>
    <box flex="1" gap={1}>
      **8. Historique des sauvegardes**

      Consulter les différentes versions des sauvegardes et restaurer une version précise après confirmation.
    </box>
  </row>
</box>

# 12. Architecture technique recommandée

Pour ce projet, je recommande Flutter avec une architecture modulaire et une base de données locale.

## 12.1. Stack technologique

| Composant | Technologie recommandée |
|---|---|
| Mobile | Flutter / Dart |
| Architecture | Clean Architecture + Feature Modules |
| Gestion d'état | Riverpod |
| Base de données | SQLite avec Drift |
| Chiffrement DB | SQLCipher |
| Gestion des secrets | Flutter Secure Storage + Android Keystore |
| Google Auth | Google Sign-In |
| Google Drive | Google Drive API |
| Graphiques | fl_chart |
| Export PDF | pdf + printing |
| Export Excel | excel |
| Images | image_picker |
| Notifications | flutter_local_notifications |
| Biométrie | local_auth |
| Traductions | Flutter l10n / ARB |
| Tests | flutter_test + integration_test |

Pourquoi Drift ?

Parce qu'il fournit :

- Une gestion structurée de SQLite.
- Des requêtes typées.
- Des migrations de base de données.
- Des transactions SQL.
- Des flux réactifs.
- Une bonne intégration avec une architecture propre.

## 12.2. Organisation des modules Flutter

Je recommande cette organisation :

```text
lib/
│
├── core/
│   ├── database/
│   ├── security/
│   ├── encryption/
│   ├── backup/
│   ├── currency/
│   ├── errors/
│   ├── utils/
│   └── theme/
│
├── features/
│   ├── onboarding/
│   ├── authentication/
│   ├── dashboard/
│   ├── wallets/
│   ├── persons/
│   ├── transactions/
│   ├── categories/
│   ├── budgets/
│   ├── savings_goals/
│   ├── debts/
│   ├── reports/
│   ├── reconciliation/
│   ├── backup_restore/
│   └── settings/
│
├── shared/
│   ├── widgets/
│   ├── components/
│   └── extensions/
│
└── main.dart
```

Chaque module devra avoir ses propres couches :

```text
wallets/
├── data/
│   ├── datasources/
│   ├── models/
│   └── repositories/
│
├── domain/
│   ├── entities/
│   ├── repositories/
│   └── usecases/
│
└── presentation/
    ├── pages/
    ├── widgets/
    └── providers/
```

Cette organisation permettra de faire évoluer l'application sans transformer le code en un seul bloc difficile à maintenir.

# 13. Modèle de données complet

Je recommande un modèle relationnel avec les principales entités suivantes.

| Entité | Rôle |
|---|---|
| Person | Informations des propriétaires |
| Wallet | Portefeuilles financiers |
| WalletProvider | Types de fournisseurs financiers |
| WalletIdentifier | Numéros de téléphone et comptes |
| Currency | Devises |
| Transaction | Opérations financières |
| TransactionEntry | Mouvements débit/crédit |
| TransactionFee | Frais associés |
| Category | Catégories |
| SavingsGoal | Objectifs d'épargne |
| Budget | Budgets |
| BudgetCategory | Catégories incluses dans un budget |
| Debt | Dettes et créances |
| DebtPayment | Remboursements |
| Attachment | Justificatifs |
| RecurringTransaction | Opérations récurrentes |
| ExchangeRate | Taux de change |
| BalanceSnapshot | Historique des soldes |
| AuditLog | Historique des modifications |
| BackupHistory | Historique des sauvegardes |
| AppSettings | Paramètres locaux |

## 13.1. Relations principales

<CodeBlock language="mermaid" editable>
erDiagram
    PERSON ||--o{ WALLET : owns
    WALLET ||--o{ WALLET_IDENTIFIER : identifies
    CURRENCY ||--o{ WALLET : denominates
    WALLET ||--o{ TRANSACTION_ENTRY : participates
    TRANSACTION ||--|{ TRANSACTION_ENTRY : contains
    TRANSACTION ||--o{ TRANSACTION_FEE : includes
    CATEGORY ||--o{ TRANSACTION : classifies
    PERSON ||--o{ SAVINGS_GOAL : owns
    WALLET ||--o{ SAVINGS_GOAL : funds
    PERSON ||--o{ DEBT : participates
    DEBT ||--o{ DEBT_PAYMENT : has
    TRANSACTION ||--o{ ATTACHMENT : documents
    BUDGET ||--o{ BUDGET_CATEGORY : includes
    CATEGORY ||--o{ BUDGET_CATEGORY : assigned
    WALLET ||--o{ BALANCE_SNAPSHOT : records
</CodeBlock>

## 13.2. Structure de la table Wallet

```sql
CREATE TABLE wallets (
    id TEXT PRIMARY KEY,
    person_id TEXT NOT NULL,
    name TEXT NOT NULL,
    wallet_type TEXT NOT NULL,
    currency_code TEXT NOT NULL,
    initial_balance_minor INTEGER NOT NULL,
    color TEXT,
    icon TEXT,
    purpose TEXT,
    description TEXT,
    is_active INTEGER DEFAULT 1,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,

    FOREIGN KEY (person_id)
        REFERENCES persons(id)
);
```

Les montants doivent être stockés en unités monétaires minimales entières, et non en nombres flottants. La précision doit être adaptée à chaque devise.

## 13.3. Structure de la table Transaction

```sql
CREATE TABLE transactions (
    id TEXT PRIMARY KEY,
    reference TEXT UNIQUE NOT NULL,
    transaction_type TEXT NOT NULL,
    category_id TEXT,
    description TEXT,
    transaction_date TEXT NOT NULL,
    status TEXT NOT NULL,
    notes TEXT,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
);
```

## 13.4. Structure TransactionEntry

Cette table est essentielle pour garantir la cohérence des soldes.

```sql
CREATE TABLE transaction_entries (
    id TEXT PRIMARY KEY,
    transaction_id TEXT NOT NULL,
    wallet_id TEXT NOT NULL,
    entry_type TEXT NOT NULL,
    amount_minor INTEGER NOT NULL,
    currency_code TEXT NOT NULL,

    FOREIGN KEY (transaction_id)
        REFERENCES transactions(id),

    FOREIGN KEY (wallet_id)
        REFERENCES wallets(id)
);
```

Une transaction peut avoir plusieurs mouvements.

Par exemple, un transfert interne produit au minimum deux écritures : une sortie et une entrée.

Les frais peuvent être représentés par des mouvements distincts associés à la transaction.

## 13.5. Structure WalletIdentifier

```sql
CREATE TABLE wallet_identifiers (
    id TEXT PRIMARY KEY,
    wallet_id TEXT NOT NULL,
    identifier_type TEXT NOT NULL,
    identifier_value TEXT NOT NULL,
    account_holder_name TEXT,
    is_primary INTEGER DEFAULT 0,

    FOREIGN KEY (wallet_id)
        REFERENCES wallets(id)
);
```

Cette table permettra de stocker plusieurs identifiants pour un même portefeuille si nécessaire.

**Recommandation importante :** le solde actuel ne doit pas être une valeur indépendante modifiable sans contrôle. Il doit être calculé à partir du solde initial et des écritures financières validées. Un cache du solde peut être utilisé pour améliorer les performances, mais il doit pouvoir être recalculé.

---

# 14. Règles métier essentielles

Voici les règles que le développeur devra respecter impérativement.

| ID | Règle |
|---|---|
| BR-001 | Chaque portefeuille appartient à une personne enregistrée. |
| BR-002 | Un utilisateur peut créer plusieurs portefeuilles. |
| BR-003 | Chaque portefeuille possède une seule devise de référence. |
| BR-004 | Chaque portefeuille possède un solde initial. |
| BR-005 | Une dépense diminue le solde du portefeuille. |
| BR-006 | Un revenu augmente le solde du portefeuille. |
| BR-007 | Les frais sont enregistrés séparément du montant principal. |
| BR-008 | Un transfert interne ne constitue ni un revenu ni une dépense globale. |
| BR-009 | Un transfert entre devises doit utiliser un taux de conversion enregistré. |
| BR-010 | Une opération validée ne doit pas être supprimée silencieusement. |
| BR-011 | Toute opération financière doit être atomique. |
| BR-012 | Le solde ne doit jamais être calculé à partir d'opérations annulées. |
| BR-013 | Toutes les opérations doivent fonctionner hors ligne. |
| BR-014 | Une restauration doit être précédée d'une confirmation. |
| BR-015 | Les sauvegardes doivent être chiffrées. |
| BR-016 | Le solde global doit pouvoir être calculé par devise et par propriétaire. |
| BR-017 | Les portefeuilles archivés conservent leur historique. |
| BR-018 | Les modifications de soldes doivent être traçables. |

### Formule fondamentale de calcul du solde

\[
\text{Solde actuel} =
\text{Solde initial}
+ \text{Crédits}
- \text{Débits}
\]

Pour une dépense avec frais :

\[
\text{Débit total} =
\text{Montant dépensé}
+ \text{Frais}
\]

Pour un transfert :

\[
\text{Solde source diminué}
=
\text{Montant transféré}
+ \text{Frais}
\]

\[
\text{Solde destination augmenté}
=
\text{Montant reçu}
\]

Le montant envoyé, le montant reçu et les frais doivent être clairement distingués.

---

# 15. Navigation et écrans de l'application

Je recommande une navigation inférieure avec cinq sections.

<box border radius="2xl" padding={3} gap={3}>
  <row align="center" justify="between">
    **FINTRACK**
    <icon name="settings" color="secondary"/>
  </row>
  <box background="surface-secondary" radius="xl" padding={3} gap={1}>
    <text color="secondary" size="xs">SOLDE TOTAL</text>
    <title size="2xl" tabularNums>••••••••</title>
    <text color="secondary" size="xs">4 portefeuilles</text>
  </box>
  <grid columns={2} gap={2}>
    <grid-item>
      <box background="surface-secondary" radius="lg" padding={2}>
        <icon name="arrow-down-left" color="success"/>
        **Revenus**
        <text color="secondary" size="xs">Ce mois</text>
      </box>
    </grid-item>
    <grid-item>
      <box background="surface-secondary" radius="lg" padding={2}>
        <icon name="arrow-up-right" color="danger"/>
        **Dépenses**
        <text color="secondary" size="xs">Ce mois</text>
      </box>
    </grid-item>
  </grid>
  **Mes portefeuilles**
  <row gap={2}>
    <box flex="1" background="#176B87" theme="dark" padding={2} radius="lg">
      <text color="#FFFFFF" size="xs">EcoCash</text>
      **<text color="#FFFFFF">••••••</text>**
    </box>
    <box flex="1" background="#6046A8" theme="dark" padding={2} radius="lg">
      <text color="#FFFFFF" size="xs">Lumicash</text>
      **<text color="#FFFFFF">••••••</text>**
    </box>
  </row>
  <divider color="subtle"/>
  <grid columns={5} gap={1}>
    <grid-item>
      <box align="center" gap={1}>
        <icon name="house"/>
        <text size="2xs" color="secondary">Accueil</text>
      </box>
    </grid-item>
    <grid-item>
      <box align="center" gap={1}>
        <icon name="wallet"/>
        <text size="2xs" color="secondary">Cartes</text>
      </box>
    </grid-item>
    <grid-item>
      <box align="center" gap={1}>
        <icon name="plus-circle" color="success"/>
        <text size="2xs" color="secondary">Ajouter</text>
      </box>
    </grid-item>
    <grid-item>
      <box align="center" gap={1}>
        <icon name="chart-no-axes-combined"/>
        <text size="2xs" color="secondary">Rapports</text>
      </box>
    </grid-item>
    <grid-item>
      <box align="center" gap={1}>
        <icon name="user"/>
        <text size="2xs" color="secondary">Profil</text>
      </box>
    </grid-item>
  </grid>
  <caption color="secondary">Maquette conceptuelle de la navigation, pas une interface fonctionnelle.</caption>
</box>

### Liste des écrans à développer

| Écran | Fonction |
|---|---|
| Splash Screen | Logo et lancement |
| Onboarding | Présentation des fonctionnalités |
| Setup PIN | Protection locale |
| Dashboard | Résumé financier |
| Wallet List | Liste des portefeuilles |
| Add Wallet | Création d'un portefeuille |
| Wallet Details | Détails d'un portefeuille |
| Person List | Gestion des propriétaires |
| Person Details | Situation financière par personne |
| Add Expense | Ajouter une dépense |
| Add Income | Ajouter un revenu |
| Transfer | Transférer de l'argent |
| Transaction History | Historique |
| Transaction Details | Détails d'une opération |
| Savings Goals | Objectifs d'épargne |
| Budget Management | Gestion des budgets |
| Reports | Statistiques |
| Debts | Dettes et créances |
| Backup & Restore | Google Drive |
| Security Settings | Protection des données |
| App Settings | Paramètres généraux |

---

# 16. Gestion des langues et devises

Pour un lancement au Burundi, je recommande de prévoir les langues suivantes :

- Français.
- Kirundi.
- English.
- Kiswahili.

Les traductions doivent être indépendantes du code métier grâce aux fichiers ARB de Flutter.

### Devises

Le système doit supporter :

- BIF.
- USD.
- EUR.
- CDF.
- Autres devises configurables.

Attention : les sommes de devises différentes ne doivent jamais être additionnées directement.

Exemple :

| Portefeuille | Devise | Solde |
|---|---|---:|
| EcoCash | BIF | 500 000 |
| Banque | USD | 200 |
| Cash | EUR | 100 |

Le tableau de bord devra afficher les soldes séparément ou proposer une conversion dans une devise de référence, en indiquant le taux et la date utilisés.

---

# 17. Tests et critères de validation

Avant la publication de l'APK, les tests suivants sont obligatoires.

| Test | Résultat attendu |
|---|---|
| Créer un portefeuille hors ligne | Succès |
| Ajouter une dépense hors ligne | Succès |
| Ajouter un revenu hors ligne | Succès |
| Ajouter une deuxième personne | Succès |
| Créer plusieurs portefeuilles | Succès |
| Retirer 100 000 avec 2 000 de frais | Débit de 102 000 |
| Effectuer un transfert interne | Débit et crédit cohérents |
| Fermer puis relancer l'application | Données conservées |
| Désactiver Internet | Application toujours fonctionnelle |
| Sauvegarder sur Google Drive | Sauvegarde vérifiée |
| Restaurer une sauvegarde | Données récupérées |
| Restaurer une sauvegarde corrompue | Refus de restauration |
| Verrouiller l'application | Données protégées |
| Exporter un rapport PDF | Document généré |

### Critères de qualité

- Aucune perte de données après fermeture de l'application.
- Aucune double comptabilisation lors d'un transfert.
- Aucune opération financière partiellement enregistrée.
- Calcul des soldes exact.
- Sauvegarde vérifiable.
- Restauration fiable.
- Temps de réponse satisfaisant sur un téléphone Android d'entrée de gamme.

---

# 18. Plan de développement détaillé

Je recommande un développement progressif en huit phases.

<box border radius="lg" padding={3} gap={3}>
  <list connector="solid" marker="number" gap={3}>
    <list-item>
      **Phase 1 – Initialisation du projet**

      <badge color="success">Fondation</badge>

      - Configuration Flutter.
      - Architecture Clean Architecture.
      - Riverpod.
      - Thème clair et sombre.
      - Navigation.
      - Gestion des langues.
    </list-item>
    <list-item>
      **Phase 2 – Base de données locale**

      - Configuration Drift et SQLite.
      - Modèles et relations.
      - Migrations.
      - Chiffrement.
      - Repositories.
    </list-item>
    <list-item>
      **Phase 3 – Personnes et portefeuilles**

      - Création des personnes.
      - Création des portefeuilles.
      - Numéros associés.
      - Couleurs et icônes.
      - Soldes initiaux.
    </list-item>
    <list-item>
      **Phase 4 – Moteur financier**

      <badge color="success">Cœur du projet</badge>

      - Dépenses.
      - Revenus.
      - Frais.
      - Transferts.
      - Annulations.
      - Calcul des soldes.
    </list-item>
    <list-item>
      **Phase 5 – Gestion financière avancée**

      - Objectifs.
      - Budgets.
      - Catégories.
      - Dettes.
      - Dépenses récurrentes.
    </list-item>
    <list-item>
      **Phase 6 – Rapports et statistiques**

      - Graphiques.
      - Historique.
      - Comparaisons.
      - Export PDF et Excel.
    </list-item>
    <list-item>
      **Phase 7 – Google Drive**

      - Authentification Google.
      - Sauvegarde chiffrée.
      - Historique.
      - Restauration.
      - Gestion des erreurs réseau.
    </list-item>
    <list-item>
      **Phase 8 – Sécurité et publication**

      - Tests unitaires.
      - Tests d'intégration.
      - Tests hors ligne.
      - Tests de restauration.
      - Optimisation.
      - Génération APK.
    </list-item>
  </list>
</box>

---

# 19. Priorisation des fonctionnalités

Pour éviter de développer trop de fonctionnalités simultanément, je recommande trois versions.

| Fonctionnalité | V1 – Essentielle | V2 – Avancée | V3 – Premium |
|---|:---:|:---:|:---:|
| Gestion des personnes | <badge color="success">Oui</badge> | | |
| Portefeuilles personnalisés | <badge color="success">Oui</badge> | | |
| Numéros associés | <badge color="success">Oui</badge> | | |
| Dépenses et revenus | <badge color="success">Oui</badge> | | |
| Frais de retrait | <badge color="success">Oui</badge> | | |
| Transferts | <badge color="success">Oui</badge> | | |
| Fonctionnement hors ligne | <badge color="success">Oui</badge> | | |
| Google Drive Backup | <badge color="success">Oui</badge> | | |
| Protection PIN | <badge color="success">Oui</badge> | | |
| Rapports financiers | <badge color="success">Oui</badge> | | |
| Objectifs d'épargne | | <badge color="info">Oui</badge> | |
| Budgets | | <badge color="info">Oui</badge> | |
| Dettes et créances | | <badge color="info">Oui</badge> | |
| Justificatifs | | <badge color="info">Oui</badge> | |
| Dépenses récurrentes | | <badge color="info">Oui</badge> | |
| Assistant intelligent | | | <badge color="discovery">Oui</badge> |
| Analyses financières avancées | | | <badge color="discovery">Oui</badge> |

**Ma recommandation :** la V1 doit déjà être un produit utilisable et fiable. Il ne faut pas repousser la gestion des frais, les transferts, les propriétaires ou la sauvegarde à une version ultérieure : ces fonctionnalités sont au cœur de ton idée.

---

# 20. Risques techniques et solutions

| Risque | Solution recommandée |
|---|---|
| Perte du téléphone | Sauvegarde Google Drive et export local |
| Sauvegarde corrompue | Vérification d'intégrité avant restauration |
| Perte de connexion | SQLite autonome |
| Double transaction | Identifiants uniques et transactions SQL |
| Erreur de calcul | Montants entiers et moteur financier centralisé |
| Mauvais taux de change | Taux datés et historisés |
| Modification accidentelle | Journal d'audit et opérations correctives |
| Vol du téléphone | Chiffrement et verrouillage biométrique |
| Conflit entre sauvegardes | Versionnement et confirmation avant remplacement |

---

# 21. Décisions de conception à respecter

Voici les décisions que je considère essentielles pour la réussite du projet :

1. Ne pas construire un backend obligatoire : l'application doit fonctionner intégralement en local.
2. Ne pas utiliser Google Drive comme base de données opérationnelle : Drive sert de destination de sauvegarde.
3. Ne pas stocker les soldes comme de simples valeurs modifiables sans historique.
4. Ne pas mélanger les frais avec les dépenses principales dans les rapports.
5. Ne pas mélanger les finances de différentes personnes.
6. Ne pas additionner des devises différentes sans conversion.
7. Ne pas supprimer directement les opérations financières validées.
8. Ne jamais écraser automatiquement les données locales lors d'une restauration.
9. Prévoir les migrations de base de données dès la première version.
10. Protéger les données financières aussi bien sur le téléphone que dans les sauvegardes.

---

# 22. Proposition d'identité de l'application

Je recommande une identité visuelle moderne, professionnelle et minimaliste.

Quelques propositions de noms :

<grid columns={2} gap={2}>
  <grid-item>
    <box border radius="lg" padding={3} gap={1}>
      <icon name="wallet" size="2xl" color="#0D9488"/>
      **MyWallet**
      <caption>Simple et international</caption>
    </box>
  </grid-item>
  <grid-item>
    <box border radius="lg" padding={3} gap={1}>
      <icon name="chart-no-axes-combined" size="2xl" color="#6366F1"/>
      **FinTrack**
      <caption>Suivi financier professionnel</caption>
    </box>
  </grid-item>
  <grid-item>
    <box border radius="lg" padding={3} gap={1}>
      <icon name="landmark" size="2xl" color="#D97706"/>
      **MonPatrimoine**
      <caption>Gestion du patrimoine personnel</caption>
    </box>
  </grid-item>
  <grid-item>
    <box border radius="lg" padding={3} gap={1}>
      <icon name="coins" size="2xl" color="#16A34A"/>
      **PocketLedger**
      <caption>Registre financier personnel</caption>
    </box>
  </grid-item>
</grid>

---

# 23. Décisions à prendre avant de commencer le développement

Le cahier des charges définit déjà une architecture et un périmètre fonctionnel. Il reste quelques décisions produit qui peuvent influencer le modèle de données et l'architecture.

Je te propose de confirmer ces six éléments avant de passer à la conception technique détaillée.

{@body const [name,setName] = DIL.useState("FinTrack")}
{@body const [sync,setSync] = DIL.useState("backup")}
{@body const [owners,setOwners] = DIL.useState("both")}
{@body const [currencies,setCurrencies] = DIL.useState("multi")}
{@body const [security,setSecurity] = DIL.useState("both")}
{@body const [scope,setScope] = DIL.useState("complete")}
<box border radius="2xl" padding={3} gap={3}>
  **1. Quel nom souhaites-tu donner à l'application ?**
  <radio-group direction="col" value={name} onChange={setName}>
    <radio value="FinTrack">FinTrack</radio>
    <radio value="MyWallet">MyWallet</radio>
    <radio value="MonPatrimoine">MonPatrimoine</radio>
    <radio value="PocketLedger">PocketLedger</radio>
  </radio-group>
  <divider color="subtle"/>
  **2. Comment souhaites-tu gérer Google Drive ?**
  <radio-group direction="col" value={sync} onChange={setSync}>
    <radio value="backup">Sauvegarde et restauration manuelles</radio>
    <radio value="automatic">Sauvegarde automatique</radio>
    <radio value="both">Manuelle et automatique (recommandé)</radio>
  </radio-group>
  <divider color="subtle"/>
  **3. Qui peut être propriétaire des portefeuilles ?**
  <radio-group direction="col" value={owners} onChange={setOwners}>
    <radio value="self">Moi uniquement</radio>
    <radio value="both">Moi et d'autres personnes (recommandé)</radio>
  </radio-group>
  <divider color="subtle"/>
  **4. Quelle gestion des devises souhaites-tu ?**
  <radio-group direction="col" value={currencies} onChange={setCurrencies}>
    <radio value="bif">BIF uniquement</radio>
    <radio value="multi">Multi-devises (recommandé)</radio>
  </radio-group>
  <divider color="subtle"/>
  **5. Quel niveau de sécurité ?**
  <radio-group direction="col" value={security} onChange={setSecurity}>
    <radio value="pin">PIN uniquement</radio>
    <radio value="biometric">Biométrie uniquement</radio>
    <radio value="both">PIN + biométrie (recommandé)</radio>
  </radio-group>
  <divider color="subtle"/>
  **6. Quel périmètre souhaites-tu développer en premier ?**
  <radio-group direction="col" value={scope} onChange={setScope}>
    <radio value="complete">Toutes les fonctionnalités essentielles V1</radio>
    <radio value="minimal">Une première version minimale, puis évolution</radio>
  </radio-group>
  <button block onClick={()=>GenUI.issueNewTurn("Voici mes décisions pour le projet d'application financière Flutter : Nom : "+name+" ; Google Drive : "+sync+" ; Propriétaires : "+owners+" ; Devises : "+currencies+" ; Sécurité : "+security+" ; Périmètre : "+scope+". Prépare maintenant le modèle de données SQLite/Drift complet, les entités, les relations, les règles métier détaillées, les use cases et le plan de développement technique étape par étape.")}>Valider mes décisions</button>
</box>

**Étape suivante :** après ces décisions, nous pourrons établir le dossier technique de développement : schéma SQLite/Drift complet, entités Dart, repositories, use cases, gestion des soldes, moteur de transactions et architecture Google Drive, avant de commencer à coder l'application Flutter.

---

*Exported with chatgpt-md-export · built by [Samandari](https://samandari.dev)*
