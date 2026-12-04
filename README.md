# SuiviSanté

Application macOS personnelle de suivi de santé : documents médicaux, prises de sang avec courbes,
historique et suivis thématiques (cholestérol, thyroïde, fer…), carnet de vaccination, traitements,
mesures (poids, tension, température… importables depuis l'app Santé de l'iPhone), rendez-vous, rappels
et praticiens.

> ⚠️ SuiviSanté est un outil personnel d'organisation. Ce n'est pas un dispositif médical : les
> couleurs « hors normes » reprennent les valeurs de référence du laboratoire et ne remplacent pas
> l'avis d'un médecin.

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
- Rien n'est envoyé sur Internet.

Configuration requise : macOS 27.

## Développement

```bash
scripts/test.sh        # tests unitaires
scripts/build.sh       # build Debug
scripts/install.sh     # build Release et copie dans /Applications
scripts/make-dmg.sh    # installeur dist/SuiviSante-<version>.dmg
scripts/make-iconset.sh  # régénère l'icône
```

Projet généré par [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`project.yml`). SwiftUI,
SwiftData, Swift Charts, PDFKit.
