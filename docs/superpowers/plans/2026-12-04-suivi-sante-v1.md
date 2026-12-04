# SuiviSanté v1 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** App macOS SwiftUI de suivi de santé (documents du dossier médical, prises de sang avec historique et courbes, traitements, mesures, RDV/rappels, praticiens).

**Architecture:** Logique pure et testable dans `SuiviSante/Logic` (parseur de comptes-rendus, normalisation, icônes de catégories, rappels, scan de dossier, import de bilans). Modèles SwiftData dans `Models`, services d'accès disque/notifications dans `Services`, vues SwiftUI dans `Views`. Base SwiftData dans `<dossier médical>/.suivisante/`.

**Tech Stack:** Swift 5, SwiftUI, SwiftData, Swift Charts, PDFKit, QuickLookUI, UserNotifications, XcodeGen, XCTest. macOS 27.

Spec : `docs/superpowers/specs/2026-12-04-suivi-sante-design.md`.

---

## Structure des fichiers

```
project.yml                      XcodeGen (copie adaptée de SuiviAuto)
scripts/test.sh build.sh install.sh make-dmg.sh make-icon.swift make-iconset.sh
SuiviSante/
  SuiviSanteApp.swift            @main, ouverture du ModelContainer, écran de choix du dossier
  AppSettings.swift              UserDefaults : chemin du dossier médical, réglages de catégories
  Logic/
    TextNormalizer.swift         clé normalisée (minuscules, sans accents, ponctuation compressée)
    LabReportParser.swift        texte → ParsedLabReport (règles section 4 de la spec)
    LabImporter.swift            ParsedLabReport → LabReport/LabResult/LabMarker (+ historique)
    ReferenceRange.swift         parsing « a - b », « < b »… et statut normal/bas/haut
    CategoryStyle.swift          nom de dossier → symbole SF + couleur
    ReminderSchedule.swift       récurrence et avancement d'échéance
    FolderScanner.swift          liste catégories/fichiers d'un dossier racine
  Models/
    Practitioner.swift DocumentInfo.swift LabReport.swift LabResult.swift LabMarker.swift
    Treatment.swift MeasureType.swift Measure.swift Appointment.swift Reminder.swift
    SchemaModels.swift
  Services/
    MedicalFolder.swift          @Observable : scan + surveillance (DispatchSource), import de fichiers
    PDFTextExtractor.swift       PDFKit → texte
    NotificationScheduler.swift  notifications RDV/rappels
    Seed.swift                   types de mesures par défaut
  Views/
    ContentView.swift SidebarView.swift
    Components/ReliefIcon.swift Card.swift Formatters.swift QuickLookPreview.swift
    Dashboard/DashboardView.swift
    Documents/CategoryView.swift DocumentDetailView.swift
    Labs/LabsView.swift MarkerChartView.swift LabComparisonView.swift LabImportView.swift LabManualEntryView.swift
    Treatments/TreatmentsView.swift
    Measures/MeasuresView.swift
    Agenda/AgendaView.swift
    Practitioners/PractitionersView.swift
    Onboarding/FolderPickerView.swift
SuiviSanteTests/
  TextNormalizerTests.swift ReferenceRangeTests.swift LabReportParserTests.swift
  LabImporterTests.swift CategoryStyleTests.swift ReminderScheduleTests.swift FolderScannerTests.swift
```

Toutes les fixtures de test sont **fictives** (noms, valeurs, laboratoire inventés).

---

### Task 1 : Squelette du projet

**Files:** Create `project.yml`, `scripts/test.sh`, `scripts/build.sh`, `SuiviSante/SuiviSanteApp.swift` (fenêtre vide), `SuiviSanteTests/SmokeTests.swift`, `SuiviSante/Resources/Assets.xcassets`.

- [ ] `project.yml` = celui de SuiviAuto avec `SuiviAuto` → `SuiviSante`, `MARKETING_VERSION: "1.0"`, `CURRENT_PROJECT_VERSION: "1"`, catégorie `public.app-category.medical`.
- [ ] Scripts `test.sh`/`build.sh` = ceux de SuiviAuto renommés (DerivedData `SuiviSante-cli`).
- [ ] Run `scripts/test.sh` → `TESTS OK`.
- [ ] Commit `Squelette du projet SuiviSanté`.

