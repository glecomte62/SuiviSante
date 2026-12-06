# Historique des versions

## 1.3 — décembre 2026

**Historique médical construit à partir de vos documents**, analysés sur le Mac par l'IA d'Apple.

### Mise à jour importante

Le premier lancement de la 1.3 **met à jour la base de données** du dossier `MEDICAL/.suivisante`.
**Sauvegardez-la d'abord** (copiez le dossier `.suivisante`). Ensuite, la version 1.2 peut ne plus
pouvoir l'ouvrir : si un autre Mac utilise le même dossier iCloud, installez aussi la 1.3 dessus.

### Nouveautés

- Lecture de tous les documents : PDF, scans et photos (reconnaissance de texte), fichiers Word.
- **Historique médical** : frise par année (opérations, hospitalisations, consultations, examens,
  diagnostics, urgences, vaccinations), antécédents anciens cités dans les courriers, allergies en tête,
  filtres, saisie manuelle avec date partielle (année seule, mois et année).
- **À vérifier** : pour chaque document, propositions cochables et modifiables — événements, praticien
  (nouveau ou fiche complétée), traitements (liste officielle belge), rappels et rendez-vous.
  Rien n'est enregistré sans validation.
- Analyse automatique des nouveaux documents (désactivable dans Réglages) ; bouton **Analyser tout le
  dossier** en haut de la page À vérifier.
- **Réanalyser** un document (bouton ↻ dans la liste des documents, en-tête de la fiche, événements de
  l'historique) ; pastille d'état d'analyse dans les listes. Une date modifiée par la réanalyse est
  proposée comme correction de l'événement existant (« Corrige l'événement existant ») ; les événements
  modifiés à la main deviennent manuels et ne sont jamais écrasés.
- Un praticien cité dans plusieurs documents n'est créé qu'une fois (les propositions suivantes
  indiquent « Existant »).
- Documents en échec : **Réessayer** ou **Ignorer**.
- Nouvelle icône pour les catégories de gastro-entérologie.
- Sans Apple Intelligence : analyse simplifiée par règles fixes.
- Confidentialité : aucun texte ne quitte le Mac.

## 1.2 — 4 décembre 2026

**Traitements : liste officielle des médicaments belges** (base SAM de l'AFMPS et de l'INAMI).

- Suggestions par nom ou par principe actif, sans tenir compte des accents ; médicaments autorisés
  et médicaments d'origine en premier.
- Dosage rempli automatiquement ; fiche avec principe actif, forme, code ATC, laboratoire.
- Boutons **Notice** et **RCP** vers les documents officiels de l'AFMPS.
- Pastille **Retiré du marché** / **Suspendu** sur les traitements en cours.
- Alerte quand deux traitements en cours contiennent la même molécule.
- Traitements déjà saisis reliés automatiquement quand le nom correspond.
- Liste intégrée (base du 04/12/2026 : 20 215 médicaments, dont 13 808 autorisés) et bouton
  **Mettre à jour la liste** (Traitements ou Réglages).
- Script `scripts/update-medicines.sh` pour régénérer la liste livrée.

## 1.1 — 4 décembre 2026

- **Carnet de vaccination** : lecture des certificats PDF (vaccin, lot, date), statut par maladie
  (à jour, à prévoir, en retard), rythmes de rappel modifiables, notifications.
- **Suivis thématiques** dans Analyses : Cholestérol, Glycémie, Inflammation, Fer & anémie,
  Thyroïde, Reins, Foie, Numération, Vitamines ; évolution depuis le premier bilan ; rapport
  cholestérol total / HDL.
- **Import de l'app Santé** (export de l'iPhone) : poids, température, tension, fréquence cardiaque
  au repos, saturation, glycémie, taille, masse grasse, pas ; réimport sans doublons.
- Mesures : période 3 mois / 1 an / tout, statistiques, pas en barres, axe adapté aux valeurs.
- Tableau de bord : cartes Vaccins et Suivis.

## 1.0 — 4 décembre 2026

- Lecture du dossier médical : une catégorie par sous-dossier, icônes automatiques, surveillance
  du dossier, glisser-déposer, recherche dans le texte des PDF, fiche de document.
- **Analyses** : import des comptes-rendus PDF avec vérification, historique (antériorités),
  courbes avec zone normale, tableau comparatif, saisie manuelle.
- Traitements, mesures, rendez-vous et rappels (avec notifications), praticiens, tableau de bord.
