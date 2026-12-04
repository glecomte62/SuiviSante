# SuiviSanté — conception v1

Date : 2026-12-04

## Objectif

App macOS native et personnelle de suivi de santé : documents médicaux, résultats
de prises de sang avec courbes, traitements, mesures, rendez-vous/rappels et
praticiens. Interface colorée avec des icônes « en relief ». Toutes les données
restent locales (dossier iCloud Drive de l'utilisateur) ; aucun service réseau.

Le code est publié dans un dépôt GitHub **public** : il ne doit contenir
**aucune donnée personnelle** (ni chemin, ni nom, ni fichier médical réel, ni
extrait de compte-rendu réel dans les tests).

## Contraintes techniques

- SwiftUI + SwiftData + Swift Charts + PDFKit, macOS 27.0 minimum.
- Projet généré avec XcodeGen (`project.yml`), même configuration que SuiviAuto :
  bundle `fr.glecomte.SuiviSante`, signature ad hoc, sans sandbox, sans
  Hardened Runtime.
- Emplacement du code : `~/Library/Mobile Documents/com~apple~CloudDocs/Documents/XCODE/SUIVISANTE`, branche `main`.
- Commits avec l'adresse noreply GitHub (config locale du dépôt).

## 1. Dossier médical et stockage

- **Premier lancement** : écran d'accueil qui demande de choisir le dossier
  médical (`NSOpenPanel`, dossiers uniquement). Le chemin est mémorisé dans
  `UserDefaults` (clé `medicalFolderPath`). Modifiable dans les Réglages.
- **Base SwiftData** : `<dossier médical>/.suivisante/SuiviSante.store`. Le
  sous-dossier est créé s'il n'existe pas. Limite connue et acceptée : ne pas
  ouvrir l'app sur deux Mac en même temps (un avertissement figure dans le README).
- **Documents** : le dossier médical est la source de vérité. Chaque
  sous-dossier de premier niveau est une **catégorie**. Les fichiers sont
  listés directement depuis le disque (pas de copie). Les fichiers cachés et
  `.suivisante` sont ignorés.
- **Surveillance** : l'app rescane le dossier au lancement, au retour au premier
  plan et via `DispatchSource`/FSEvents sur le dossier racine et ses
  sous-dossiers ; la liste se met à jour seule.
- **Import par l'app** : glisser-déposer un fichier sur une catégorie le
  **copie** dans le sous-dossier correspondant (suffixe ` (2)` en cas de
  conflit de nom). Bouton « Nouvelle catégorie » = création d'un sous-dossier.
- **Métadonnées de documents** (date du document, praticien lié, note) : stockées
  en SwiftData dans `DocumentInfo`, clé = chemin relatif au dossier médical.
  Un document renommé/déplacé dans le Finder perd ses métadonnées (accepté en v1).

## 2. Modèle de données (SwiftData)

- `Practitioner` : nom, spécialité, téléphone, email, adresse, notes.
- `DocumentInfo` : relativePath (unique), date?, note, practitioner?.
- `LabReport` (bilan) : date de prélèvement, laboratoire, relativePath du PDF
  source?, `fromHistory` (Bool : bilan reconstitué uniquement à partir
  d'antériorités), results [`LabResult`].
- `LabResult` : marker (`LabMarker`), valeur (Double), texte brut de la valeur,
  unité, borne basse?, borne haute?, texte brut des références.
- `LabMarker` : nom affiché, clé normalisée (unique : minuscules, sans accents,
  espaces/ponctuation compressés), catégorie (ex. « Bilan lipidique »), unité
  préférée.
- `Treatment` : médicament, dosage, fréquence, début, fin?, prescripteur
  (`Practitioner`?), document lié (relativePath?), notes. « En cours » = fin
  nulle ou future.
- `MeasureType` : nom, unité, symbole SF, couleur ; types par défaut créés au
  premier lancement : Poids (kg), Tension systolique/diastolique (mmHg),
  Fréquence cardiaque (bpm).
- `Measure` : type, date, valeur, note.
- `Appointment` : date, praticien?, motif, lieu, notes, fait (Bool).
- `Reminder` : titre, prochaine échéance, récurrence (aucune / N jours / N mois /
  N ans), praticien?, actif. Marquer « fait » avance l'échéance d'une période
  (ou désactive si non récurrent).

## 3. Interface

Fenêtre `NavigationSplitView`, barre latérale colorée. Chaque entrée a une
**pastille en relief** (`ReliefIcon` : rond/carré arrondi, dégradé linéaire de
la couleur, reflet blanc en haut, ombre portée, symbole SF blanc).

Barre latérale :
1. Tableau de bord
2. Documents (section dépliée : une ligne par catégorie)
3. Analyses
4. Traitements
5. Mesures
6. Rendez-vous & rappels
7. Praticiens

**Icônes de catégories** : table de correspondance par mots-clés du nom du
dossier (insensible à la casse/aux accents), ex. PRISE DE SANG → `drop.fill`
rouge, DENTISTE → `mouth.fill` blanc/bleu, ORL → `ear.fill`, VACCINATIONS →
`syringe.fill`, PHARMACIE → `pills.fill`, GENERALISTE → `stethoscope`,
LUNETTES → `eyeglasses`, ORTHOPEDIE → `figure.walk`, URGENCES →
`cross.case.fill`, PSYCH* → `brain.head.profile`, DERMATO → `hand.raised.fill`,
EXAMEN → `waveform.path.ecg`, défaut → `folder.fill`. L'utilisateur peut
changer symbole et couleur d'une catégorie (stocké en `UserDefaults`).

**Tableau de bord** : cartes en relief — prochains RDV (3), rappels en retard
ou à moins de 30 jours, dernières valeurs hors normes du dernier bilan,
traitements en cours, 5 derniers documents (date de modification).

**Documents** : liste triée par date (date `DocumentInfo` sinon date de
modification) avec aperçu PDF (`PDFView`) / Quick Look pour les autres
formats, boutons « Ouvrir », « Afficher dans le Finder », édition des
métadonnées. Champ de recherche : nom de fichier + texte des PDF (texte extrait
par PDFKit, mis en cache en mémoire).

**Analyses** :
- Liste des bilans (date, nb de valeurs, nb hors normes).
- Liste des marqueurs groupés par catégorie avec dernière valeur et pastille
  verte/rouge ; clic → courbe Swift Charts avec bande de référence verte
  (`RectangleMark`) et points rouges hors normes.
- Tableau comparatif : marqueurs en lignes, bilans en colonnes.
- Bouton « Importer un PDF » + détection automatique des PDF de la catégorie
  de prise de sang non encore importés (bandeau « N nouveaux bilans à
  importer »). La catégorie analyses = sous-dossier dont l'icône est
  « prise de sang » (mot-clé SANG/ANALYSE/BIOLOGIE).
- Saisie manuelle d'un bilan.

**Traitements, Mesures, RDV & rappels, Praticiens** : listes + formulaires
d'édition en feuille ; Mesures avec courbe par type ; RDV et rappels
déclenchent des notifications locales (`UNUserNotificationCenter`) la veille
à 9 h pour un RDV et le jour J à 9 h pour un rappel.

## 4. Import des prises de sang

`LabReportParser` (pur, testable) : entrée = texte extrait (`pdftotext`
n'est pas disponible dans l'app → PDFKit `page.string`), sortie =
`ParsedLabReport { date, laboratory, rows: [ParsedRow] }`.

Format observé du texte PDFKit (une ligne par résultat, antériorité collée) :
`Glycémie 95 mg/dL 70 - 100 . 88 (01/09/24)`,
`Facteur X 12 UI/ml <15 .`, `Anticorps Y <1.0 U/ml <5.0 .`,
`Globules blancs 6.50 103/mm3 3.5-11 . 6.10 (01/09/24)`.

Règles :
- Date de prélèvement : motif `Prélevé le JJ/MM/AA` ; sinon première date
  `JJ/MM/AAAA` ou `JJ/MM/AA` trouvée.
- Laboratoire : première ligne non vide contenant « Laboratoire ».
- Prétraitement de chaque ligne : extraire puis retirer le suffixe
  d'antériorité ` [.] <valeur> (JJ/MM/AA)` (la valeur et la date sont
  conservées dans `ParsedRow.previous: (value, date)?`), puis retirer le point
  final isolé ` .`.
- Ligne de résultat (regex sur la ligne nettoyée) :
  `^<nom> <valeur> <unité> <références>?$` où valeur = nombre (virgule ou
  point) éventuellement précédé de `<`/`>` ; unité = un jeton sans espace ;
  références reconnues : `a - b`, `a-b`, `< b`, `<b`, `<= b`, `> a`, `>a`,
  `>= a`. Le nom est tout ce qui précède la valeur (doit contenir une lettre).
- Lignes coupées :
  - nom coupé (ligne courante sans valeur terminée par `-` ou `(`, suivie
    d'une ligne commençant par la valeur) : les deux lignes sont fusionnées ;
    la ligne de suite du nom (ex. `Formule)`) est ajoutée au nom si elle se
    termine par `)` et ne contient pas de chiffre ;
  - unité coupée (ligne de résultat sans références suivie d'une ligne
    `<suite unité> <références>`) : la suite est concaténée à l'unité et les
    références prises sur la ligne suivante.
- La catégorie courante = dernière ligne sans chiffre, courte (< 60 car.),
  ne commençant pas par `-`, rencontrée avant le résultat.
- Ignorés : commentaires commençant par `-`, lignes d'en-tête (Patient,
  Docteur, Nos références, Prélevé, Complet, Page x / y, Nom Résultat…),
  lignes « Index ».

**Historique des valeurs (antériorités)** : à l'enregistrement, chaque
antériorité devient un résultat daté de sa propre date :
- s'il existe déjà un bilan à cette date (même jour), le résultat y est ajouté
  seulement si ce marqueur n'y figure pas déjà (une valeur existante n'est
  jamais écrasée par une antériorité) ;
