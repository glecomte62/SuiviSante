# SuiviSanté — documentation technique

Pour l'utilisation de l'app, voir le [guide d'utilisation](GUIDE-UTILISATEUR.md). Les documents de
conception de chaque version sont dans [`docs/superpowers/specs`](superpowers/specs).

## Vue d'ensemble

| | |
|---|---|
| Plate-forme | macOS 27, app native SwiftUI |
| Frameworks | SwiftUI, SwiftData, Swift Charts, PDFKit, QuickLookUI, UserNotifications |
| Projet | généré par [XcodeGen](https://github.com/yonaskolb/XcodeGen) depuis `project.yml` (le `.xcodeproj` n'est pas versionné) |
| Identifiant | `fr.glecomte.SuiviSante` |
| Signature | ad hoc (`CODE_SIGN_IDENTITY: "-"`), sans App Sandbox ni Hardened Runtime |
| Tests | XCTest (`SuiviSanteTests`), fixtures **fictives** uniquement |
| Réseau | aucun, sauf la mise à jour de la liste des médicaments (téléchargement public) |

Principe : **la logique est pure et testable** (`Logic/`), sans SwiftUI ni SwiftData quand c'est
possible ; les **services** (`Services/`) font le lien avec le disque, les notifications et le réseau ;
les **vues** (`Views/`) n'implémentent que l'interface.

## Arborescence

```
project.yml                       configuration XcodeGen (version : MARKETING_VERSION)
SuiviSante/
  SuiviSanteApp.swift             @main ; RootView : choix du dossier, ouverture du ModelContainer ; scène Réglages
  AppSettings.swift               UserDefaults : dossier médical, styles de catégories, intervalles de vaccins,
                                  certificats déjà analysés
  Logic/
    TextNormalizer.swift          clé de comparaison (minuscules, sans accents ni ponctuation) ; NumberParsing
    ReferenceRange.swift          « 70 - 100 », « < 190 », « > 40 »… → bornes ; statut normal / bas / haut
    LabReportParser.swift         texte d'un compte-rendu → ParsedLabReport (lignes, antériorités, date, labo)
    LabImporter.swift             ParsedRow → LabReport / LabResult / LabMarker, historique
    LabThemes.swift               9 thèmes (cholestérol…) et évaluation des tendances
    CategoryStyle.swift           nom de dossier → symbole SF + couleur ; détection du dossier des prises de sang
    FolderScanner.swift           sous-dossiers et fichiers du dossier médical
    ReminderSchedule.swift        récurrences (jours / mois / ans) et échéance suivante
    Vaccines.swift                14 cibles vaccinales, intervalles de rappel, statut, lecture des certificats
    HealthExport.swift            types de l'app Santé et lecture en flux de export.xml
    MedicineCatalog.swift         liste des médicaments : format, recherche, molécules en double,
                                  lecture de l'export SAM, flux depuis un processus
  Models/Models.swift             modèles SwiftData + SchemaModels.all
  Services/
    MedicalFolder.swift           @Observable : catégories, surveillance du dossier, import de fichiers, texte des PDF
    PDFTextExtractor.swift        PDFKit → texte
    NotificationScheduler.swift   notifications locales (RDV, rappels, vaccins)
    Seed.swift                    types de mesures par défaut
    HealthImporter.swift          import des valeurs Santé (dédoublonnage), extraction du zip
    MedicineCatalogStore.swift    @Observable : chargement de la liste, mise à jour depuis la base SAM
  Resources/
    Assets.xcassets               icône et couleurs
    medicaments-be.lzfse          liste des médicaments livrée (générée, données publiques)
  Views/                          une sous-dossier par écran + Components/ (ReliefIcon, Card, formulaires, aperçus)
SuiviSanteTests/                  tests unitaires (fixtures fictives)
scripts/                          test, build, installation, DMG, icône, liste des médicaments
docs/                             guide, documentation technique, conceptions et plans
```

## Données

### Où

- **Dossier médical** (choisi par l'utilisateur, chemin dans `UserDefaults` sous `medicalFolderPath`) :
  source de vérité des **documents**. L'app ne copie ni ne déplace rien, sauf un fichier glissé dans
  l'app (copié dans la catégorie, nom dédoublonné par `FolderScanner.uniqueDestination`).
- **Base SwiftData** : `<dossier médical>/.suivisante/SuiviSante.store`. Elle suit donc le dossier
  (iCloud Drive). Pas de verrou : un seul Mac à la fois.
- **Liste des médicaments mise à jour** : `~/Library/Application Support/SuiviSante/medicaments-be.lzfse`.
- **Réglages** (`UserDefaults`, `fr.glecomte.SuiviSante`) : dossier, styles de catégories
  personnalisés, intervalles de vaccins personnalisés, certificats déjà analysés.

### Modèles SwiftData (`Models/Models.swift`)

| Modèle | Rôle | Points clés |
|---|---|---|
| `Practitioner` | praticien | nom, spécialité, téléphone, email, adresse, notes |
| `DocumentInfo` | métadonnées d'un fichier | clé = chemin relatif au dossier médical ; date, note, praticien |
| `LabMarker` | analyse (ex. « Glycémie ») | `key` normalisée **unique**, catégorie, unité préférée |
| `LabReport` | bilan | date, laboratoire, `sourcePath` du PDF, `fromHistory` (reconstitué par antériorités), résultats en cascade |
| `LabResult` | valeur | marqueur, valeur, texte brut, unité, bornes, texte des références |
| `Treatment` | traitement | nom, dosage, fréquence, début, fin, prescripteur, `medicineCode` (code SAM), `activeSubstances` |
| `MeasureType` | type de mesure | nom, unité, symbole, couleur, ordre, `healthKey` (lien avec un type Santé) |
| `Measure` | mesure | type, date, valeur, note, `sourceID` (dédoublonnage des imports Santé) |
| `Appointment` | rendez-vous | date, praticien, motif, lieu, notes, effectué |
| `Reminder` | rappel | intitulé, échéance, récurrence (encodée), praticien, actif ; `markDone()` avance l'échéance |
| `Vaccination` | dose | cible, vaccin, date, lot, notes, document |

Les ajouts de propriétés se font avec une valeur par défaut ou en optionnel, pour que SwiftData migre
la base existante automatiquement.

## Fonctions et algorithmes

### Dossier médical (`MedicalFolder`, `FolderScanner`, `CategoryStyle`)

- Chaque sous-dossier de premier niveau est une catégorie ; fichiers cachés et `.suivisante` ignorés.
- Surveillance par `DispatchSource.makeFileSystemObjectSource` sur la racine et chaque sous-dossier,
  avec un délai de 0,4 s avant de relire ; relecture aussi au retour au premier plan.
- Texte des PDF extrait par PDFKit et mis en cache en mémoire (recherche, import des bilans et des
  certificats).
- Icônes : règles par mots-clés sur le nom normalisé (mot entier pour les mots-clés de 3 lettres ou
  moins). Le dossier des prises de sang est celui qui contient *sang*, *analyse*, *biolog* ou *labo*.

### Comptes-rendus de prise de sang (`LabReportParser`, `LabImporter`)

Entrée : texte PDFKit (`page.string`). Format attendu, une ligne par résultat :
`<nom> <valeur> <unité> <références> [. <antériorité> (JJ/MM/AA)]`.

1. Date : motif « Prélevé le JJ/MM/AA », sinon première date trouvée. Laboratoire : première ligne
   contenant « Laboratoire ».
2. Par ligne : extraction puis suppression du suffixe d'antériorité, suppression du point final isolé.
3. Expression régulière nom / valeur (`<` ou `>` permis) / unité / références (`a - b`, `a-b`, `< b`,
   `<= b`, `> a`, `>= a`).
4. Lignes coupées : nom coupé (ligne terminée par `-` ou `(`, suite ajoutée si elle finit par `)`),
   unité coupée (suite d'unité + références sur la ligne suivante).
5. Catégorie courante : dernière ligne courte sans chiffre. Ignorés : commentaires `-`, en-têtes,
   lignes « Index ».

Import (`LabImporter.importRows`) : refus si le `sourcePath` est déjà importé
(`alreadyImported`) ; marqueurs créés au besoin ; antériorités ajoutées au bilan du même jour (sans
écraser une valeur existante) ou à un nouveau bilan `fromHistory` ; l'import du vrai PDF d'un jour
`fromHistory` le complète et le convertit.

### Thèmes et tendances (`LabThemes`)

`LabTheme.all` regroupe les marqueurs par motifs sur la clé normalisée (avec exclusions, ex.
hémoglobine *glyquée* hors numération). `TrendEvaluator.direction(first:last:range:)` compare la
première et la dernière valeur : **stable** si |Δ| < 2 % ; avec un seul plafond (`< b`), baisser est
**mieux** ; avec un seul plancher (`> a`), monter est **mieux** ; avec deux bornes, on compare l'écart
à la zone normale (même écart, notamment 0 aux deux dates → **stable**) ; sans référence → *changé*.

### Vaccinations (`Vaccines`)

- `VaccineTarget.all` : 14 cibles avec mots-clés (début de mot) et marques (Influvac, Comirnaty,
  Boostrix…).
- `VaccineInterval` : `none`, `seasonal` (15 octobre de l'année suivante), `every(Recurrence)` ;
  stocké en chaîne, personnalisable par cible (`AppSettings.vaccineInterval`).
- `VaccineSchedule.state` : en retard si l'échéance est passée, à prévoir à 60 jours ou moins.
- `VaccinationTextParser` : cible, vaccin, lot et date dans le texte d'un certificat.

### Import de l'app Santé (`HealthExport`, `HealthImporter`)

- Le zip est lu avec `/usr/bin/unzip` (`-Z1` pour la liste, `-p` pour l'extraction) ; l'entrée peut
  s'appeler `export.xml` ou `exportation.xml` (iPhone en français).
- `HealthExportParser` lit le XML en flux (`XMLParser`) ; 10 types (`HealthKind.all`) avec conversions
  d'unités. Pas : somme par jour et par source, puis maximum des sources (évite de compter deux fois
  iPhone et montre).
- Dédoublonnage par `Measure.sourceID` = `health:<type>:<date ISO à la seconde>` (par jour pour les
  pas) : un nouvel export n'ajoute que le nouveau, et met à jour une valeur modifiée.
- HealthKit n'est pas utilisable : pas d'app Santé sur Mac et pas de compte Apple Developer.

### Liste des médicaments belges (`MedicineCatalog`, `MedicineCatalogStore`)

**Source** : base officielle **SAM v2** (AFMPS, INAMI, CBIP), données ouvertes, export complet public :

```
https://www.vas.ehealth.fgov.be/websamcivics/samcivics/download/samv2-full-getLastVersion?xsd=6
https://www.vas.ehealth.fgov.be/websamcivics/samcivics/download/samv2-download?type=FULL&xsd=6&version=<N>
```

Le zip (≈ 120 Mo) contient une dizaine de fichiers XML ; seul `AMP-*.xml` (médicaments réels,
≈ 1,7 Go) est lu, **en flux** : `unzip -p` → `Pipe` → `Stream.getBoundStreams` (`ProcessStream`) →
`XMLParser` avec `shouldProcessNamespaces` (on travaille sur les noms locaux, les préfixes `ns4:`…
pouvant changer). Lecture complète : environ 45 s.

**Lecture (`SAMExportParser`)** :
- un élément `Amp` = un médicament (toutes tailles de boîte confondues) ;
- chaque information est versionnée par des blocs `Data from="…" to="…"` : pour chaque propriétaire
  (`Amp`, `AmpComponent`, `RealActualIngredient`, `Ampp`), on garde la version valable aujourd'hui,
  sinon la plus récente ;
- champs retenus : nom (`Name/Fr`), nom complet (`PrescriptionNameFamhp/Fr`), forme et voie du premier
  composant, principes actifs (`Type = ACTIVE_SUBSTANCE`, dosage `Quantity` + unité), société (bloc
  `Data` imbriqué actif de préférence), statut (`AUTHORIZED`, `SUSPENDED`, `REVOKED`), code ATC, liens
  `LeafletLink` et `SpcLink` du premier conditionnement autorisé qui en a.

**Fichier** : `MedicineCatalogFile { source, exportID, exportDate, entries }` en JSON (clés courtes)
compressé **LZFSE** (`NSData.compressed(using: .lzfse)`) : ≈ 7,8 Mo → ≈ 0,9 Mo.

**Recherche (`MedicineCatalog.search`)** : chaque mot tapé doit commencer un mot du nom, du nom
complet ou d'un principe actif (clés normalisées précalculées) ; tri : autorisés, puis nom commençant
par la recherche, puis médicament d'origine avant importation parallèle (parenthèse dans le nom
complet mais pas dans le nom), puis ordre alphabétique ; doublons exacts (nom complet + société +
statut) retirés.

**Dosage proposé (`MedicineEntry.dosageText`)** : dose écrite dans le nom (`doseInName`, ex.
« 160 mg - 12.5 mg »), sinon dosage de l'unique principe actif (sauf pourcentage) ; puis la forme.

**Lien automatique (`exactMatch`)** : nom identique (clé normalisée) ; parmi les autorisés s'il y en
a ; accepté seulement si tous les candidats ont les mêmes principes actifs.

**Molécules en double (`SubstanceOverlap.shared`)** : principes actifs (clé normalisée) présents dans
au moins deux traitements en cours.

**Chargement et mise à jour (`MedicineCatalogStore`)** : au premier besoin, décodage en tâche de fond
de la liste livrée et de la liste téléchargée, la plus récente (`exportDate`) gagne. Mise à jour :
dernière version (XSD 6, sinon 5) → téléchargement avec progression (`URLSessionDownloadDelegate`,
taille estimée à 120 Mo si inconnue) → lecture → écriture atomique dans Application Support →
remplacement en mémoire. Refus si moins de 1 000 médicaments lus.

### Analyse des documents (1.3)

Chaîne (voir la conception dans `docs/superpowers/specs/2026-12-06-suivi-sante-v1.3-historique-design.md`) :

```
fichier ─ DocumentReader ─ texte ─ TextChunker ─ DocumentAnalyzer ─ ExtractedDocument
 (PDF, image/OCR, docx)   (morceaux de 6 000 caractères)  (règles + modèle Apple, fusionnés)
                                         │
 base SwiftData ─────────────► ProposalMatcher ─► [Proposal] ─► DocumentAnalysis (JSON)
                                                                      │  vue À vérifier
                                          ProposalApplier ◄──────────┘  (cases, édition)
                                          └► Practitioner, HealthEvent, Treatment, Reminder, Appointment
```

| Fichier | Rôle |
|---|---|
| `Services/DocumentReader` | texte des PDF (PDFKit), OCR Vision pour scans et photos, Word ; fichiers iCloud |
| `Logic/TextChunker` | découpage en morceaux de 6 000 caractères au plus (fenêtre du modèle : 8 192 jetons) |
| `Logic/RuleBasedAnalyzer` | extraction par règles fixes (dates, auteurs, spécialités, délais) |
| `Services/AppleModelAnalyzer` | appel FoundationModels (`LanguageModelSession`, `@Generable`) |
| `Logic/ExtractionMerger` | fusion des morceaux, puis modèle + règles |
| `Services/DocumentAnalyzer` | orchestre règles et modèle ; repli « règles seules » sans Apple Intelligence |
| `Logic/ProposalMatcher` | pur : compare l'extraction à la base, produit les propositions |
| `Logic/ProposalApplier` | crée ou complète les objets à la validation |
| `Services/AnalysisQueue` | file en arrière-plan, un document à la fois, arrêt, nouveaux fichiers |
| `Views/History`, `Views/Review` | historique médical, vue À vérifier |

Choix :

- **Les règles fixes tournent toujours** et complètent les champs vides du modèle (le modèle a déjà
  manqué le nom d'un médecin) ; sans modèle, l'analyse est simplifiée (`AnalysisEngine.rules`).
- Les propositions sont stockées **en JSON** dans `DocumentAnalysis` (`proposalsData`), décodées élément
  par élément : une proposition illisible n'invalide pas les autres. États : `pending`, `validated`,
  `ignored`, `failed`.
- **Empreinte** d'un document = taille + date de modification ; un document n'est ré-analysé que si
  elle change (ou à la demande).
- `HealthEvent.year` est optionnel (date à compléter) ; `origin` vaut `detected` ou `manual`.
- **Réanalyse** : le matcher ne propose une correction (`replacesEventID`, `previousDate`) que pour un
  événement `detected` du même document, retrouvé sans ambiguïté (même type et même intitulé) ; le
  `ProposalApplier` ne modifie que des événements encore `detected` : un événement édité à la main
  (`origin = manual`) n'est jamais écrasé.
- Un praticien cité dans plusieurs documents est rapproché de la fiche existante (« Existant ») ; dans une
  même validation, il est créé une seule fois.
- Base : les modèles `HealthEvent` et `DocumentAnalysis` s'ajoutent à `SchemaModels.all` ; SwiftData migre
  la base 1.2 à l'ouverture (testé dans `SchemaMigrationTests`). Une base ouverte par la 1.3 peut ne plus
  s'ouvrir avec la 1.2.
- Confidentialité : lecture, OCR et modèle s'exécutent sur le Mac ; le journal ne contient aucune donnée.

### Notifications (`NotificationScheduler`)

Recalculées à l'ouverture de la base et après chaque modification d'un rendez-vous, d'un rappel ou
d'une vaccination : rendez-vous la veille à 9 h, rappels actifs et rappels de vaccins le jour J à 9 h. Identifiants préfixés pour ne retirer que les notifications de l'app.

## Interface

- `MainView` : `NavigationSplitView` ; barre latérale en deux sections (*Santé* : tableau de bord,
  analyses, vaccinations, traitements, mesures, rendez-vous & rappels, praticiens ; *Documents* : une
  ligne par catégorie, glisser-déposer, menu contextuel) ; bas de barre : nouvelle catégorie, menu du
  dossier.
- Composants communs (`Views/Components`) : `ReliefIcon` (pastille en relief : dégradé, reflet,
  ombre), `Card`, `PageHeader`, `EmptyHint`, `Fmt` (formats français), `EditorSheet` (feuille
  d'édition standard avec Supprimer / Annuler / Enregistrer), `PractitionerPicker`,
  `OptionalDatePicker`, aperçus PDF et Quick Look.
- Scène `Settings` : `MedicineCatalogPanel` (liste des médicaments) et `AnalysisSettingsPanel` (analyse
  automatique des nouveaux documents, état de l'IA d'Apple). « Analyser tout le dossier » est dans la vue
  À vérifier : la fenêtre Réglages n'a accès ni au dossier ni à la base.

## Tests

```bash
scripts/test.sh                                                 # tous les tests
scripts/test.sh -only-testing:SuiviSanteTests/MedicineCatalogTests  # une classe
```

| Fichier | Couvre |
|---|---|
| `TextNormalizerTests`, `ReferenceRangeTests` | normalisation, nombres, plages de référence |
| `LabReportParserTests` | lecture d'un compte-rendu fictif (antériorités, lignes coupées, catégories) |
| `LabImporterTests` | import, historique, complétion d'un bilan historique, double import |
| `CategoryStyleTests`, `FolderScannerTests`, `ReminderScheduleTests` | icônes, scan de dossier, récurrences |
| `VaccinationTests` | cibles, intervalles, statut, lecture de certificats fictifs |
| `LabThemeTests` | appartenance aux thèmes, tendances |
| `HealthExportTests` | lecture d'un export Santé fictif, pas par jour, dédoublonnage |
| `MedicineCatalogTests` | lecture d'un extrait SAM fictif, dosage, recherche, importations parallèles, compression, molécules en double |

**Règle absolue** : le dépôt est public. Aucune donnée médicale réelle (valeurs, noms, dates,
extraits de comptes-rendus ou de certificats) dans les tests, la documentation ou les commits ; les
fixtures sont inventées. Vérifier avec `git grep` avant chaque envoi.

### Vérifier l'interface sans capture d'écran

En build Debug, `SUIVISANTE_SNAPSHOT=<dossier>` fait dessiner chaque écran en PNG par l'app elle-même
(`SnapshotRunner`), sans autorisation d'enregistrement d'écran. Options :
`SUIVISANTE_SNAPSHOT_HEALTH=<export.zip>` (import Santé), `SUIVISANTE_SNAPSHOT_TREATMENTS=1`
(traitements d'essai et vues de la liste des médicaments). Le dossier médical peut être passé en
argument : `SuiviSante -medicalFolderPath <copie du dossier>`. Ce mode ne fonctionne pas si l'app
installée est déjà ouverte ; dans ce cas, rendre les vues dans un test temporaire (`NSHostingView` +
`cacheDisplay`). Toujours travailler sur une **copie** du dossier médical.

## Scripts

| Script | Rôle |
|---|---|
| `scripts/test.sh` | `xcodegen generate` puis tests (DerivedData `SuiviSante-cli`) |
| `scripts/build.sh` | build Debug (ou `CONFIGURATION=Release`) |
| `scripts/install.sh` | quitte l'app, build Release, copie dans `/Applications` |
| `scripts/make-dmg.sh` | installeur `dist/SuiviSante-<version>.dmg` avec `LISEZ-MOI.txt` |
| `scripts/make-icon.swift`, `scripts/make-iconset.sh` | dessin et génération de l'icône (cœur blanc, croix verte) |
| `scripts/update-medicines.sh` | télécharge la base SAM du jour et régénère `Resources/medicaments-be.lzfse` |

## Publier une version

1. Mettre à jour `MARKETING_VERSION` et `CURRENT_PROJECT_VERSION` dans `project.yml`, le
   [CHANGELOG](../CHANGELOG.md), le README, le guide et `scripts/LISEZ-MOI.txt`.
2. Facultatif : `scripts/update-medicines.sh` pour livrer une liste des médicaments récente.
3. `scripts/test.sh` → `TESTS OK`.
4. `git grep` de contrôle (aucune donnée personnelle), commit (adresse noreply GitHub), `git push`.
5. `scripts/install.sh`, `scripts/make-dmg.sh`.
6. `gh release create vX.Y dist/SuiviSante-X.Y.dmg --title "SuiviSanté X.Y" --notes "…"`.

## Limites connues

- Un seul Mac à la fois sur la même base.
- Les métadonnées d'un document sont perdues s'il est renommé ou déplacé dans le Finder.
- Le lecteur de comptes-rendus est calé sur une mise en page ; les PDF scannés ne sont pas lus (pas d'OCR).
- Pas d'accès direct à HealthKit : import par l'export de l'iPhone.
- La liste des médicaments ne détecte que les molécules en double, pas les interactions.
- App non notariée : autorisation manuelle au premier lancement.
