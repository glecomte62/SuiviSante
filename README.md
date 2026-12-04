# SuiviSanté

Application macOS personnelle de suivi de santé : documents médicaux, prises de sang avec courbes et
historique, traitements, mesures (poids, tension…), rendez-vous, rappels et praticiens.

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