### Task 2 : TextNormalizer + ReferenceRange (TDD)

API :
```swift
enum TextNormalizer { static func key(_ s: String) -> String }
struct ReferenceRange: Equatable { var low: Double?; var high: Double?
  static func parse(_ s: String) -> ReferenceRange?
  func status(of value: Double) -> LabStatus }   // .normal / .low / .high
enum LabStatus { case normal, low, high, unknown }
enum NumberParsing { static func double(_ s: String) -> Double? }  // virgule ou point, préfixe </> ignoré
```
Tests :
```swift
XCTAssertEqual(TextNormalizer.key("  Cholestérol  Total "), "cholesterol total")
XCTAssertEqual(TextNormalizer.key("GOT/AST"), "got ast")
XCTAssertEqual(ReferenceRange.parse("70 - 100"), ReferenceRange(low: 70, high: 100))
XCTAssertEqual(ReferenceRange.parse("3.5-11"), ReferenceRange(low: 3.5, high: 11))
XCTAssertEqual(ReferenceRange.parse("< 190"), ReferenceRange(low: nil, high: 190))
XCTAssertEqual(ReferenceRange.parse("<15"), ReferenceRange(low: nil, high: 15))
XCTAssertEqual(ReferenceRange.parse("> 40"), ReferenceRange(low: 40, high: nil))
XCTAssertNil(ReferenceRange.parse("abc"))
XCTAssertEqual(ReferenceRange(low: 70, high: 100).status(of: 101), .high)
XCTAssertEqual(ReferenceRange(low: 40, high: nil).status(of: 39), .low)
XCTAssertEqual(NumberParsing.double("<1,2"), 1.2)
```
- [ ] Tests rouges → implémentation → verts → commit.

### Task 3 : LabReportParser (TDD)

API :
```swift
struct ParsedRow: Equatable { var name: String; var valueText: String; var value: Double
  var unit: String; var referenceText: String; var category: String?
  var previous: PreviousValue? }
struct PreviousValue: Equatable { var value: Double; var valueText: String; var date: Date }
struct ParsedLabReport { var date: Date?; var laboratory: String?; var rows: [ParsedRow] }
enum LabReportParser { static func parse(_ text: String) -> ParsedLabReport }
```
Fixture fictive (`SuiviSanteTests/LabReportParserTests.swift`, chaîne littérale) couvrant : en-tête avec `Prélevé le 03/02/25 à 08:10`, section `Métabolisme glucidique`, ligne avec antériorité, ligne `<x U/ml <5.3 .`, plage `3.5-11`, commentaires `- …`, lignes `Index H >= 1 :`, nom coupé `LDL calculé (Test-` / `155 mg/dL < 116 . 160 (01/09/24)` / `Formule)`, unité coupée `DFG 90 mL/min/1.73` / `m2 > 60 85 (01/09/24)`.
Tests : nombre de lignes reconnues, date du prélèvement, valeurs/unité/références d'une ligne simple, `previous` (valeur + date), nom fusionné `LDL calculé (Test-Formule)`, unité `mL/min/1.73 m2` + références `> 60`, catégorie, absence de lignes de commentaire.
- [ ] Tests rouges → implémentation → verts → commit.

### Task 4 : Modèles SwiftData

Classes `@Model` selon la section 2 de la spec, `SchemaModels.all`. `LabMarker.key` `@Attribute(.unique)`. Relations : `LabReport.results` cascade, `LabResult.report`, `LabResult.marker`.
- [ ] Build OK, commit.

### Task 5 : LabImporter (TDD, conteneur en mémoire)