- sinon un `LabReport` est créé avec `fromHistory = true`, même laboratoire,
  sans PDF source ;
- les bornes de référence reprises sont celles de la ligne courante.
Quand on importe plus tard le PDF correspondant à un bilan `fromHistory`, on
complète ce bilan : ses valeurs sont remplacées par celles du PDF,
`fromHistory` passe à false et le PDF est rattaché. Dans l'interface, les
bilans reconstitués portent la mention « Historique » et leurs points sur les
courbes sont creux.
L'écran de vérification affiche l'antériorité dans une colonne « Précédent »
(case à cocher globale « Importer aussi l'historique », cochée par défaut).

Écran de vérification avant enregistrement : tableau éditable (nom, valeur,
unité, référence) avec cases à cocher, date modifiable ; « Enregistrer » crée
le `LabReport` et les `LabMarker` manquants. Un même PDF (relativePath) ne
peut pas être importé deux fois.

## 5. Erreurs

- Dossier médical introuvable (iCloud non synchronisé, disque renommé) :
  écran « Dossier introuvable » avec bouton « Choisir à nouveau ».
- Échec d'ouverture de la base : alerte avec le chemin et l'erreur ; l'app ne
  supprime jamais la base.
- PDF sans texte (scan) : message « Aucune valeur reconnue, saisie manuelle »
  et ouverture du formulaire vide pré-daté.

## 6. Tests et distribution

- Tests XCTest : `LabReportParser` (fixtures texte **fictives** reproduisant la
  mise en page, avec antériorités, commentaires, références variées),
  normalisation des marqueurs, avancement des rappels, correspondance
  catégorie → icône, scan de dossier sur un dossier temporaire.
- Scripts : `scripts/test.sh`, `build.sh`, `install.sh` (→ /Applications),
  `make-dmg.sh` (→ dist/, ignoré par git), `make-icon.swift` (icône : cœur
  rouge en relief + croix sur fond dégradé).
- README avec avertissement : app personnelle, pas un dispositif médical.
- `.gitignore` : `dist/`, `build/`, `*.store*`, `.suivisante/`, `xcuserdata/`.

## Hors périmètre v1

App iPhone, synchro CloudKit, OCR des PDF scannés, export PDF des courbes,
multi-patients.
