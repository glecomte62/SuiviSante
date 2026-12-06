# SuiviSanté

Application macOS personnelle de suivi de santé : documents médicaux, prises de sang avec courbes,
historique et suivis thématiques (cholestérol, thyroïde, fer…), carnet de vaccination, traitements,
historique médical bâti par analyse locale des documents, mesures (poids, tension, température… importables depuis l'app Santé de l'iPhone), rendez-vous, rappels
et praticiens.

> ⚠️ SuiviSanté est un outil personnel d'organisation. Ce n'est pas un dispositif médical : les
> couleurs « hors normes » reprennent les valeurs de référence du laboratoire et ne remplacent pas
> l'avis d'un médecin.

## Documentation

- [Guide d'utilisation](docs/GUIDE-UTILISATEUR.md) — toutes les fonctions, pas à pas
- [Documentation technique](docs/ARCHITECTURE.md) — structure du code, données, algorithmes, tests, publication
- [Historique des versions](CHANGELOG.md)

## Fonctionnement

- Au premier lancement, choisissez votre **dossier médical** : chaque sous-dossier (Dentiste, ORL,
  Prise de sang…) devient une catégorie avec son icône. Les fichiers restent où ils sont ; un fichier
  ajouté dans le Finder apparaît dans l'app, un fichier glissé dans l'app est copié dans le bon
  sous-dossier.
- Les données saisies sont enregistrées dans `<dossier médical>/.suivisante/`. Si ce dossier est sur
  iCloud Drive, elles sont sauvegardées avec vos documents. **N'ouvrez pas l'app sur deux Mac en même
  temps.**
- **Prises de sang** : les comptes-rendus PDF du dossier de prises de sang sont détectés ; l'app lit
  les valeurs, les unités, les valeurs de référence et la colonne « Antériorités » (historique), puis
  vous laisse vérifier avant d'enregistrer. Courbe par marqueur avec zone normale, tableau comparatif.
- **Suivis thématiques** : Cholestérol, Glycémie, Inflammation, Fer & anémie, Thyroïde, Reins, Foie,
  Numération, Vitamines — évolution depuis le premier bilan, rapport cholestérol total / HDL.
- **Vaccinations** : certificats PDF du dossier de vaccinations analysés (vaccin, lot, date), statut
  par maladie (à jour / à prévoir / en retard), rappels (grippe chaque automne, tétanos tous les 10 ans,
  modifiables) et notifications.
- **App Santé** : sur l'iPhone, Santé → votre photo → « Exporter toutes les données de santé », puis
  Mesures → « Importer depuis Santé… » avec le fichier .zip. Poids, température, tension, FC au repos,
  saturation, glycémie, taille, masse grasse, pas. Un nouvel export n'ajoute que les nouvelles valeurs.
- **Traitements** : saisie assistée à partir de la liste officielle des médicaments belges (base SAM
  de l'AFMPS et de l'INAMI, données ouvertes) : recherche par nom ou principe actif, dosage rempli,
  principe actif, code ATC, liens vers la notice et le RCP, statut (retiré, suspendu), alerte quand
  deux traitements en cours contiennent la même molécule. La liste est livrée avec l'app ; le bouton
  « Mettre à jour la liste » (Traitements ou Réglages) la retélécharge depuis la base officielle.
- **Historique médical** (1.3) : les documents (PDF, scans et photos par OCR, Word) sont lus et analysés
  **sur le Mac** par l'IA d'Apple (règles fixes en repli). Frise par année (opérations,
  hospitalisations, consultations, examens, diagnostics, urgences, vaccinations), antécédents anciens,
  allergies, filtres, saisie avec date partielle.
- **À vérifier** : pour chaque document, propositions cochables et modifiables (événements, praticien,
  traitements, rappels, rendez-vous) ; rien n'est enregistré sans validation. Analyse automatique des
  nouveaux documents, « Analyser tout le dossier », réanalyse par document (corrections de dates sans
  doublon), Réessayer / Ignorer en cas d'échec.
- **Mise à jour 1.3** : le premier lancement met à jour la base `.suivisante` ; copiez ce dossier avant,
  la 1.2 pourrait ne plus l'ouvrir.
- Rien n'est envoyé sur Internet (seule la mise à jour de la liste des médicaments télécharge la base
  publique, sans rien transmettre).

Configuration requise : macOS 27.

## Développement

```bash
scripts/test.sh        # tests unitaires
scripts/build.sh       # build Debug
scripts/install.sh     # build Release et copie dans /Applications
scripts/make-dmg.sh    # installeur dist/SuiviSante-<version>.dmg
scripts/make-iconset.sh  # régénère l'icône
scripts/update-medicines.sh  # régénère la liste des médicaments intégrée (base SAM du jour)
```

Projet généré par [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`project.yml`). SwiftUI,
SwiftData, Swift Charts, PDFKit.