API :
```swift
enum LabImporter {
  static func importReport(_ parsed: ParsedLabReport, date: Date, laboratory: String?,
                           sourcePath: String?, includeHistory: Bool,
                           in context: ModelContext) throws -> LabReport
}
```
Tests :
1. Import simple : crée le bilan, les marqueurs, les résultats.
2. Historique : antériorité au 01/09/24 → bilan `fromHistory` au 01/09/24 avec la valeur.
3. Deux imports partageant la même date d'antériorité → un seul bilan historique, pas de doublon de marqueur.
4. Import ultérieur du PDF du 01/09/24 → le bilan historique est complété : valeurs remplacées, `fromHistory == false`, `sourcePath` renseigné.
5. Valeur existante jamais écrasée par une antériorité.
6. Même `sourcePath` importé deux fois → erreur `LabImporter.Error.alreadyImported`.
- [ ] Rouges → implémentation → verts → commit.

### Task 6 : CategoryStyle, ReminderSchedule, FolderScanner (TDD)

```swift
struct CategoryStyle: Equatable { var symbol: String; var colorName: String
  static func forFolder(_ name: String) -> CategoryStyle
  static func isLabFolder(_ name: String) -> Bool }
enum Recurrence: Codable { case none, days(Int), months(Int), years(Int) }
enum ReminderSchedule { static func next(after: Date, recurrence: Recurrence) -> Date? }
struct FolderCategory { var name: String; var url: URL; var files: [URL] }
enum FolderScanner { static func scan(root: URL) throws -> [FolderCategory]
  static func uniqueDestination(for file: String, in dir: URL) -> URL }
```
Tests : `PRISE DE SANG` → `drop.fill` + labo vrai ; `Dentiste` → `mouth.fill` ; inconnu → `folder.fill` ; `years(1)` du 15/10/2026 → 15/10/2027 ; `none` → nil ; scan d'un dossier temporaire (ignore `.DS_Store`, `.suivisante`, fichiers à la racine), tri alphabétique ; `uniqueDestination` → `a (2).pdf`.
- [ ] Rouges → implémentation → verts → commit.

### Task 7 : Services

`AppSettings` (chemin, styles personnalisés), `MedicalFolder` (@Observable, `categories`, `rescan()`, surveillance `DispatchSource.makeFileSystemObjectSource` sur la racine et chaque sous-dossier, `importFile(_:into:)`, `createCategory(_:)`), `PDFTextExtractor`, `NotificationScheduler`, `Seed`.
- [ ] Build OK, commit.

### Task 8 : App, onboarding, barre latérale, composants

`SuiviSanteApp` : si pas de dossier valide → `FolderPickerView` ; sinon ouverture du `ModelContainer` sur `<dossier>/.suivisante/SuiviSante.store` (alerte + quitter en cas d'échec). `ReliefIcon`, `Card`, `SidebarView` (sections et catégories), `ContentView`.
- [ ] Build OK, lancement manuel, commit.

### Task 9 : Documents
`CategoryView` (liste, recherche nom + texte PDF, glisser-déposer), `DocumentDetailView` (PDFView / Quick Look, Ouvrir, Afficher dans le Finder, métadonnées).
- [ ] Build OK, commit.

### Task 10 : Analyses
`LabsView` (bandeau « N nouveaux bilans », liste des bilans, marqueurs par catégorie), `LabImportView` (vérification, colonne Précédent, case historique), `MarkerChartView` (bande de référence, points rouges, points creux historiques), `LabComparisonView`, `LabManualEntryView`.
- [ ] Build OK, commit.

### Task 11 : Traitements, Mesures, Agenda, Praticiens, Tableau de bord
- [ ] Vues + formulaires, notifications, build OK, commit.

### Task 12 : Icône, scripts de distribution, README, GitHub
- [ ] `make-icon.swift` (cœur + croix), iconset, `install.sh`, `make-dmg.sh`, `LISEZ-MOI.txt`, README (avertissement non-dispositif médical, un seul Mac à la fois).
- [ ] `scripts/test.sh` vert, `scripts/install.sh`, essai réel sur le dossier MEDICAL (import des 2 bilans).
- [ ] Vérifier qu'aucune donnée personnelle n'est dans le dépôt (`git grep` sur nom, NISS, adresse).
- [ ] `gh repo create glecomte62/SuiviSante --public`, push, release v1.0 avec le .dmg.
