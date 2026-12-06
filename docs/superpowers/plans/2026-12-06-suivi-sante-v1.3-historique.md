# SuiviSanté 1.3 — Historique médical par analyse des documents — Plan d'implémentation

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal :** lire tous les documents du dossier MEDICAL (OCR si besoin), les comprendre avec l'IA d'Apple
en local, et proposer — après validation — une chronologie de santé, des praticiens, traitements,
rappels et rendez-vous.

**Architecture :** chaîne `DocumentReader` (texte / OCR Vision) → `DocumentAnalyzer` (règles fixes
toujours + modèle Apple FoundationModels si disponible, fusionnés) → `ProposalMatcher` (pur, compare à
la base) → `DocumentAnalysis` (file « À vérifier » en SwiftData) → `ProposalApplier` (crée les objets).
`AnalysisQueue` orchestre en arrière-plan. Deux vues : Historique médical, À vérifier.

**Tech stack :** Swift 5 (mode de langage 5), SwiftUI, SwiftData, PDFKit, Vision
(`RecognizeTextRequest`), FoundationModels (`LanguageModelSession`, `@Generable`), XCTest, XcodeGen.
macOS 27, Xcode 27.2.

Spec : `docs/superpowers/specs/2026-12-06-suivi-sante-v1.3-historique-design.md`.

**Ajustements de la spec issus des prototypes (06/12) :**
- le modèle d'Apple a raté le nom du médecin sur un courrier d'essai → les **règles fixes tournent
  toujours** et complètent les champs vides du modèle (`ExtractionMerger.combine`) ;
- fenêtre du modèle : 8 192 jetons → morceaux de **6 000 caractères** maximum ;
- `HealthEvent.year` est **optionnel** (événement « date à compléter », allergies sans date) ;
- précise date sans heure → `Appointment` à 9 h (modifiable) ; délai → `Reminder` ;
- Réglages (fenêtre Préférences) : interrupteur « Analyser les nouveaux documents » et état du modèle ;
  le bouton « Analyser tout le dossier » est dans la vue À vérifier (la fenêtre Réglages n'a pas accès
  au dossier ni à la base).

## Règles permanentes

- **Dépôt GitHub public** : aucune donnée réelle (noms, dates, extraits) dans le code, les tests, les
  commits. Fixtures **fictives** générées par les tests. Avant chaque commit :
  `git diff --cached | grep -iE "<noms réels connus>"` ne doit rien renvoyer ; avant le push, `git grep`.
- Tests : `scripts/test.sh` (régénère le projet XcodeGen, lance tous les tests ; affiche `TESTS OK`).
  Un seul fichier : `scripts/test.sh -only-testing:SuiviSanteTests/PartialDateTests`.
- Nouveaux fichiers Swift : rien à déclarer, XcodeGen inclut tout `SuiviSante/` et `SuiviSanteTests/`.
- Essais réels : **copie** du dossier MEDICAL uniquement.
- Commits avec l'adresse noreply déjà configurée, message en français, terminé par
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Fichiers

| Fichier | Rôle |
|---|---|
| `SuiviSante/Logic/PartialDate.swift` (créer) | date à précision jour/mois/année, analyse de texte et de nom de fichier |
| `SuiviSante/Logic/Extraction.swift` (créer) | types extraits (`ExtractedDocument`…), `HealthEventKind`, `DocumentKind` |
| `SuiviSante/Logic/RuleBasedAnalyzer.swift` (créer) | extraction par règles fixes |
| `SuiviSante/Logic/TextChunker.swift` (créer) | découpage du texte en morceaux |
| `SuiviSante/Logic/ExtractionMerger.swift` (créer) | fusion des morceaux, fusion modèle + règles |
| `SuiviSante/Logic/Proposal.swift` (créer) | propositions éditables (`Proposal`, brouillons) |
| `SuiviSante/Logic/ProposalMatcher.swift` (créer) | rapprochement avec la base → propositions |
| `SuiviSante/Logic/ProposalApplier.swift` (créer) | validation → objets SwiftData |
| `SuiviSante/Models/Models.swift` (modifier) | `HealthEvent`, `DocumentAnalysis`, `SchemaModels.all` |
| `SuiviSante/Services/DocumentReader.swift` (créer) | texte PDF / OCR / docx |
| `SuiviSante/Services/AppleModelAnalyzer.swift` (créer) | appel FoundationModels |
| `SuiviSante/Services/DocumentAnalyzer.swift` (créer) | règles + modèle, découpage |
| `SuiviSante/Services/AnalysisQueue.swift` (créer) | file d'analyse en arrière-plan |
| `SuiviSante/AppSettings.swift` (modifier) | réglage `autoAnalyzeNewDocuments` |
| `SuiviSante/Views/History/HistoryView.swift` (créer) | frise + allergies + filtres |
| `SuiviSante/Views/History/HealthEventEditor.swift` (créer) | saisie/édition d'un événement |
| `SuiviSante/Views/Review/ReviewView.swift` (créer) | file À vérifier |
| `SuiviSante/Views/Review/ProposalEditors.swift` (créer) | lignes éditables des propositions |
| `SuiviSante/Views/Review/AnalysisSettingsPanel.swift` (créer) | onglet de Réglages |
| `SuiviSante/Views/MainView.swift` (modifier) | entrées de barre latérale, file d'analyse |
| `SuiviSante/SuiviSanteApp.swift` (modifier) | onglets de Réglages |
| `SuiviSante/Views/Dashboard/DashboardView.swift` (modifier) | carte Historique |
| `SuiviSante/Views/Practitioners/PractitionersView.swift` (modifier) | section Événements |
| `SuiviSante/Views/Documents/CategoryView.swift` (modifier) | menu « Réanalyser » |
| `SuiviSanteTests/*Tests.swift` (créer) | un fichier de test par unité logique |

---

### Task 1 : `PartialDate`

**Files :**
- Create : `SuiviSante/Logic/PartialDate.swift`
- Test : `SuiviSanteTests/PartialDateTests.swift`

- [ ] **Step 1 : écrire le test qui échoue**

```swift
import XCTest
@testable import SuiviSante

final class PartialDateTests: XCTestCase {
    func testPrecisionAndDisplay() {
        XCTAssertEqual(PartialDate(year: 2005)!.display, "2005")
        XCTAssertEqual(PartialDate(year: 2019, month: 3)!.display, "mars 2019")
        XCTAssertEqual(PartialDate(year: 2019, month: 3, day: 12)!.display, "12 mars 2019")
        XCTAssertEqual(PartialDate(year: 2019, month: 3, day: 12)!.precision, .day)
        XCTAssertNil(PartialDate(year: 1700))
        XCTAssertNil(PartialDate(year: 2019, month: 13))
        XCTAssertNil(PartialDate(year: 2019, month: 2, day: 30))
    }

    func testDayWithoutMonthIsDropped() {
        XCTAssertEqual(PartialDate(year: 2019, month: nil, day: 4)!.precision, .year)
    }

    func testOrderingAndMatching() {
        let y = PartialDate(year: 2019)!, m = PartialDate(year: 2019, month: 3)!, d = PartialDate(year: 2019, month: 3, day: 12)!
        XCTAssertTrue(PartialDate(year: 2005)! < y)
        XCTAssertTrue(y.matches(d))
        XCTAssertTrue(m.matches(d))
        XCTAssertFalse(PartialDate(year: 2019, month: 4)!.matches(d))
    }

    func testParseText() {
        let text = "Liège, le 12/03/2019. Antécédents : appendicectomie en 2005, fracture en mars 2011, revu le 1er février 2020."
        XCTAssertEqual(PartialDate.all(in: text), [
            PartialDate(year: 2019, month: 3, day: 12)!, PartialDate(year: 2005)!,
            PartialDate(year: 2011, month: 3)!, PartialDate(year: 2020, month: 2, day: 1)!,
        ])
        XCTAssertEqual(PartialDate.first(in: "Bruxelles, 4 août 2023"), PartialDate(year: 2023, month: 8, day: 4))
        XCTAssertNil(PartialDate.first(in: "Aucune date ici, code 12345."))
    }

    func testFromFileName() {
        XCTAssertEqual(PartialDate.fromFileName("CR 2021-06-15 consultation.pdf"), PartialDate(year: 2021, month: 6, day: 15))
        XCTAssertEqual(PartialDate.fromFileName("scan_15-06-2021.pdf"), PartialDate(year: 2021, month: 6, day: 15))
        XCTAssertEqual(PartialDate.fromFileName("IMG20210615.jpg"), PartialDate(year: 2021, month: 6, day: 15))
        XCTAssertNil(PartialDate.fromFileName("ordonnance.pdf"))
    }

    func testDateConversion() {
        let d = PartialDate(year: 2019, month: 3, day: 12)!
        XCTAssertEqual(PartialDate(date: d.sortDate), d)
        XCTAssertNotNil(d.exactDate)
        XCTAssertNil(PartialDate(year: 2019)!.exactDate)
    }
}
```

- [ ] **Step 2 : lancer, vérifier l'échec**

Run : `scripts/test.sh -only-testing:SuiviSanteTests/PartialDateTests`
Attendu : échec de compilation, `cannot find 'PartialDate' in scope`.

- [ ] **Step 3 : implémenter**

```swift
import Foundation

/// Date à précision variable : « 2005 », « mars 2019 », « 12 mars 2019 ». Jamais complétée artificiellement.
struct PartialDate: Codable, Hashable, Comparable, Sendable {
    enum Precision: Int, Codable, Sendable { case year, month, day }

    let year: Int
    let month: Int?
    let day: Int?

    init?(year: Int, month: Int? = nil, day: Int? = nil) {
        guard (1900...2100).contains(year) else { return nil }
        if let month, !(1...12).contains(month) { return nil }
        let keptDay = month == nil ? nil : day
        if let d = keptDay, let m = month {
            var c = DateComponents(year: year, month: m, day: d)
            c.calendar = Self.calendar
            guard c.isValidDate else { return nil }
        }
        self.year = year
        self.month = month
        self.day = keptDay
    }

    init(date: Date) {
        let c = Self.calendar.dateComponents([.year, .month, .day], from: date)
        self.year = c.year!
        self.month = c.month
        self.day = c.day
    }

    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }()

    var precision: Precision { day != nil ? .day : (month != nil ? .month : .year) }

    /// Date de tri : parties manquantes au premier jour.
    var sortDate: Date { Self.calendar.date(from: DateComponents(year: year, month: month ?? 1, day: day ?? 1))! }

    /// Date exacte, seulement si la précision est le jour.
    var exactDate: Date? { precision == .day ? sortDate : nil }

    static func < (a: PartialDate, b: PartialDate) -> Bool {
        (a.year, a.month ?? 0, a.day ?? 0) < (b.year, b.month ?? 0, b.day ?? 0)
    }

    /// Égalité à la précision la plus faible des deux.
    func matches(_ o: PartialDate) -> Bool {
        guard year == o.year else { return false }
        guard let m1 = month, let m2 = o.month else { return true }
        guard m1 == m2 else { return false }
        guard let d1 = day, let d2 = o.day else { return true }
        return d1 == d2
    }

    static let monthNames = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août",
                             "septembre", "octobre", "novembre", "décembre"]

    var display: String {
        switch precision {
        case .year: "\(year)"
        case .month: "\(Self.monthNames[month! - 1]) \(year)"
        case .day: "\(day!) \(Self.monthNames[month! - 1]) \(year)"
        }
    }

    // MARK: - Analyse de texte

    private static let foldedMonths = monthNames.map { $0.folding(options: .diacriticInsensitive, locale: nil) }
    private static let monthAlternation = foldedMonths.joined(separator: "|")
    private static let patterns: [(NSRegularExpression, Precision)] = [
        (try! NSRegularExpression(pattern: #"(?<!\d)(\d{1,2})[/.-](\d{1,2})[/.-](\d{4})(?!\d)"#), .day),
        (try! NSRegularExpression(pattern: #"\b(\d{1,2}|1er)\s+(\#(monthAlternation))\s+(\d{4})\b"#), .day),
        (try! NSRegularExpression(pattern: #"\b(\#(monthAlternation))\s+(\d{4})\b"#), .month),
        (try! NSRegularExpression(pattern: #"\ben\s+(\d{4})\b"#), .year),
    ]

    /// Toutes les dates du texte, dans l'ordre d'apparition (sans chevauchement).
    static func all(in text: String) -> [PartialDate] {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
        let ns = folded as NSString
        var found: [(NSRange, PartialDate)] = []
        for (regex, kind) in patterns {
            for m in regex.matches(in: folded, range: NSRange(location: 0, length: ns.length)) {
                guard !found.contains(where: { NSIntersectionRange($0.0, m.range).length > 0 }) else { continue }
                let g = { (i: Int) in ns.substring(with: m.range(at: i)) }
                let date: PartialDate?
                switch (kind, m.numberOfRanges) {
                case (.day, 4) where Int(g(2)) != nil:
                    date = PartialDate(year: Int(g(3))!, month: Int(g(2)), day: Int(g(1)))
                case (.day, 4):
                    let day = g(1) == "1er" ? 1 : Int(g(1))
                    date = PartialDate(year: Int(g(3))!, month: foldedMonths.firstIndex(of: g(2)).map { $0 + 1 }, day: day)
                case (.month, _):
                    date = PartialDate(year: Int(g(2))!, month: foldedMonths.firstIndex(of: g(1)).map { $0 + 1 })
                default:
                    date = PartialDate(year: Int(g(1))!)
                }
                if let date { found.append((m.range, date)) }
            }
        }
        return found.sorted { $0.0.location < $1.0.location }.map(\.1)
    }

    static func first(in text: String) -> PartialDate? { all(in: text).first }

    private static let filePatterns: [(NSRegularExpression, (Int, Int, Int))] = [
        (try! NSRegularExpression(pattern: #"(?<!\d)(\d{4})[-_. ](\d{2})[-_. ](\d{2})(?!\d)"#), (1, 2, 3)),
        (try! NSRegularExpression(pattern: #"(?<!\d)(\d{2})[-_. ](\d{2})[-_. ](\d{4})(?!\d)"#), (3, 2, 1)),
        (try! NSRegularExpression(pattern: #"(?<!\d)(\d{4})(\d{2})(\d{2})(?!\d)"#), (1, 2, 3)),
    ]

    /// Date écrite dans un nom de fichier (aaaa-mm-jj, jj-mm-aaaa, aaaammjj).
    static func fromFileName(_ name: String) -> PartialDate? {
        let ns = name as NSString
        for (regex, (y, m, d)) in filePatterns {
            for match in regex.matches(in: name, range: NSRange(location: 0, length: ns.length)) {
                let v = { (i: Int) in Int(ns.substring(with: match.range(at: i)))! }
                if let date = PartialDate(year: v(y), month: v(m), day: v(d)) { return date }
            }
        }
        return nil
    }
}
```

- [ ] **Step 4 : lancer, vérifier le succès**

Run : `scripts/test.sh -only-testing:SuiviSanteTests/PartialDateTests` — attendu : `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add SuiviSante/Logic/PartialDate.swift SuiviSanteTests/PartialDateTests.swift
git commit -m "Dates partielles (jour, mois, année) : analyse de texte et de nom de fichier"
```

---

### Task 2 : types extraits

**Files :**
- Create : `SuiviSante/Logic/Extraction.swift`
- Test : `SuiviSanteTests/ExtractionTypesTests.swift`

- [ ] **Step 1 : test**

```swift
import XCTest
@testable import SuiviSante

final class ExtractionTypesTests: XCTestCase {
    func testKindLabelsRoundTrip() {
        for k in HealthEventKind.allCases { XCTAssertEqual(HealthEventKind(label: k.label), k) }
        for k in DocumentKind.allCases { XCTAssertEqual(DocumentKind(label: k.label), k) }
        XCTAssertEqual(HealthEventKind(label: "Opération"), .surgery)
        XCTAssertEqual(HealthEventKind(label: "inconnu"), .other)
    }

    func testDocumentKindGivesEventKind() {
        XCTAssertEqual(DocumentKind.surgeryReport.eventKind, .surgery)
        XCTAssertEqual(DocumentKind.prescription.eventKind, .consultation)
        XCTAssertEqual(DocumentKind.emergency.eventKind, .emergency)
    }

    func testCodable() throws {
        var doc = ExtractedDocument()
        doc.kind = .letter
        doc.date = PartialDate(year: 2024, month: 3)
        doc.author = ExtractedPractitioner(name: "Jeanne Fictive", specialty: "Cardiologue")
        doc.events = [ExtractedEvent(kind: .surgery, date: PartialDate(year: 2005), title: "Appendicectomie")]
        let back = try JSONDecoder().decode(ExtractedDocument.self, from: JSONEncoder().encode(doc))
        XCTAssertEqual(back, doc)
    }
}
```

- [ ] **Step 2 : lancer** — `scripts/test.sh -only-testing:SuiviSanteTests/ExtractionTypesTests`, attendu : échec de compilation.

- [ ] **Step 3 : implémenter**

```swift
import Foundation

enum HealthEventKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case surgery, hospitalization, consultation, exam, diagnosis, allergy, emergency, vaccination, other
    var id: String { rawValue }

    var label: String {
        switch self {
        case .surgery: "Opération"
        case .hospitalization: "Hospitalisation"
        case .consultation: "Consultation"
        case .exam: "Examen"
        case .diagnosis: "Diagnostic"
        case .allergy: "Allergie"
        case .emergency: "Urgences"
        case .vaccination: "Vaccination"
        case .other: "Autre"
        }
    }

    var symbol: String {
        switch self {
        case .surgery: "bandage.fill"
        case .hospitalization: "bed.double.fill"
        case .consultation: "stethoscope"
        case .exam: "waveform.path.ecg"
        case .diagnosis: "list.clipboard.fill"
        case .allergy: "allergens.fill"
        case .emergency: "cross.case.fill"
        case .vaccination: "syringe.fill"
        case .other: "doc.text.fill"
        }
    }

    /// Nom de couleur de la palette (`Color.named`).
    var colorName: String {
        switch self {
        case .surgery: "red"
        case .hospitalization: "orange"
        case .consultation: "blue"
        case .exam: "teal"
        case .diagnosis: "purple"
        case .allergy: "yellow"
        case .emergency: "pink"
        case .vaccination: "green"
        case .other: "gray"
        }
    }

    init(label: String) {
        let k = TextNormalizer.key(label)
        self = Self.allCases.first { TextNormalizer.key($0.label) == k } ?? .other
    }
}

enum DocumentKind: String, Codable, CaseIterable, Sendable {
    case surgeryReport, consultationReport, letter, prescription, examResult, hospitalization, emergency,
         certificate, invoice, other

    var label: String {
        switch self {
        case .surgeryReport: "Compte-rendu opératoire"
        case .consultationReport: "Compte-rendu de consultation"
        case .letter: "Courrier"
        case .prescription: "Ordonnance"
        case .examResult: "Résultat d'examen"
        case .hospitalization: "Hospitalisation"
        case .emergency: "Urgences"
        case .certificate: "Certificat"
        case .invoice: "Facture"
        case .other: "Autre"
        }
    }

    var eventKind: HealthEventKind {
        switch self {
        case .surgeryReport: .surgery
        case .consultationReport, .letter, .prescription, .certificate, .invoice: .consultation
        case .examResult: .exam
        case .hospitalization: .hospitalization
        case .emergency: .emergency
        case .other: .other
        }
    }

    init(label: String) {
        let k = TextNormalizer.key(label)
        self = Self.allCases.first { TextNormalizer.key($0.label) == k } ?? .other
    }
}

struct ExtractedPractitioner: Codable, Hashable, Sendable {
    var name: String
    var specialty: String = ""
    var address: String = ""
    var phone: String = ""
    var email: String = ""
}

struct ExtractedEvent: Codable, Hashable, Sendable {
    var kind: HealthEventKind
    var date: PartialDate?
    var title: String
    var detail: String = ""
}

struct ExtractedMedication: Codable, Hashable, Sendable {
    var name: String
    var dosage: String = ""
    var posology: String = ""
    var duration: String = ""
}

struct ExtractedFollowUp: Codable, Hashable, Sendable {
    var reason: String
    var date: PartialDate?
    var afterDays: Int?
}

/// Ce qu'on a compris d'un document (règles et/ou modèle d'Apple).
struct ExtractedDocument: Codable, Hashable, Sendable {
    var kind: DocumentKind = .other
    var date: PartialDate?
    var author: ExtractedPractitioner?
    var otherPractitioners: [ExtractedPractitioner] = []
    var events: [ExtractedEvent] = []
    var allergies: [String] = []
    var medications: [ExtractedMedication] = []
    var followUps: [ExtractedFollowUp] = []
    var summary: String = ""
}
```

- [ ] **Step 4 : lancer** — attendu `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add SuiviSante/Logic/Extraction.swift SuiviSanteTests/ExtractionTypesTests.swift
git commit -m "Types de l'extraction : événements, documents, praticiens, médicaments, suivis"
```

---

### Task 3 : `RuleBasedAnalyzer`

**Files :**
- Create : `SuiviSante/Logic/RuleBasedAnalyzer.swift`
- Test : `SuiviSanteTests/RuleBasedAnalyzerTests.swift`

- [ ] **Step 1 : test (documents fictifs)**

```swift
import XCTest
@testable import SuiviSante

final class RuleBasedAnalyzerTests: XCTestCase {
    func testSurgeryReport() {
        let text = """
        Clinique Imaginaire — Service de chirurgie
        Docteur Paul Exemple, chirurgien
        Tél. : 04 123 45 67 — p.exemple@example.org
        COMPTE RENDU OPÉRATOIRE
        Liège, le 12/03/2019
        Intervention : cholécystectomie par cœlioscopie.
        """
        let doc = RuleBasedAnalyzer.analyze(text: text, fileName: "cr.pdf", category: "ORTHOPEDIE")
        XCTAssertEqual(doc.kind, .surgeryReport)
        XCTAssertEqual(doc.date, PartialDate(year: 2019, month: 3, day: 12))
        XCTAssertEqual(doc.author?.name, "Paul Exemple")
        XCTAssertEqual(doc.author?.phone, "04 123 45 67")
        XCTAssertEqual(doc.author?.email, "p.exemple@example.org")
        XCTAssertEqual(doc.events.count, 1)
        XCTAssertEqual(doc.events.first?.kind, .surgery)
        XCTAssertEqual(doc.events.first?.date, doc.date)
    }

    func testPrescriptionUsesCategorySpecialtyAndFileDate() {
        let text = "Dr. Anne Modèle\nORDONNANCE\nParacétamol 1 g, 3 fois par jour."
        let doc = RuleBasedAnalyzer.analyze(text: text, fileName: "ordo 2022-01-05.pdf", category: "DERMATOLOGUE")
        XCTAssertEqual(doc.kind, .prescription)
        XCTAssertEqual(doc.author?.name, "Anne Modèle")
        XCTAssertEqual(doc.author?.specialty, "Dermatologue")
        XCTAssertEqual(doc.date, PartialDate(year: 2022, month: 1, day: 5))
    }

    func testCategoryHints() {
        XCTAssertEqual(RuleBasedAnalyzer.analyze(text: "Passage le 01/02/2020", fileName: "x.pdf", category: "URGENCES").kind, .emergency)
        let vac = RuleBasedAnalyzer.analyze(text: "Certificat le 01/02/2020", fileName: "x.pdf", category: "VACCINATIONS")
        XCTAssertEqual(vac.events.first?.kind, .vaccination)
    }

    func testNoDateNoAuthor() {
        let doc = RuleBasedAnalyzer.analyze(text: "Texte sans information.", fileName: "note.pdf", category: "DIVERS")
        XCTAssertNil(doc.date)
        XCTAssertNil(doc.author)
        XCTAssertEqual(doc.events.first?.kind, .other)
        XCTAssertNil(doc.events.first?.date)
    }
}
```

- [ ] **Step 2 : lancer** — `scripts/test.sh -only-testing:SuiviSanteTests/RuleBasedAnalyzerTests`, échec attendu.

- [ ] **Step 3 : implémenter**

```swift
import Foundation

/// Extraction de secours, sans IA : type par mots-clés, date, auteur « Dr … », coordonnées.
/// Toujours exécutée ; complète ce que le modèle d'Apple n'a pas trouvé.
enum RuleBasedAnalyzer {
    private static let kindKeywords: [(DocumentKind, [String])] = [
        (.surgeryReport, ["compte rendu operatoire", "protocole operatoire", "rapport operatoire"]),
        (.hospitalization, ["lettre de sortie", "sortie d hospitalisation", "hospitalisation"]),
        (.emergency, ["service des urgences", "urgences"]),
        (.prescription, ["ordonnance", "prescription"]),
        (.certificate, ["certificat"]),
        (.invoice, ["facture", "note d honoraires", "attestation de soins"]),
        (.examResult, ["radiographie", "echographie", "irm", "scanner", "resultat", "protocole d examen"]),
        (.letter, ["cher confrere", "chere consoeur", "chere collegue", "cher collegue"]),
        (.consultationReport, ["consultation"]),
    ]

    private static let categoryKinds: [(String, DocumentKind)] = [
        ("urgence", .emergency), ("prise de sang", .examResult), ("demande examen", .examResult),
        ("pharmacie", .prescription), ("vaccin", .certificate),
    ]

    /// Spécialité déduite du nom de catégorie (clé normalisée contenue dans le nom).
    static let categorySpecialties: [(String, String)] = [
        ("generaliste", "Médecin généraliste"), ("dentiste", "Dentiste"), ("dermato", "Dermatologue"),
        ("orl", "ORL"), ("ortho", "Orthopédiste"), ("psychiatre", "Psychiatre"), ("psycholog", "Psychologue"),
        ("cardio", "Cardiologue"), ("ophtalmo", "Ophtalmologue"), ("lunette", "Ophtalmologue"),
        ("kine", "Kinésithérapeute"), ("gyneco", "Gynécologue"), ("pediatre", "Pédiatre"),
    ]

    private static let specialtyWords: [(String, String)] = [
        ("chirurgien", "Chirurgien"), ("cardiologue", "Cardiologue"), ("dermatologue", "Dermatologue"),
        ("generaliste", "Médecin généraliste"), ("radiologue", "Radiologue"), ("ophtalmologue", "Ophtalmologue"),
        ("psychiatre", "Psychiatre"), ("orthopediste", "Orthopédiste"), ("gastro enterologue", "Gastro-entérologue"),
        ("neurologue", "Neurologue"), ("pneumologue", "Pneumologue"), ("urologue", "Urologue"),
    ]

    private static let authorRegex = try! NSRegularExpression(
        pattern: #"(?:\bDr\.?|\bDocteur|\bProf\.?|\bProfesseur)\s+((?:[A-ZÀ-Ý][\p{L}'’-]+)(?:[ \t]+[A-ZÀ-Ý][\p{L}'’-]+){0,2})"#)
    private static let phoneRegex = try! NSRegularExpression(pattern: #"(?:\+32|\+33|0)\d(?:[ ./]?\d{2,3}){3,4}"#)
    private static let emailRegex = try! NSRegularExpression(pattern: #"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}"#,
                                                             options: .caseInsensitive)

    static func analyze(text: String, fileName: String, category: String) -> ExtractedDocument {
        let key = TextNormalizer.key(text)
        let catKey = TextNormalizer.key(category)
        var doc = ExtractedDocument()
        doc.kind = kindKeywords.first { $0.1.contains { key.contains($0) } }?.0
            ?? categoryKinds.first { catKey.contains($0.0) }?.1
            ?? .other
        if let hint = categoryKinds.first(where: { catKey.contains($0.0) })?.1, hint == .emergency { doc.kind = .emergency }
        doc.date = PartialDate.first(in: text) ?? PartialDate.fromFileName(fileName)
        if let name = firstMatch(authorRegex, in: text, group: 1) {
            var p = ExtractedPractitioner(name: name)
            p.specialty = specialtyWords.first { key.contains($0.0) }?.1
                ?? categorySpecialties.first { catKey.contains($0.0) }?.1 ?? ""
            p.phone = firstMatch(phoneRegex, in: text, group: 0) ?? ""
            p.email = firstMatch(emailRegex, in: text, group: 0) ?? ""
            doc.author = p
        }
        let eventKind: HealthEventKind = catKey.contains("vaccin") ? .vaccination : doc.kind.eventKind
        let title = [eventKind.label, doc.author?.specialty ?? ""].filter { !$0.isEmpty }.joined(separator: " — ")
        doc.events = [ExtractedEvent(kind: eventKind, date: doc.date, title: title)]
        return doc
    }

    private static func firstMatch(_ regex: NSRegularExpression, in text: String, group: Int) -> String? {
        let ns = text as NSString
        guard let m = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return ns.substring(with: m.range(at: group)).trimmingCharacters(in: .whitespaces)
    }
}
```

Note : la catégorie URGENCES force le type « urgences » même si le texte contient un autre mot-clé
(ligne `if let hint …`).

- [ ] **Step 4 : lancer** — attendu `TESTS OK`. Si la regex téléphone capture trop ou pas assez sur
  « 04 123 45 67 », ajuster la regex (pas le test).

- [ ] **Step 5 : commit**

```bash
git add SuiviSante/Logic/RuleBasedAnalyzer.swift SuiviSanteTests/RuleBasedAnalyzerTests.swift
git commit -m "Analyse par règles fixes : type, date, médecin, coordonnées"
```

---

### Task 4 : `TextChunker` et `ExtractionMerger`

**Files :**
- Create : `SuiviSante/Logic/TextChunker.swift`, `SuiviSante/Logic/ExtractionMerger.swift`
- Test : `SuiviSanteTests/ExtractionMergerTests.swift`

- [ ] **Step 1 : test**

```swift
import XCTest
@testable import SuiviSante

final class ExtractionMergerTests: XCTestCase {
    func testChunker() {
        let para = String(repeating: "a", count: 400)
        let text = Array(repeating: para, count: 10).joined(separator: "\n\n")
        let chunks = TextChunker.chunks(text, maxCharacters: 1000)
        XCTAssertTrue(chunks.allSatisfy { $0.count <= 1000 })
        XCTAssertEqual(chunks.joined().filter { $0 == "a" }.count, 4000)
        XCTAssertEqual(TextChunker.chunks(String(repeating: "b", count: 2500), maxCharacters: 1000).count, 3)
        XCTAssertEqual(TextChunker.chunks("   ", maxCharacters: 1000), [])
    }

    func testMergeChunks() {
        var a = ExtractedDocument()
        a.kind = .letter
        a.date = PartialDate(year: 2024, month: 3, day: 1)
        a.author = ExtractedPractitioner(name: "Jeanne Fictive")
        a.events = [ExtractedEvent(kind: .surgery, date: PartialDate(year: 2005), title: "Appendicectomie")]
        a.allergies = ["Pénicilline"]
        a.summary = "Courrier de suivi."
        var b = ExtractedDocument()
        b.events = [ExtractedEvent(kind: .surgery, date: PartialDate(year: 2005), title: "appendicectomie"),
                    ExtractedEvent(kind: .diagnosis, date: nil, title: "Hypertension")]
        b.allergies = ["penicilline", "Latex"]
        b.medications = [ExtractedMedication(name: "Amlor 5 mg")]
        let m = ExtractionMerger.mergeChunks([a, b])
        XCTAssertEqual(m.kind, .letter)
        XCTAssertEqual(m.author?.name, "Jeanne Fictive")
        XCTAssertEqual(m.events.map(\.title), ["Appendicectomie", "Hypertension"])
        XCTAssertEqual(m.allergies, ["Pénicilline", "Latex"])
        XCTAssertEqual(m.medications.count, 1)
        XCTAssertEqual(m.summary, "Courrier de suivi.")
    }

    func testCombineModelWithRules() {
        var model = ExtractedDocument()
        model.events = [ExtractedEvent(kind: .surgery, date: PartialDate(year: 2005), title: "Appendicectomie")]
        model.summary = "Résumé."
        var rules = ExtractedDocument()
        rules.kind = .letter
        rules.date = PartialDate(year: 2024, month: 3, day: 1)
        rules.author = ExtractedPractitioner(name: "Jean Fictif", phone: "04 000 00 00")
        rules.events = [ExtractedEvent(kind: .consultation, date: rules.date, title: "Consultation")]
        let c = ExtractionMerger.combine(model: model, rules: rules)
        XCTAssertEqual(c.kind, .letter)
        XCTAssertEqual(c.date, rules.date)
        XCTAssertEqual(c.author?.name, "Jean Fictif")
        XCTAssertEqual(c.summary, "Résumé.")
        // L'événement du document (règles) est ajouté car le modèle n'en a pas pour cette date.
        XCTAssertEqual(Set(c.events.map(\.kind)), [.surgery, .consultation])
    }

    func testCombineFillsEmptyAuthorFields() {
        var model = ExtractedDocument()
        model.author = ExtractedPractitioner(name: "Dr Jean Fictif", specialty: "Cardiologue")
        var rules = ExtractedDocument()
        rules.author = ExtractedPractitioner(name: "Jean Fictif", phone: "04 000 00 00")
        let c = ExtractionMerger.combine(model: model, rules: rules)
        XCTAssertEqual(c.author?.specialty, "Cardiologue")
        XCTAssertEqual(c.author?.phone, "04 000 00 00")
    }
}
```

- [ ] **Step 2 : lancer** — `scripts/test.sh -only-testing:SuiviSanteTests/ExtractionMergerTests`, échec attendu.

- [ ] **Step 3 : implémenter `TextChunker.swift`**

```swift
import Foundation

/// Découpe un texte en morceaux (par paragraphes, puis coupe dure) pour la fenêtre du modèle.
enum TextChunker {
    static let defaultMax = 6_000

    static func chunks(_ text: String, maxCharacters: Int = defaultMax) -> [String] {
        let paragraphs = text.components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        var result: [String] = []
        var current = ""
        func flush() { if !current.isEmpty { result.append(current); current = "" } }
        for p in paragraphs {
            if p.count > maxCharacters {
                flush()
                var rest = Substring(p)
                while !rest.isEmpty {
                    result.append(String(rest.prefix(maxCharacters)))
                    rest = rest.dropFirst(maxCharacters)
                }
            } else if current.count + p.count + 2 > maxCharacters {
                flush()
                current = p
            } else {
                current = current.isEmpty ? p : current + "\n\n" + p
            }
        }
        flush()
        return result
    }
}
```

- [ ] **Step 4 : implémenter `ExtractionMerger.swift`**

```swift
import Foundation

enum ExtractionMerger {
    /// Clé de praticien : mots du nom sans titres, triés (ordre nom/prénom indifférent).
    static func practitionerKey(_ name: String) -> [String] {
        let titles: Set<String> = ["dr", "docteur", "prof", "professeur", "pr", "mme", "m", "mr", "madame", "monsieur"]
        return TextNormalizer.key(name).split(separator: " ").map(String.init).filter { !titles.contains($0) }.sorted()
    }

    static func samePractitioner(_ a: String, _ b: String) -> Bool {
        let ka = practitionerKey(a), kb = practitionerKey(b)
        return !ka.isEmpty && ka == kb
    }

    static func sameEvent(_ a: ExtractedEvent, _ b: ExtractedEvent) -> Bool {
        guard a.kind == b.kind else { return false }
        switch (a.date, b.date) {
        case let (x?, y?): guard x.matches(y) else { return false }
        case (nil, nil): break
        default: return false
        }
        let ta = TextNormalizer.key(a.title), tb = TextNormalizer.key(b.title)
        return ta == tb || ta.contains(tb) || tb.contains(ta)
    }

    private static func appendUnique<T>(_ items: [T], to list: inout [T], same: (T, T) -> Bool) {
        for i in items where !list.contains(where: { same($0, i) }) { list.append(i) }
    }

    /// Fusion des analyses de plusieurs morceaux d'un même document.
    static func mergeChunks(_ parts: [ExtractedDocument]) -> ExtractedDocument {
        var out = ExtractedDocument()
        for p in parts {
            if out.kind == .other { out.kind = p.kind }
            if out.date == nil { out.date = p.date }
            if out.author == nil { out.author = p.author }
            if out.summary.isEmpty { out.summary = p.summary }
            appendUnique(p.otherPractitioners, to: &out.otherPractitioners) { samePractitioner($0.name, $1.name) }
            appendUnique(p.events, to: &out.events, same: sameEvent)
            appendUnique(p.allergies, to: &out.allergies) { TextNormalizer.key($0) == TextNormalizer.key($1) }
            appendUnique(p.medications, to: &out.medications) { TextNormalizer.key($0.name) == TextNormalizer.key($1.name) }
            appendUnique(p.followUps, to: &out.followUps) { TextNormalizer.key($0.reason) == TextNormalizer.key($1.reason) }
        }
        return out
    }

    /// Résultat du modèle complété par les règles : champs vides remplis, événement du document ajouté
    /// si le modèle n'en a aucun du même type à la même date.
    static func combine(model: ExtractedDocument, rules: ExtractedDocument) -> ExtractedDocument {
        var out = model
        if out.kind == .other { out.kind = rules.kind }
        if out.date == nil { out.date = rules.date }
        switch (out.author, rules.author) {
        case (nil, let r?): out.author = r
        case (var m?, let r?) where samePractitioner(m.name, r.name):
            if m.specialty.isEmpty { m.specialty = r.specialty }
            if m.phone.isEmpty { m.phone = r.phone }
            if m.email.isEmpty { m.email = r.email }
            if m.address.isEmpty { m.address = r.address }
            m.name = r.name   // nom des règles : sans « Dr », tel qu'écrit
            out.author = m
        default: break
        }
        for e in rules.events where !out.events.contains(where: { $0.kind == e.kind && $0.date == e.date }) {
            out.events.append(e)
        }
        return out
    }
}
```

- [ ] **Step 5 : lancer** — attendu `TESTS OK`.

- [ ] **Step 6 : commit**

```bash
git add SuiviSante/Logic/TextChunker.swift SuiviSante/Logic/ExtractionMerger.swift SuiviSanteTests/ExtractionMergerTests.swift
git commit -m "Découpage du texte et fusion des extractions (morceaux, modèle + règles)"
```

---

### Task 5 : modèles `HealthEvent`, `DocumentAnalysis` et propositions

**Files :**
- Create : `SuiviSante/Logic/Proposal.swift`
- Modify : `SuiviSante/Models/Models.swift` (ajouter avant `enum SchemaModels`, et compléter `SchemaModels.all`)
- Test : `SuiviSanteTests/HealthEventModelTests.swift`

- [ ] **Step 1 : test**

```swift
import SwiftData
import XCTest
@testable import SuiviSante

@MainActor
final class HealthEventModelTests: XCTestCase {
    func testHealthEventDateAndKind() throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let e = HealthEvent(kind: .surgery, date: PartialDate(year: 2005), title: "Appendicectomie")
        container.mainContext.insert(e)
        XCTAssertEqual(e.kind, .surgery)
        XCTAssertEqual(e.partialDate, PartialDate(year: 2005))
        e.partialDate = PartialDate(year: 2019, month: 3, day: 12)
        XCTAssertEqual(e.day, 12)
        e.partialDate = nil
        XCTAssertNil(e.year)
    }

    func testAnalysisStoresProposals() throws {
        let a = DocumentAnalysis(relativePath: "X/doc.pdf", fingerprint: "1-2", engine: .apple)
        let draft = EventDraft(kind: .exam, date: PartialDate(year: 2020), title: "IRM", summary: "", practitionerRef: nil)
        a.proposals = [Proposal(item: .event(draft))]
        XCTAssertEqual(a.proposals.count, 1)
        XCTAssertEqual(a.state, .pending)
        guard case .event(let back) = a.proposals[0].item else { return XCTFail() }
        XCTAssertEqual(back.title, "IRM")
        var doc = ExtractedDocument(); doc.summary = "Résumé"
        a.extracted = doc
        XCTAssertEqual(a.extracted?.summary, "Résumé")
    }
}
```

- [ ] **Step 2 : lancer** — `scripts/test.sh -only-testing:SuiviSanteTests/HealthEventModelTests`, échec attendu.

- [ ] **Step 3 : créer `Proposal.swift`**

```swift
import Foundation
import SwiftData

/// Référence locale d'un praticien dans un lot de propositions (« author », « p1 »…).
typealias PractitionerRef = String

struct PractitionerDraft: Codable, Hashable {
    var ref: PractitionerRef
    /// Praticien existant à compléter ; nil = nouveau praticien.
    var existingID: PersistentIdentifier?
    var existingName: String?
    var name: String
    var specialty: String = ""
    var address: String = ""
    var phone: String = ""
    var email: String = ""
    var isNew: Bool { existingID == nil && existingName == nil }
}

struct EventDraft: Codable, Hashable {
    var kind: HealthEventKind
    var date: PartialDate?
    var title: String
    var summary: String
    var practitionerRef: PractitionerRef?
}

struct TreatmentDraft: Codable, Hashable {
    var name: String
    var dosage: String = ""
    var frequency: String = ""
    var start: Date
    var durationDays: Int?
    var medicineCode: String?
    var activeSubstances: String = ""
    var practitionerRef: PractitionerRef?
}

struct ReminderDraft: Codable, Hashable {
    var title: String
    var due: Date
    var practitionerRef: PractitionerRef?
}

struct AppointmentDraft: Codable, Hashable {
    var reason: String
    var date: Date
    var practitionerRef: PractitionerRef?
}

struct Proposal: Codable, Hashable, Identifiable {
    enum Item: Codable, Hashable {
        case event(EventDraft)
        case practitioner(PractitionerDraft)
        case treatment(TreatmentDraft)
        case reminder(ReminderDraft)
        case appointment(AppointmentDraft)
    }

    var id = UUID()
    var selected = true
    var item: Item
}
```

- [ ] **Step 4 : ajouter dans `Models.swift`, avant `enum SchemaModels`**

```swift
@Model
final class HealthEvent {
    var kindRaw: String = HealthEventKind.other.rawValue
    var year: Int?
    var month: Int?
    var day: Int?
    var title: String = ""
    var summary: String = ""
    var documentPath: String?
    /// « manual » ou « detected ».
    var origin: String = "manual"
    var practitioner: Practitioner?

    init(kind: HealthEventKind, date: PartialDate?, title: String) {
        self.kindRaw = kind.rawValue
        self.title = title
        self.partialDate = date
    }

    var kind: HealthEventKind {
        get { HealthEventKind(rawValue: kindRaw) ?? .other }
        set { kindRaw = newValue.rawValue }
    }

    var partialDate: PartialDate? {
        get { year.flatMap { PartialDate(year: $0, month: month, day: day) } }
        set { year = newValue?.year; month = newValue?.month; day = newValue?.day }
    }

    var isDetected: Bool { origin == "detected" }
}

enum AnalysisState: String, Codable { case pending, validated, ignored, failed }
enum AnalysisEngine: String, Codable { case apple, rules }

@Model
final class DocumentAnalysis {
    @Attribute(.unique) var relativePath: String
    var stateRaw: String = AnalysisState.pending.rawValue
    var analyzedAt: Date = Date()
    var engineRaw: String = AnalysisEngine.rules.rawValue
    var fingerprint: String = ""
    var failureReason: String = ""
    var usedOCR: Bool = false
    var proposalsData: Data = Data()
    var extractedData: Data = Data()

    init(relativePath: String, fingerprint: String, engine: AnalysisEngine) {
        self.relativePath = relativePath
        self.fingerprint = fingerprint
        self.engineRaw = engine.rawValue
    }

    var state: AnalysisState {
        get { AnalysisState(rawValue: stateRaw) ?? .pending }
        set { stateRaw = newValue.rawValue }
    }

    var engine: AnalysisEngine {
        get { AnalysisEngine(rawValue: engineRaw) ?? .rules }
        set { engineRaw = newValue.rawValue }
    }

    var proposals: [Proposal] {
        get { (try? JSONDecoder().decode([Proposal].self, from: proposalsData)) ?? [] }
        set { proposalsData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }

    var extracted: ExtractedDocument? {
        get { try? JSONDecoder().decode(ExtractedDocument.self, from: extractedData) }
        set { extractedData = newValue.flatMap { try? JSONEncoder().encode($0) } ?? Data() }
    }
}
```

et dans `SchemaModels.all`, ajouter `HealthEvent.self, DocumentAnalysis.self` en fin de liste.

- [ ] **Step 5 : lancer tous les tests** — `scripts/test.sh`, attendu `TESTS OK` (les tests existants
  doivent toujours passer : vérifie que l'ajout de modèles ne casse rien).

- [ ] **Step 6 : vérifier la migration** sur une **copie** du dossier MEDICAL :

```bash
cp -R "$HOME/Library/Mobile Documents/com~apple~CloudDocs/Documents/MEDICAL" /private/tmp/claude-501/s/159136054332/scratchpad/MEDICAL-copie
```

Lancer l'app Debug (`scripts/build.sh` puis ouvrir le .app produit) en choisissant la copie : l'app doit
s'ouvrir sans erreur « Impossible d'ouvrir les données » (migration légère : nouveaux modèles seulement).
L'app installée (vrai dossier) ne doit pas être ouverte en même temps. Remettre ensuite le dossier
médical réel dans l'app de tous les jours si le choix de dossier a été modifié (réglage partagé
`medicalFolderPath` : noter sa valeur avant avec `defaults read fr.glecomte.SuiviSante medicalFolderPath`
et la restaurer avec `defaults write …`).

- [ ] **Step 7 : commit**

```bash
git add SuiviSante/Logic/Proposal.swift SuiviSante/Models/Models.swift SuiviSanteTests/HealthEventModelTests.swift
git commit -m "Modèles : événements de santé, analyses de documents, propositions"
```

---

### Task 6 : `ProposalMatcher`

**Files :**
- Create : `SuiviSante/Logic/ProposalMatcher.swift`
- Test : `SuiviSanteTests/ProposalMatcherTests.swift`

- [ ] **Step 1 : test**

```swift
import XCTest
@testable import SuiviSante

final class ProposalMatcherTests: XCTestCase {
    private let now = PartialDate(year: 2026, month: 12, day: 6)!.sortDate

    private func doc() -> ExtractedDocument {
        var d = ExtractedDocument()
        d.kind = .letter
        d.date = PartialDate(year: 2024, month: 3, day: 1)
        d.author = ExtractedPractitioner(name: "Jeanne Fictive", specialty: "Cardiologue", phone: "04 000 00 00")
        d.events = [ExtractedEvent(kind: .consultation, date: d.date, title: "Consultation de cardiologie"),
                    ExtractedEvent(kind: .surgery, date: PartialDate(year: 2005), title: "Appendicectomie")]
        d.allergies = ["Pénicilline"]
        d.medications = [ExtractedMedication(name: "Médicament Fictif 5 mg", dosage: "5 mg", posology: "1 par jour", duration: "3 mois")]
        d.followUps = [ExtractedFollowUp(reason: "Contrôle", date: nil, afterDays: 180),
                       ExtractedFollowUp(reason: "Échographie", date: PartialDate(year: 2024, month: 4, day: 2), afterDays: nil)]
        d.summary = "Suivi cardiologique."
        return d
    }

    func testNewPractitionerAndAllProposals() {
        let p = ProposalMatcher.proposals(for: doc(), category: "GENERALISTE", existing: .init(), now: now)
        let practitioners = p.compactMap { if case .practitioner(let d) = $0.item { d } else { nil } }
        XCTAssertEqual(practitioners.count, 1)
        XCTAssertTrue(practitioners[0].isNew)
        XCTAssertEqual(practitioners[0].ref, "author")
        let events = p.compactMap { if case .event(let d) = $0.item { d } else { nil } }
        XCTAssertEqual(events.map(\.kind), [.consultation, .surgery, .allergy])
        XCTAssertEqual(events[0].summary, "Suivi cardiologique.")
        XCTAssertEqual(events[0].practitionerRef, "author")
        XCTAssertNil(events[1].practitionerRef, "un antécédent cité n'est pas attribué à l'auteur")
        let treatments = p.compactMap { if case .treatment(let d) = $0.item { d } else { nil } }
        XCTAssertEqual(treatments.first?.durationDays, 90)
        XCTAssertEqual(treatments.first?.start, PartialDate(year: 2024, month: 3, day: 1)!.sortDate)
        let reminders = p.compactMap { if case .reminder(let d) = $0.item { d } else { nil } }
        XCTAssertEqual(reminders.first?.due, Calendar.current.date(byAdding: .day, value: 180, to: PartialDate(year: 2024, month: 3, day: 1)!.sortDate))
        let appointments = p.compactMap { if case .appointment(let d) = $0.item { d } else { nil } }
        XCTAssertEqual(Calendar.current.component(.hour, from: appointments.first!.date), 9)
    }

    func testExistingPractitionerOnlyEmptyFields() {
        var ctx = ProposalMatcher.Existing()
        ctx.practitioners = [.init(id: nil, name: "Dr FICTIVE Jeanne", specialty: "Cardiologue", address: "", phone: "", email: "")]
        let p = ProposalMatcher.proposals(for: doc(), category: "X", existing: ctx, now: now)
        guard case .practitioner(let d) = p.first(where: { if case .practitioner = $0.item { true } else { false } })!.item
        else { return XCTFail() }
        XCTAssertEqual(d.existingName, "Dr FICTIVE Jeanne")
        XCTAssertEqual(d.phone, "04 000 00 00")
        XCTAssertEqual(d.specialty, "", "champ déjà rempli : pas de proposition")
    }

    func testExistingPractitionerNothingToComplete() {
        var ctx = ProposalMatcher.Existing()
        ctx.practitioners = [.init(id: nil, name: "Jeanne Fictive", specialty: "Cardiologue", address: "", phone: "04", email: "")]
        let p = ProposalMatcher.proposals(for: doc(), category: "X", existing: ctx, now: now)
        // La fiche existe : une proposition « praticien » est quand même produite (sans champ à compléter)
        // pour que les événements puissent y être reliés ; elle est non cochée.
        let d = p.first { if case .practitioner = $0.item { true } else { false } }!
        XCTAssertFalse(d.selected)
    }

    func testDuplicatesSkipped() {
        var ctx = ProposalMatcher.Existing()
        ctx.events = [.init(kind: .surgery, date: PartialDate(year: 2005, month: 6), title: "appendicectomie")]
        ctx.allergies = ["penicilline"]
        ctx.ongoingTreatments = ["medicament fictif 5 mg"]
        let p = ProposalMatcher.proposals(for: doc(), category: "X", existing: ctx, now: now)
        let events = p.compactMap { if case .event(let d) = $0.item { d } else { nil } }
        XCTAssertEqual(events.map(\.kind), [.consultation])
        XCTAssertFalse(p.contains { if case .treatment = $0.item { true } else { false } })
    }

    func testLabCategoryOnlyEventAndPractitioner() {
        let p = ProposalMatcher.proposals(for: doc(), category: "PRISE DE SANG", existing: .init(), now: now)
        XCTAssertFalse(p.contains { if case .treatment = $0.item { true } else if case .reminder = $0.item { true } else { false } })
        let events = p.compactMap { if case .event(let d) = $0.item { d } else { nil } }
        XCTAssertEqual(events.map(\.kind), [.exam])
    }

    func testDurationParsing() {
        XCTAssertEqual(ProposalMatcher.days(in: "10 jours"), 10)
        XCTAssertEqual(ProposalMatcher.days(in: "2 semaines"), 14)
        XCTAssertEqual(ProposalMatcher.days(in: "3 mois"), 90)
        XCTAssertNil(ProposalMatcher.days(in: "à vie"))
    }
}
```

- [ ] **Step 2 : lancer** — `scripts/test.sh -only-testing:SuiviSanteTests/ProposalMatcherTests`, échec attendu.

- [ ] **Step 3 : implémenter**

```swift
import Foundation
import SwiftData

/// Transforme une extraction en propositions, en tenant compte de ce qui existe déjà. Logique pure :
/// la base est passée sous forme d'instantanés (`Existing`).
enum ProposalMatcher {
    struct PractitionerSnapshot {
        var id: PersistentIdentifier?
        var name, specialty, address, phone, email: String
    }

    struct EventSnapshot {
        var kind: HealthEventKind
        var date: PartialDate?
        var title: String
    }

    struct Existing {
        var practitioners: [PractitionerSnapshot] = []
        var events: [EventSnapshot] = []
        var allergies: [String] = []
        var ongoingTreatments: [String] = []
        var catalog: MedicineCatalog?
    }

    static func proposals(for doc: ExtractedDocument, category: String, existing: Existing,
                          now: Date = Date()) -> [Proposal] {
        let catKey = TextNormalizer.key(category)
        let limited = CategoryStyle.isLabFolder(category) || catKey.contains("vaccin")
        let docDate = doc.date?.exactDate ?? doc.date?.sortDate ?? now
        var out: [Proposal] = []

        // Praticien auteur
        var authorRef: PractitionerRef?
        if let a = doc.author, !ExtractionMerger.practitionerKey(a.name).isEmpty {
            authorRef = "author"
            out.append(practitionerProposal(a, ref: "author", existing: existing.practitioners))
        }

        // Événements
        var events = doc.events
        if limited {
            let kind: HealthEventKind = catKey.contains("vaccin") ? .vaccination : .exam
            let title = catKey.contains("vaccin") ? "Vaccination" : "Prise de sang"
            events = [ExtractedEvent(kind: kind, date: doc.date, title: title)]
        }
        for e in events {
            guard !existing.events.contains(where: { matchesExisting(e, $0) }) else { continue }
            // Événement du document lui-même (même date) : résumé et auteur ; antécédent cité : ni l'un ni l'autre.
            let isDocumentEvent = limited || (doc.date != nil && e.date == doc.date)
            let draft = EventDraft(kind: e.kind, date: e.date, title: e.title,
                                   summary: isDocumentEvent ? doc.summary : e.detail,
                                   practitionerRef: isDocumentEvent ? authorRef : nil)
            out.append(Proposal(item: .event(draft)))
        }
        if limited { return out }

        // Allergies
        let knownAllergies = Set(existing.allergies.map(TextNormalizer.key))
        for a in doc.allergies where !knownAllergies.contains(TextNormalizer.key(a)) {
            out.append(Proposal(item: .event(EventDraft(kind: .allergy, date: nil, title: a, summary: "",
                                                        practitionerRef: nil))))
        }

        // Traitements
        let ongoing = Set(existing.ongoingTreatments.map(TextNormalizer.key))
        for m in doc.medications where !ongoing.contains(TextNormalizer.key(m.name)) {
            let entry = existing.catalog?.exactMatch(name: m.name) ?? existing.catalog?.search(m.name, limit: 1).first
            var t = TreatmentDraft(name: entry?.name ?? m.name, start: docDate)
            t.dosage = m.dosage.isEmpty ? (entry?.dosageText ?? "") : m.dosage
            t.frequency = m.posology
            t.durationDays = days(in: m.duration)
            t.medicineCode = entry?.code
            t.activeSubstances = entry?.substances.map(\.name).joined(separator: ", ") ?? ""
            t.practitionerRef = authorRef
            out.append(Proposal(item: .treatment(t)))
        }

        // Suivis
        for f in doc.followUps {
            if let exact = f.date?.exactDate {
                let at = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: exact) ?? exact
                out.append(Proposal(item: .appointment(AppointmentDraft(reason: f.reason, date: at, practitionerRef: authorRef))))
            } else if let n = f.afterDays, let due = Calendar.current.date(byAdding: .day, value: n, to: docDate) {
                out.append(Proposal(item: .reminder(ReminderDraft(title: f.reason, due: due, practitionerRef: authorRef))))
            } else if let d = f.date {
                out.append(Proposal(item: .reminder(ReminderDraft(title: f.reason, due: d.sortDate, practitionerRef: authorRef))))
            }
        }
        return out
    }

    private static func practitionerProposal(_ a: ExtractedPractitioner, ref: PractitionerRef,
                                             existing: [PractitionerSnapshot]) -> Proposal {
        guard let match = existing.first(where: { ExtractionMerger.samePractitioner($0.name, a.name) }) else {
            return Proposal(item: .practitioner(PractitionerDraft(ref: ref, name: a.name, specialty: a.specialty,
                                                                  address: a.address, phone: a.phone, email: a.email)))
        }
        let d = PractitionerDraft(ref: ref, existingID: match.id, existingName: match.name, name: match.name,
                                  specialty: match.specialty.isEmpty ? a.specialty : "",
                                  address: match.address.isEmpty ? a.address : "",
                                  phone: match.phone.isEmpty ? a.phone : "",
                                  email: match.email.isEmpty ? a.email : "")
        let hasNew = ![d.specialty, d.address, d.phone, d.email].allSatisfy(\.isEmpty)
        return Proposal(selected: hasNew, item: .practitioner(d))
    }

    private static func matchesExisting(_ e: ExtractedEvent, _ s: EventSnapshot) -> Bool {
        ExtractionMerger.sameEvent(e, ExtractedEvent(kind: s.kind, date: s.date, title: s.title))
    }

    private static let durationRegex = try! NSRegularExpression(pattern: #"(\d+)\s*(jours?|j\b|semaines?|sem\b|mois)"#)

    /// « 10 jours » → 10, « 2 semaines » → 14, « 3 mois » → 90.
    static func days(in text: String) -> Int? {
        let t = TextNormalizer.key(text)
        let ns = t as NSString
        guard let m = durationRegex.firstMatch(in: t, range: NSRange(location: 0, length: ns.length)),
              let n = Int(ns.substring(with: m.range(at: 1))) else { return nil }
        let unit = ns.substring(with: m.range(at: 2))
        if unit.hasPrefix("sem") { return n * 7 }
        if unit.hasPrefix("mois") { return n * 30 }
        return n
    }
}
```

`dosageText` est la propriété de `MedicineEntry` qui remplit déjà le dosage dans Traitements (v1.2).

- [ ] **Step 4 : lancer** — attendu `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add SuiviSante/Logic/ProposalMatcher.swift SuiviSanteTests/ProposalMatcherTests.swift
git commit -m "Rapprochement des extractions avec la base : praticiens, doublons, traitements, suivis"
```

---

### Task 7 : `ProposalApplier`

**Files :**
- Create : `SuiviSante/Logic/ProposalApplier.swift`
- Test : `SuiviSanteTests/ProposalApplierTests.swift`

- [ ] **Step 1 : test**

```swift
import SwiftData
import XCTest
@testable import SuiviSante

@MainActor
final class ProposalApplierTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }

    override func setUp() async throws {
        container = try ModelContainer(for: Schema(SchemaModels.all),
                                       configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    private func analysis(_ items: [Proposal.Item], selected: Bool = true) -> DocumentAnalysis {
        let a = DocumentAnalysis(relativePath: "GENERALISTE/doc.pdf", fingerprint: "1", engine: .apple)
        a.proposals = items.map { Proposal(selected: selected, item: $0) }
        var doc = ExtractedDocument(); doc.date = PartialDate(year: 2024, month: 3, day: 1)
        a.extracted = doc
        context.insert(a)
        return a
    }

    func testNewPractitionerReusedByAllItems() throws {
        let start = PartialDate(year: 2024, month: 3, day: 1)!.sortDate
        let a = analysis([
            .practitioner(PractitionerDraft(ref: "author", name: "Jeanne Fictive", specialty: "Cardiologue")),
            .event(EventDraft(kind: .consultation, date: PartialDate(year: 2024, month: 3, day: 1), title: "Consultation",
                              summary: "Résumé", practitionerRef: "author")),
            .treatment(TreatmentDraft(name: "Fictif 5 mg", start: start, durationDays: 30, practitionerRef: "author")),
            .reminder(ReminderDraft(title: "Contrôle", due: start, practitionerRef: "author")),
            .appointment(AppointmentDraft(reason: "Écho", date: start, practitionerRef: "author")),
        ])
        try ProposalApplier.apply(a, in: context)
        let ps = try context.fetch(FetchDescriptor<Practitioner>())
        XCTAssertEqual(ps.count, 1)
        let e = try context.fetch(FetchDescriptor<HealthEvent>()).first!
        XCTAssertEqual(e.practitioner, ps[0])
        XCTAssertEqual(e.documentPath, "GENERALISTE/doc.pdf")
        XCTAssertTrue(e.isDetected)
        let t = try context.fetch(FetchDescriptor<Treatment>()).first!
        XCTAssertEqual(t.prescriber, ps[0])
        XCTAssertEqual(t.end, Calendar.current.date(byAdding: .day, value: 30, to: start))
        XCTAssertEqual(t.documentPath, "GENERALISTE/doc.pdf")
        XCTAssertEqual(try context.fetch(FetchDescriptor<Reminder>()).first?.practitioner, ps[0])
        XCTAssertEqual(try context.fetch(FetchDescriptor<Appointment>()).first?.practitioner, ps[0])
        let info = try context.fetch(FetchDescriptor<DocumentInfo>()).first!
        XCTAssertEqual(info.practitioner, ps[0])
        XCTAssertEqual(info.date, start)
        XCTAssertEqual(a.state, .validated)
    }

    func testExistingPractitionerCompletedAndUnselectedSkipped() throws {
        let existing = Practitioner(name: "Jeanne Fictive", specialty: "Cardiologue")
        context.insert(existing)
        try context.save()
        let a = analysis([
            .practitioner(PractitionerDraft(ref: "author", existingID: existing.persistentModelID, existingName: existing.name,
                                            name: existing.name, phone: "04 000 00 00")),
        ])
        var props = a.proposals
        props.append(Proposal(selected: false, item: .event(EventDraft(kind: .exam, date: nil, title: "Ignoré",
                                                                       summary: "", practitionerRef: "author"))))
        a.proposals = props
        try ProposalApplier.apply(a, in: context)
        XCTAssertEqual(existing.phone, "04 000 00 00")
        XCTAssertEqual(existing.specialty, "Cardiologue")
        XCTAssertEqual(try context.fetch(FetchDescriptor<Practitioner>()).count, 1)
        XCTAssertEqual(try context.fetch(FetchDescriptor<HealthEvent>()).count, 0)
    }

    func testUnselectedPractitionerStillLinksWhenExisting() throws {
        let existing = Practitioner(name: "Jeanne Fictive")
        context.insert(existing)
        try context.save()
        let a = analysis([])
        a.proposals = [
            Proposal(selected: false, item: .practitioner(PractitionerDraft(ref: "author", existingID: existing.persistentModelID,
                                                                            existingName: existing.name, name: existing.name))),
            Proposal(item: .event(EventDraft(kind: .consultation, date: nil, title: "C", summary: "", practitionerRef: "author"))),
        ]
        try ProposalApplier.apply(a, in: context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<HealthEvent>()).first?.practitioner, existing)
    }
}
```

- [ ] **Step 2 : lancer** — `scripts/test.sh -only-testing:SuiviSanteTests/ProposalApplierTests`, échec attendu.

- [ ] **Step 3 : implémenter**

```swift
import Foundation
import SwiftData

/// Crée les objets correspondant aux propositions cochées et marque l'analyse « validée ».
@MainActor
enum ProposalApplier {
    static func apply(_ analysis: DocumentAnalysis, in context: ModelContext) throws {
        let path = analysis.relativePath
        let proposals = analysis.proposals
        var practitioners: [PractitionerRef: Practitioner] = [:]

        // 1. Praticiens. Un praticien existant non coché sert quand même aux liens (pas de modification).
        for p in proposals {
            guard case .practitioner(let d) = p.item else { continue }
            if let id = d.existingID, let existing = context.model(for: id) as? Practitioner {
                if p.selected {
                    if existing.specialty.isEmpty { existing.specialty = d.specialty }
                    if existing.address.isEmpty { existing.address = d.address }
                    if existing.phone.isEmpty { existing.phone = d.phone }
                    if existing.email.isEmpty { existing.email = d.email }
                }
                practitioners[d.ref] = existing
            } else if p.selected {
                let new = Practitioner(name: d.name, specialty: d.specialty)
                new.address = d.address
                new.phone = d.phone
                new.email = d.email
                context.insert(new)
                practitioners[d.ref] = new
            }
        }
        func who(_ ref: PractitionerRef?) -> Practitioner? { ref.flatMap { practitioners[$0] } }

        // 2. Autres propositions cochées.
        for p in proposals where p.selected {
            switch p.item {
            case .practitioner:
                break
            case .event(let d):
                let e = HealthEvent(kind: d.kind, date: d.date, title: d.title)
                e.summary = d.summary
                e.documentPath = path
                e.origin = "detected"
                e.practitioner = who(d.practitionerRef)
                context.insert(e)
            case .treatment(let d):
                let t = Treatment(name: d.name)
                t.dosage = d.dosage
                t.frequency = d.frequency
                t.start = d.start
                t.end = d.durationDays.flatMap { Calendar.current.date(byAdding: .day, value: $0, to: d.start) }
                t.medicineCode = d.medicineCode
                t.activeSubstances = d.activeSubstances
                t.documentPath = path
                t.prescriber = who(d.practitionerRef)
                context.insert(t)
            case .reminder(let d):
                let r = Reminder(title: d.title, dueDate: d.due)
                r.practitioner = who(d.practitionerRef)
                context.insert(r)
            case .appointment(let d):
                let a = Appointment(date: d.date)
                a.reason = d.reason
                a.practitioner = who(d.practitionerRef)
                context.insert(a)
            }
        }

        // 3. Fiche du document : date et praticien s'ils sont vides.
        let info = try context.fetch(FetchDescriptor<DocumentInfo>(predicate: #Predicate { $0.relativePath == path })).first
            ?? { let i = DocumentInfo(relativePath: path); context.insert(i); return i }()
        if info.date == nil { info.date = analysis.extracted?.date?.exactDate }
        if info.practitioner == nil { info.practitioner = practitioners["author"] }

        analysis.state = .validated
        try context.save()
    }
}
```

Initialiseurs existants vérifiés : `Treatment(name:)`, `Reminder(title:dueDate:)`, `Appointment(date:reason:)`.

- [ ] **Step 4 : lancer** — attendu `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add SuiviSante/Logic/ProposalApplier.swift SuiviSanteTests/ProposalApplierTests.swift
git commit -m "Validation des propositions : création des praticiens, événements, traitements, suivis"
```

---

### Task 8 : `DocumentReader` (texte, OCR, docx)

**Files :**
- Create : `SuiviSante/Services/DocumentReader.swift`
- Test : `SuiviSanteTests/DocumentReaderTests.swift`

- [ ] **Step 1 : test (fichiers fictifs générés)**

```swift
import AppKit
import PDFKit
import XCTest
@testable import SuiviSante

final class DocumentReaderTests: XCTestCase {
    private var dir: URL!
    private let sentence = "Docteur Jeanne Fictive compte rendu du 12 mars 2019"

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    private func textImage() -> NSImage {
        let img = NSImage(size: NSSize(width: 1400, height: 300))
        img.lockFocus()
        NSColor.white.setFill(); NSRect(x: 0, y: 0, width: 1400, height: 300).fill()
        (sentence as NSString).draw(at: NSPoint(x: 20, y: 130), withAttributes: [.font: NSFont.systemFont(ofSize: 34),
                                                                                 .foregroundColor: NSColor.black])
        img.unlockFocus()
        return img
    }

    private func writePDF(_ name: String, draw: (CGContext) -> Void) -> URL {
        let url = dir.appendingPathComponent(name)
        var box = CGRect(x: 0, y: 0, width: 595, height: 842)
        let ctx = CGContext(url as CFURL, mediaBox: &box, nil)!
        ctx.beginPDFPage(nil)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        draw(ctx)
        NSGraphicsContext.restoreGraphicsState()
        ctx.endPDFPage()
        ctx.closePDF()
        return url
    }

    func testPDFWithText() async throws {
        let url = writePDF("texte.pdf") { _ in
            (self.sentence as NSString).draw(at: NSPoint(x: 40, y: 700), withAttributes: [.font: NSFont.systemFont(ofSize: 14)])
        }
        let r = try await DocumentReader.read(url)
        XCTAssertFalse(r.usedOCR)
        XCTAssertTrue(r.text.contains("Jeanne Fictive"))
    }

    func testScannedPDFUsesOCR() async throws {
        let cg = textImage().cgImage(forProposedRect: nil, context: nil, hints: nil)!
        let url = writePDF("scan.pdf") { ctx in ctx.draw(cg, in: CGRect(x: 0, y: 500, width: 595, height: 128)) }
        let r = try await DocumentReader.read(url)
        XCTAssertTrue(r.usedOCR)
        XCTAssertTrue(r.text.localizedCaseInsensitiveContains("Fictive"), r.text)
    }

    func testImageOCR() async throws {
        let url = dir.appendingPathComponent("photo.png")
        let rep = NSBitmapImageRep(data: textImage().tiffRepresentation!)!
        try rep.representation(using: .png, properties: [:])!.write(to: url)
        let r = try await DocumentReader.read(url)
        XCTAssertTrue(r.usedOCR)
        XCTAssertTrue(r.text.contains("12 mars 2019"), r.text)
    }

    func testDocx() async throws {
        let url = dir.appendingPathComponent("lettre.docx")
        let s = NSAttributedString(string: sentence)
        let data = try s.data(from: NSRange(location: 0, length: s.length),
                              documentAttributes: [.documentType: NSAttributedString.DocumentType.officeOpenXML])
        try data.write(to: url)
        let r = try await DocumentReader.read(url)
        XCTAssertEqual(r.text.trimmingCharacters(in: .whitespacesAndNewlines), sentence)
    }

    func testUnsupportedAndEmpty() async throws {
        let txt = dir.appendingPathComponent("a.xyz")
        try Data("x".utf8).write(to: txt)
        do { _ = try await DocumentReader.read(txt); XCTFail() } catch DocumentReader.ReadError.unsupported {}
        let blank = writePDF("vide.pdf") { _ in }
        do { _ = try await DocumentReader.read(blank); XCTFail() } catch DocumentReader.ReadError.empty {}
    }
}
```

- [ ] **Step 2 : lancer** — `scripts/test.sh -only-testing:SuiviSanteTests/DocumentReaderTests`, échec attendu.

- [ ] **Step 3 : implémenter**

```swift
import AppKit
import Foundation
import PDFKit
import Vision

/// Texte d'un document : PDF (couche texte, sinon OCR page par page), image (OCR), Word (.docx).
enum DocumentReader {
    struct ReadResult: Sendable {
        var text: String
        var usedOCR: Bool
    }

    enum ReadError: LocalizedError, Equatable {
        case unsupported(String), unreadable, empty

        var errorDescription: String? {
            switch self {
            case .unsupported(let ext): "Format non pris en charge (.\(ext))"
            case .unreadable: "Fichier illisible ou endommagé"
            case .empty: "Aucun texte trouvé, même par reconnaissance de caractères"
            }
        }
    }

    static let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "heic", "tif", "tiff"]
    static let supportedExtensions: Set<String> = imageExtensions.union(["pdf", "docx"])
    static func isSupported(_ url: URL) -> Bool { supportedExtensions.contains(url.pathExtension.lowercased()) }

    /// Seuil sous lequel une page PDF est considérée comme scannée.
    static let minimumPageText = 50

    static func read(_ url: URL) async throws -> ReadResult {
        let ext = url.pathExtension.lowercased()
        let result: ReadResult
        switch ext {
        case "pdf": result = try await readPDF(url)
        case "docx": result = try readDocx(url)
        case _ where imageExtensions.contains(ext):
            guard let image = NSImage(contentsOf: url),
                  let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { throw ReadError.unreadable }
            result = ReadResult(text: try await ocr(cg), usedOCR: true)
        default: throw ReadError.unsupported(ext)
        }
        guard !result.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ReadError.empty }
        return result
    }

    private static func readPDF(_ url: URL) async throws -> ReadResult {
        guard let doc = PDFDocument(url: url) else { throw ReadError.unreadable }
        var pages: [String] = []
        var usedOCR = false
        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i) else { continue }
            let text = page.string ?? ""
            if text.trimmingCharacters(in: .whitespacesAndNewlines).count >= minimumPageText {
                pages.append(text)
            } else if let cg = render(page) {
                usedOCR = true
                pages.append(try await ocr(cg))
            }
        }
        return ReadResult(text: pages.joined(separator: "\n\n"), usedOCR: usedOCR)
    }

    private static func readDocx(_ url: URL) throws -> ReadResult {
        do {
            let s = try NSAttributedString(url: url, options: [.documentType: NSAttributedString.DocumentType.officeOpenXML],
                                           documentAttributes: nil)
            return ReadResult(text: s.string, usedOCR: false)
        } catch {
            throw ReadError.unreadable
        }
    }

    /// Page rendue à 2× pour l'OCR.
    static func render(_ page: PDFPage) -> CGImage? {
        let bounds = page.bounds(for: .mediaBox)
        let size = NSSize(width: bounds.width * 2, height: bounds.height * 2)
        return page.thumbnail(of: size, for: .mediaBox).cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    static func ocr(_ image: CGImage) async throws -> String {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = [Locale.Language(identifier: "fr-FR"), Locale.Language(identifier: "nl-BE"),
                                        Locale.Language(identifier: "en-US")]
        request.usesLanguageCorrection = true
        let observations = try await request.perform(on: image)
        return observations.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
}
```

- [ ] **Step 4 : lancer** — attendu `TESTS OK`. Si `testPDFWithText` échoue parce que le texte dessiné
  par AppKit dans le contexte PDF n'a pas de couche texte, dessiner avec Core Text
  (`CTLineDraw(CTLineCreateWithAttributedString(...), ctx)`) dans le test.

- [ ] **Step 5 : commit**

```bash
git add SuiviSante/Services/DocumentReader.swift SuiviSanteTests/DocumentReaderTests.swift
git commit -m "Lecture des documents : texte PDF, OCR Vision pour scans et photos, Word"
```

---

### Task 9 : `AppleModelAnalyzer` et `DocumentAnalyzer`

**Files :**
- Create : `SuiviSante/Services/AppleModelAnalyzer.swift`, `SuiviSante/Services/DocumentAnalyzer.swift`
- Test : `SuiviSanteTests/DocumentAnalyzerTests.swift`

- [ ] **Step 1 : test (faux modèle + intégration facultative)**

```swift
import XCTest
@testable import SuiviSante

private struct FakeModel: DocumentUnderstanding {
    var fail = false
    func extract(chunk: String, fileName: String, category: String) async throws -> ExtractedDocument {
        if fail { throw NSError(domain: "fake", code: 1) }
        var d = ExtractedDocument()
        d.events = [ExtractedEvent(kind: .surgery, date: PartialDate(year: 2005), title: "Appendicectomie")]
        d.summary = "Résumé fictif."
        return d
    }
}

final class DocumentAnalyzerTests: XCTestCase {
    private let text = "Docteur Jean Fictif\nCher confrère,\nLiège, le 03/03/2024\nAntécédents : appendicectomie en 2005."

    func testWithoutModelUsesRules() async {
        let out = await DocumentAnalyzer(model: nil).analyze(text: text, fileName: "a.pdf", category: "GENERALISTE")
        XCTAssertEqual(out.engine, .rules)
        XCTAssertEqual(out.document.author?.name, "Jean Fictif")
    }

    func testModelCombinedWithRules() async {
        let out = await DocumentAnalyzer(model: FakeModel()).analyze(text: text, fileName: "a.pdf", category: "GENERALISTE")
        XCTAssertEqual(out.engine, .apple)
        XCTAssertEqual(out.document.author?.name, "Jean Fictif")
        XCTAssertEqual(out.document.summary, "Résumé fictif.")
        XCTAssertTrue(out.document.events.contains { $0.kind == .surgery })
        XCTAssertTrue(out.document.events.contains { $0.kind == .consultation })
    }

    func testModelFailureFallsBack() async {
        let out = await DocumentAnalyzer(model: FakeModel(fail: true)).analyze(text: text, fileName: "a.pdf", category: "X")
        XCTAssertEqual(out.engine, .rules)
        XCTAssertEqual(out.document.author?.name, "Jean Fictif")
    }

    func testRealAppleModel() async throws {
        try XCTSkipUnless(AppleModelAnalyzer.isAvailable, "Modèle d'Apple indisponible")
        let out = await DocumentAnalyzer(model: AppleModelAnalyzer()).analyze(text: text, fileName: "a.pdf", category: "GENERALISTE")
        XCTAssertEqual(out.engine, .apple)
        XCTAssertTrue(out.document.events.contains { $0.date?.year == 2005 }, "\(out.document.events)")
    }
}
```

- [ ] **Step 2 : lancer** — `scripts/test.sh -only-testing:SuiviSanteTests/DocumentAnalyzerTests`, échec attendu.

- [ ] **Step 3 : créer `DocumentAnalyzer.swift`**

```swift
import Foundation

/// Compréhension d'un morceau de texte par un modèle (l'IA d'Apple, ou un faux dans les tests).
protocol DocumentUnderstanding: Sendable {
    func extract(chunk: String, fileName: String, category: String) async throws -> ExtractedDocument
}

struct AnalysisOutput: Sendable {
    var document: ExtractedDocument
    var engine: AnalysisEngine
}

/// Règles fixes toujours, modèle en plus s'il est disponible ; l'analyse est « simplifiée » (moteur
/// `.rules`) si le modèle est absent ou a échoué sur au moins un morceau.
struct DocumentAnalyzer: Sendable {
    var model: (any DocumentUnderstanding)?

    static func live() -> DocumentAnalyzer {
        DocumentAnalyzer(model: AppleModelAnalyzer.isAvailable ? AppleModelAnalyzer() : nil)
    }

    func analyze(text: String, fileName: String, category: String) async -> AnalysisOutput {
        let rules = RuleBasedAnalyzer.analyze(text: text, fileName: fileName, category: category)
        guard let model else { return AnalysisOutput(document: rules, engine: .rules) }
        var parts: [ExtractedDocument] = []
        var failed = false
        for chunk in TextChunker.chunks(text) {
            do { parts.append(try await model.extract(chunk: chunk, fileName: fileName, category: category)) }
            catch { failed = true }
        }
        guard !parts.isEmpty else { return AnalysisOutput(document: rules, engine: .rules) }
        let combined = ExtractionMerger.combine(model: ExtractionMerger.mergeChunks(parts), rules: rules)
        return AnalysisOutput(document: combined, engine: failed ? .rules : .apple)
    }
}
```

- [ ] **Step 4 : créer `AppleModelAnalyzer.swift`**

```swift
import Foundation
import FoundationModels

@Generable
struct GenDate {
    @Guide(description: "Année sur 4 chiffres") var year: Int
    @Guide(description: "Mois 1 à 12, seulement s'il est écrit") var month: Int?
    @Guide(description: "Jour 1 à 31, seulement s'il est écrit") var day: Int?
}

@Generable
struct GenPractitioner {
    @Guide(description: "Prénom et nom, sans « Dr » ni titre") var name: String
    @Guide(description: "Spécialité (ex. Cardiologue), vide si inconnue") var specialty: String
    @Guide(description: "Adresse postale, vide si absente") var address: String
    @Guide(description: "Téléphone, vide si absent") var phone: String
    @Guide(description: "Adresse e-mail, vide si absente") var email: String
}

@Generable
struct GenEvent {
    @Guide(description: "Type d'événement", .anyOf(HealthEventKind.allCases.map(\.label))) var kind: String
    @Guide(description: "Date de l'événement, seulement si elle est écrite") var date: GenDate?
    @Guide(description: "Intitulé court, ex. « Appendicectomie »") var title: String
    @Guide(description: "Précision utile en une phrase, vide sinon") var detail: String
}

@Generable
struct GenMedication {
    var name: String
    @Guide(description: "Dosage, ex. « 5 mg », vide si absent") var dosage: String
    @Guide(description: "Posologie, ex. « 1 comprimé le matin », vide si absente") var posology: String
    @Guide(description: "Durée, ex. « 10 jours », vide si absente") var duration: String
}

@Generable
struct GenFollowUp {
    @Guide(description: "Motif, ex. « Contrôle cardiologique »") var reason: String
    @Guide(description: "Date précise si elle est écrite") var date: GenDate?
    @Guide(description: "Délai en jours si le texte dit « dans N jours/semaines/mois »") var afterDays: Int?
}

@Generable
struct GenDocument {
    @Guide(description: "Type de document", .anyOf(DocumentKind.allCases.map(\.label))) var kind: String
    @Guide(description: "Date du document (rédaction, consultation ou intervention)") var date: GenDate?
    @Guide(description: "Médecin auteur ou signataire du document") var author: GenPractitioner?
    @Guide(description: "Autres médecins cités (destinataire, médecin traitant)") var otherPractitioners: [GenPractitioner]
    @Guide(description: "Événements de santé : l'objet du document, et chaque antécédent cité avec sa date (même ancienne)")
    var events: [GenEvent]
    @Guide(description: "Allergies citées") var allergies: [String]
    @Guide(description: "Médicaments prescrits ou en cours") var medications: [GenMedication]
    @Guide(description: "Contrôles, examens ou rendez-vous à prévoir") var followUps: [GenFollowUp]
    @Guide(description: "Résumé factuel en 2 ou 3 phrases, en français") var summary: String
}

/// Compréhension par le modèle d'Apple Intelligence, entièrement sur le Mac.
struct AppleModelAnalyzer: DocumentUnderstanding {
    static var isAvailable: Bool { SystemLanguageModel.default.availability == .available }

    static let instructions = """
    Tu lis des documents médicaux d'un patient (comptes-rendus, courriers, ordonnances, résultats) et tu en \
    extrais les informations demandées. N'invente rien : laisse vide ce qui n'est pas écrit. Les dates \
    partielles sont permises (seulement l'année, ou le mois et l'année). Le patient n'est pas un médecin : \
    ne mets jamais le patient comme auteur.
    """

    func extract(chunk: String, fileName: String, category: String) async throws -> ExtractedDocument {
        let session = LanguageModelSession(instructions: Self.instructions)
        let prompt = "Dossier : \(category). Fichier : \(fileName).\n\nTexte du document :\n\(chunk)"
        let response = try await session.respond(to: prompt, generating: GenDocument.self,
                                                 options: GenerationOptions(temperature: 0))
        return Self.convert(response.content)
    }

    static func convert(_ g: GenDocument) -> ExtractedDocument {
        func date(_ d: GenDate?) -> PartialDate? { d.flatMap { PartialDate(year: $0.year, month: $0.month, day: $0.day) } }
        func person(_ p: GenPractitioner) -> ExtractedPractitioner {
            ExtractedPractitioner(name: p.name, specialty: p.specialty, address: p.address, phone: p.phone, email: p.email)
        }
        var d = ExtractedDocument()
        d.kind = DocumentKind(label: g.kind)
        d.date = date(g.date)
        d.author = g.author.map(person).flatMap { $0.name.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
        d.otherPractitioners = g.otherPractitioners.map(person).filter { !$0.name.isEmpty }
        d.events = g.events.map { ExtractedEvent(kind: HealthEventKind(label: $0.kind), date: date($0.date),
                                                 title: $0.title, detail: $0.detail) }
        d.allergies = g.allergies.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        d.medications = g.medications.map { ExtractedMedication(name: $0.name, dosage: $0.dosage,
                                                                posology: $0.posology, duration: $0.duration) }
        d.followUps = g.followUps.map { ExtractedFollowUp(reason: $0.reason, date: date($0.date), afterDays: $0.afterDays) }
        d.summary = g.summary
        return d
    }
}
```

- [ ] **Step 5 : lancer** — attendu `TESTS OK` (le test réel tourne sur ce Mac : modèle disponible).
  Si `testRealAppleModel` est instable, relancer 2 fois ; s'il échoue toujours, ajuster les
  descriptions `@Guide` (pas l'assertion).

- [ ] **Step 6 : commit**

```bash
git add SuiviSante/Services/AppleModelAnalyzer.swift SuiviSante/Services/DocumentAnalyzer.swift SuiviSanteTests/DocumentAnalyzerTests.swift
git commit -m "Compréhension des documents avec l'IA d'Apple sur le Mac, complétée par les règles fixes"
```

---

### Task 10 : `AnalysisQueue` et réglage

**Files :**
- Create : `SuiviSante/Services/AnalysisQueue.swift`
- Modify : `SuiviSante/AppSettings.swift` (ajouter en fin d'enum)
- Test : `SuiviSanteTests/AnalysisQueueTests.swift`

- [ ] **Step 1 : test**

```swift
import SwiftData
import XCTest
@testable import SuiviSante

private struct StubModel: DocumentUnderstanding {
    func extract(chunk: String, fileName: String, category: String) async throws -> ExtractedDocument {
        var d = ExtractedDocument()
        d.summary = "Résumé fictif."
        return d
    }
}

@MainActor
final class AnalysisQueueTests: XCTestCase {
    private var root: URL!
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("GENERALISTE"), withIntermediateDirectories: true)
        let s = NSAttributedString(string: "Docteur Jean Fictif\nConsultation du 03/03/2024")
        let data = try s.data(from: NSRange(location: 0, length: s.length),
                              documentAttributes: [.documentType: NSAttributedString.DocumentType.officeOpenXML])
        try data.write(to: root.appendingPathComponent("GENERALISTE/lettre.docx"))
        try Data().write(to: root.appendingPathComponent("GENERALISTE/vide.docx"))
        container = try ModelContainer(for: Schema(SchemaModels.all),
                                       configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: root) }

    func testAnalyzeAllThenNothingPending() async throws {
        let folder = MedicalFolder(root: root)
        let queue = AnalysisQueue(analyzer: DocumentAnalyzer(model: StubModel()))
        XCTAssertEqual(queue.pending(folder: folder, context: context).count, 2)
        queue.start(queue.pending(folder: folder, context: context), folder: folder, context: context)
        await queue.waitUntilIdle()
        let analyses = try context.fetch(FetchDescriptor<DocumentAnalysis>(sortBy: [SortDescriptor(\.relativePath)]))
        XCTAssertEqual(analyses.map(\.relativePath), ["GENERALISTE/lettre.docx", "GENERALISTE/vide.docx"])
        XCTAssertEqual(analyses[0].state, .pending)
        XCTAssertEqual(analyses[0].engine, .apple)
        XCTAssertFalse(analyses[0].proposals.isEmpty)
        XCTAssertEqual(analyses[1].state, .failed)
        XCTAssertFalse(analyses[1].failureReason.isEmpty)
        XCTAssertEqual(queue.pending(folder: folder, context: context).count, 0)
    }

    func testChangedFileIsPendingAgainAndDeletedIsPruned() async throws {
        let folder = MedicalFolder(root: root)
        let queue = AnalysisQueue(analyzer: DocumentAnalyzer(model: nil))
        queue.start(queue.pending(folder: folder, context: context), folder: folder, context: context)
        await queue.waitUntilIdle()
        let url = root.appendingPathComponent("GENERALISTE/lettre.docx")
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(60)], ofItemAtPath: url.path)
        XCTAssertEqual(queue.pending(folder: folder, context: context).map(\.lastPathComponent), ["lettre.docx"])
        try FileManager.default.removeItem(at: url)
        folder.rescan()
        queue.pruneMissing(folder: folder, context: context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<DocumentAnalysis>()).count, 1)
    }

    func testAutoAnalyzeDefaultsToTrue() {
        UserDefaults.standard.removeObject(forKey: "autoAnalyzeNewDocuments")
        XCTAssertTrue(AppSettings.autoAnalyzeNewDocuments)
    }
}
```

- [ ] **Step 2 : lancer** — `scripts/test.sh -only-testing:SuiviSanteTests/AnalysisQueueTests`, échec attendu.

- [ ] **Step 3 : ajouter à `AppSettings.swift`, avant la dernière accolade**

```swift
    // MARK: - Analyse des documents

    private static let autoAnalyzeKey = "autoAnalyzeNewDocuments"

    /// Analyser automatiquement les documents ajoutés au dossier (activé par défaut).
    static var autoAnalyzeNewDocuments: Bool {
        get { UserDefaults.standard.object(forKey: autoAnalyzeKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: autoAnalyzeKey) }
    }
```

- [ ] **Step 4 : créer `AnalysisQueue.swift`**

```swift
import Foundation
import Observation
import SwiftData

/// Analyse les documents un par un en arrière-plan et range le résultat dans `DocumentAnalysis`.
@MainActor @Observable
final class AnalysisQueue {
    private(set) var isRunning = false
    private(set) var done = 0
    private(set) var total = 0
    private(set) var currentName = ""

    @ObservationIgnored private var waiting: [URL] = []
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var analyzer: DocumentAnalyzer

    init(analyzer: DocumentAnalyzer = .live()) { self.analyzer = analyzer }

    static func fingerprint(_ url: URL) -> String {
        let v = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        return "\(v?.fileSize ?? 0)-\(Int(v?.contentModificationDate?.timeIntervalSince1970 ?? 0))"
    }

    /// Documents pris en charge sans analyse, ou modifiés depuis la dernière analyse.
    func pending(folder: MedicalFolder, context: ModelContext) -> [URL] {
        let analyses = (try? context.fetch(FetchDescriptor<DocumentAnalysis>())) ?? []
        let byPath = Dictionary(analyses.map { ($0.relativePath, $0.fingerprint) }, uniquingKeysWith: { a, _ in a })
        return folder.allFiles.filter { url in
            DocumentReader.isSupported(url) && byPath[folder.relativePath(of: url)] != Self.fingerprint(url)
        }
    }

    /// Ajoute des documents à la file (sans doublon) et lance le traitement s'il est arrêté.
    func start(_ urls: [URL], folder: MedicalFolder, context: ModelContext) {
        let new = urls.filter { u in DocumentReader.isSupported(u) && !waiting.contains(u) }
        guard !new.isEmpty else { return }
        waiting += new
        total += new.count
        guard task == nil else { return }
        // Le modèle d'Apple peut être devenu disponible depuis le lancement.
        if analyzer.model == nil, AppleModelAnalyzer.isAvailable { analyzer = .live() }
        isRunning = true
        task = Task { [weak self] in
            while let self, !Task.isCancelled, !self.waiting.isEmpty {
                let url = self.waiting.removeFirst()
                self.currentName = url.lastPathComponent
                await self.analyzeOne(url, folder: folder, context: context)
                self.done += 1
            }
            self?.finish()
        }
    }

    func stop() {
        task?.cancel()
        waiting.removeAll()
        finish()
    }

    func waitUntilIdle() async { await task?.value }

    private func finish() {
        task = nil
        isRunning = false
        done = 0
        total = 0
        currentName = ""
    }

    func analyzeOne(_ url: URL, folder: MedicalFolder, context: ModelContext) async {
        let rel = folder.relativePath(of: url)
        let category = rel.split(separator: "/").first.map(String.init) ?? ""
        let analysis = (try? context.fetch(FetchDescriptor<DocumentAnalysis>(predicate: #Predicate { $0.relativePath == rel })).first)
            ?? { let a = DocumentAnalysis(relativePath: rel, fingerprint: "", engine: .rules); context.insert(a); return a }()
        analysis.fingerprint = Self.fingerprint(url)
        analysis.analyzedAt = Date()
        analysis.failureReason = ""
        do {
            let read = try await DocumentReader.read(url)
            let out = await analyzer.analyze(text: read.text, fileName: url.lastPathComponent, category: category)
            analysis.usedOCR = read.usedOCR
            analysis.engine = out.engine
            analysis.extracted = out.document
            analysis.proposals = ProposalMatcher.proposals(for: out.document, category: category,
                                                           existing: existingSnapshot(context))
            analysis.state = .pending
        } catch {
            analysis.state = .failed
            analysis.failureReason = error.localizedDescription
            analysis.proposals = []
        }
        try? context.save()
    }

    func existingSnapshot(_ context: ModelContext) -> ProposalMatcher.Existing {
        var e = ProposalMatcher.Existing()
        e.practitioners = ((try? context.fetch(FetchDescriptor<Practitioner>())) ?? []).map {
            .init(id: $0.persistentModelID, name: $0.name, specialty: $0.specialty, address: $0.address,
                  phone: $0.phone, email: $0.email)
        }
        let events = (try? context.fetch(FetchDescriptor<HealthEvent>())) ?? []
        e.events = events.map { .init(kind: $0.kind, date: $0.partialDate, title: $0.title) }
        e.allergies = events.filter { $0.kind == .allergy }.map(\.title)
        e.ongoingTreatments = ((try? context.fetch(FetchDescriptor<Treatment>())) ?? []).filter(\.isOngoing).map(\.name)
        MedicineCatalogStore.shared.loadIfNeeded()
        e.catalog = MedicineCatalogStore.shared.catalog
        return e
    }

    /// Retire les analyses des fichiers qui n'existent plus.
    func pruneMissing(folder: MedicalFolder, context: ModelContext) {
        let present = Set(folder.allFiles.map { folder.relativePath(of: $0) })
        for a in (try? context.fetch(FetchDescriptor<DocumentAnalysis>())) ?? [] where !present.contains(a.relativePath) {
            context.delete(a)
        }
        try? context.save()
    }
}
```

Note : un document validé puis modifié sur le disque redevient « en attente » (empreinte différente),
conformément à la spec. Les documents validés ou ignorés dont l'empreinte n'a pas changé ne sont
jamais réanalysés automatiquement.

- [ ] **Step 5 : lancer** — attendu `TESTS OK`.

- [ ] **Step 6 : commit**

```bash
git add SuiviSante/Services/AnalysisQueue.swift SuiviSante/AppSettings.swift SuiviSanteTests/AnalysisQueueTests.swift
git commit -m "File d'analyse en arrière-plan : nouveaux documents, empreinte, nettoyage"
```

---

### Task 11 : vue Historique médical et éditeur d'événement

**Files :**
- Create : `SuiviSante/Views/History/HistoryView.swift`, `SuiviSante/Views/History/HealthEventEditor.swift`

Pas de test unitaire (vue) ; vérification visuelle à la Task 15. Le regroupement par année est une
fonction pure testée ici.

- [ ] **Step 1 : test du regroupement** — créer `SuiviSanteTests/HistoryGroupingTests.swift` :

```swift
import XCTest
@testable import SuiviSante

final class HistoryGroupingTests: XCTestCase {
    func testGroupsByYearDescendingUndatedLast() {
        let items: [(PartialDate?, String)] = [(PartialDate(year: 2005), "a"), (nil, "b"),
                                               (PartialDate(year: 2019, month: 3), "c"), (PartialDate(year: 2019, month: 5, day: 2), "d")]
        let groups = HistoryGrouping.groups(items, date: \.0)
        XCTAssertEqual(groups.map(\.title), ["2019", "2005", "Date à compléter"])
        XCTAssertEqual(groups[0].items.map(\.1), ["d", "c"])
    }
}
```

- [ ] **Step 2 : lancer** — échec attendu (`HistoryGrouping` inconnu).

- [ ] **Step 3 : créer `HistoryView.swift`**

```swift
import SwiftData
import SwiftUI

enum HistoryGrouping {
    struct Group<T> { var title: String; var items: [T] }

    /// Années décroissantes, événements du plus récent au plus ancien, sans date à la fin.
    static func groups<T>(_ items: [T], date: (T) -> PartialDate?) -> [Group<T>] {
        let dated = items.filter { date($0) != nil }.sorted { date($0)! > date($1)! }
        var out: [Group<T>] = []
        for item in dated {
            let title = "\(date(item)!.year)"
            if out.last?.title == title { out[out.count - 1].items.append(item) } else { out.append(Group(title: title, items: [item])) }
        }
        let undated = items.filter { date($0) == nil }
        if !undated.isEmpty { out.append(Group(title: "Date à compléter", items: undated)) }
        return out
    }
}

struct HistoryView: View {
    @Environment(MedicalFolder.self) private var folder
    @Query private var events: [HealthEvent]
    @Query(sort: \Practitioner.name) private var practitioners: [Practitioner]
    @State private var kindFilter: HealthEventKind?
    @State private var practitionerFilter: Practitioner?
    @State private var editing: HealthEvent?
    @State private var creating = false

    var body: some View {
        let allergies = events.filter { $0.kind == .allergy }
        let shown = events.filter { e in
            e.kind != .allergy && (kindFilter == nil || e.kind == kindFilter) &&
                (practitionerFilter == nil || e.practitioner == practitionerFilter)
        }
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    PageHeader(title: "Historique médical", subtitle: "\(shown.count) événement(s)",
                               symbol: "clock.arrow.circlepath", color: .brown)
                    Picker("Type", selection: $kindFilter) {
                        Text("Tous les types").tag(HealthEventKind?.none)
                        ForEach(HealthEventKind.allCases.filter { $0 != .allergy }) { Text($0.label).tag(Optional($0)) }
                    }.fixedSize()
                    Picker("Praticien", selection: $practitionerFilter) {
                        Text("Tous les praticiens").tag(Practitioner?.none)
                        ForEach(practitioners) { Text($0.name).tag(Optional($0)) }
                    }.fixedSize()
                    Button { creating = true } label: { Label("Nouvel événement", systemImage: "plus.circle.fill") }
                }
                if !allergies.isEmpty {
                    Card(title: "Allergies", symbol: HealthEventKind.allergy.symbol, color: .yellow) {
                        Text(allergies.map(\.title).joined(separator: " · ")).font(.title3.bold())
                    }
                }
                if shown.isEmpty {
                    EmptyHint(text: "Aucun événement. Analysez vos documents dans « À vérifier ».", symbol: "clock")
                }
                ForEach(HistoryGrouping.groups(shown, date: \.partialDate), id: \.title) { group in
                    Text(group.title).font(.title2.bold()).padding(.top, 6)
                    ForEach(group.items) { e in
                        EventCard(event: e, folder: folder) { editing = e }
                    }
                }
            }
            .padding()
        }
        .sheet(isPresented: $creating) { HealthEventEditor(event: nil) }
        .sheet(item: $editing) { HealthEventEditor(event: $0) }
    }
}

private struct EventCard: View {
    var event: HealthEvent
    var folder: MedicalFolder
    var onEdit: () -> Void

    var body: some View {
        let color = Color.named(event.kind.colorName)
        HStack(alignment: .top, spacing: 14) {
            ReliefIcon(event.kind.symbol, color: color, size: 36)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(event.title).font(.headline)
                    if event.isDetected {
                        Text("détecté").font(.caption2).padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Capsule().fill(color.opacity(0.15)))
                    }
                }
                Text([event.partialDate?.display ?? "Date à compléter", event.kind.label, event.practitioner?.name ?? ""]
                    .filter { !$0.isEmpty }.joined(separator: " · ")).foregroundStyle(.secondary)
                if !event.summary.isEmpty { Text(event.summary).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer()
            if let path = event.documentPath {
                Button { NSWorkspace.shared.open(folder.url(forRelativePath: path)) } label: {
                    Label("Document", systemImage: "doc.text")
                }
            }
            Button("Modifier…", action: onEdit)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.background)
            .shadow(color: .black.opacity(0.1), radius: 5, y: 2))
    }
}
```

`EmptyHint(text:symbol:)`, `Color.named(_:)` et les couleurs `brown`, `yellow`, `pink` existent (vérifié).

- [ ] **Step 4 : créer `HealthEventEditor.swift`**

```swift
import SwiftData
import SwiftUI

/// Saisie ou modification d'un événement, avec date partielle (année, mois, jour).
struct HealthEventEditor: View {
    var event: HealthEvent?
    @Environment(\.modelContext) private var context
    @State private var kind: HealthEventKind = .consultation
    @State private var title = ""
    @State private var summary = ""
    @State private var hasDate = true
    @State private var year = Calendar.current.component(.year, from: Date())
    @State private var month = 0      // 0 = inconnu
    @State private var day = 0        // 0 = inconnu
    @State private var practitioner: Practitioner?

    private var date: PartialDate? {
        hasDate ? PartialDate(year: year, month: month == 0 ? nil : month, day: day == 0 ? nil : day) : nil
    }

    var body: some View {
        EditorSheet(title: event == nil ? "Nouvel événement" : "Événement", symbol: kind.symbol,
                    color: .named(kind.colorName), canSave: !title.isEmpty && (!hasDate || date != nil),
                    onSave: save, onDelete: event.map { e in { context.delete(e); try? context.save() } }) {
            Picker("Type", selection: $kind) { ForEach(HealthEventKind.allCases) { Text($0.label).tag($0) } }
            TextField("Intitulé", text: $title)
            Toggle("Date connue", isOn: $hasDate)
            if hasDate {
                Stepper("Année : \(String(year))", value: $year, in: 1900...2100)
                Picker("Mois", selection: $month) {
                    Text("Inconnu").tag(0)
                    ForEach(1...12, id: \.self) { Text(PartialDate.monthNames[$0 - 1]).tag($0) }
                }
                if month != 0 {
                    Picker("Jour", selection: $day) {
                        Text("Inconnu").tag(0)
                        ForEach(1...31, id: \.self) { Text("\($0)").tag($0) }
                    }
                }
            }
            PractitionerPicker(selection: $practitioner)
            TextField("Résumé", text: $summary, axis: .vertical).lineLimit(3...8)
        }
        .onAppear {
            guard let e = event else { return }
            kind = e.kind; title = e.title; summary = e.summary; practitioner = e.practitioner
            hasDate = e.year != nil
            year = e.year ?? year; month = e.month ?? 0; day = e.day ?? 0
        }
    }

    private func save() {
        let e = event ?? { let n = HealthEvent(kind: kind, date: nil, title: title); context.insert(n); return n }()
        e.kind = kind
        e.title = title
        e.summary = summary
        e.partialDate = date
        e.practitioner = practitioner
        try? context.save()
    }
}
```

- [ ] **Step 5 : lancer** — `scripts/test.sh`, attendu `TESTS OK` (compilation des vues + test de regroupement).

- [ ] **Step 6 : commit**

```bash
git add SuiviSante/Views/History SuiviSanteTests/HistoryGroupingTests.swift
git commit -m "Vue Historique médical : frise par année, allergies, filtres, saisie manuelle"
```

---

### Task 12 : vue À vérifier

**Files :**
- Create : `SuiviSante/Views/Review/ReviewView.swift`, `SuiviSante/Views/Review/ProposalEditors.swift`

- [ ] **Step 1 : créer `ProposalEditors.swift`**

```swift
import SwiftData
import SwiftUI

/// Ligne éditable d'une proposition (case à cocher + champs).
struct ProposalRow: View {
    @Binding var proposal: Proposal
    var practitionerChoices: [PractitionerRef: String]

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Toggle("", isOn: $proposal.selected).labelsHidden().toggleStyle(.checkbox)
            VStack(alignment: .leading, spacing: 6) { fields }
                .disabled(!proposal.selected)
                .opacity(proposal.selected ? 1 : 0.5)
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder private var fields: some View {
        switch proposal.item {
        case .event(var d):
            HStack {
                Picker("", selection: Binding(get: { d.kind }, set: { d.kind = $0; proposal.item = .event(d) })) {
                    ForEach(HealthEventKind.allCases) { Text($0.label).tag($0) }
                }.labelsHidden().fixedSize()
                TextField("Intitulé", text: Binding(get: { d.title }, set: { d.title = $0; proposal.item = .event(d) }))
            }
            PartialDateField(date: Binding(get: { d.date }, set: { d.date = $0; proposal.item = .event(d) }))
            if !d.summary.isEmpty {
                TextField("Résumé", text: Binding(get: { d.summary }, set: { d.summary = $0; proposal.item = .event(d) }),
                          axis: .vertical).lineLimit(2...5)
            }
            if let ref = d.practitionerRef, let name = practitionerChoices[ref] { Text("Praticien : \(name)").font(.caption) }
        case .practitioner(var d):
            Text(d.isNew ? "Nouveau praticien" : "Existant : \(d.existingName ?? d.name) — compléter la fiche").font(.caption.bold())
            if d.isNew {
                TextField("Nom", text: Binding(get: { d.name }, set: { d.name = $0; proposal.item = .practitioner(d) }))
            }
            ForEach([("Spécialité", \PractitionerDraft.specialty), ("Adresse", \.address), ("Téléphone", \.phone),
                     ("E-mail", \.email)], id: \.0) { label, kp in
                if d.isNew || !d[keyPath: kp].isEmpty {
                    TextField(label, text: Binding(get: { d[keyPath: kp] }, set: { d[keyPath: kp] = $0; proposal.item = .practitioner(d) }))
                }
            }
        case .treatment(var d):
            TextField("Médicament", text: Binding(get: { d.name }, set: { d.name = $0; proposal.item = .treatment(d) }))
            HStack {
                TextField("Dosage", text: Binding(get: { d.dosage }, set: { d.dosage = $0; proposal.item = .treatment(d) }))
                TextField("Posologie", text: Binding(get: { d.frequency }, set: { d.frequency = $0; proposal.item = .treatment(d) }))
            }
            DatePicker("Début", selection: Binding(get: { d.start }, set: { d.start = $0; proposal.item = .treatment(d) }),
                       displayedComponents: .date)
        case .reminder(var d):
            TextField("Rappel", text: Binding(get: { d.title }, set: { d.title = $0; proposal.item = .reminder(d) }))
            DatePicker("Échéance", selection: Binding(get: { d.due }, set: { d.due = $0; proposal.item = .reminder(d) }),
                       displayedComponents: .date)
        case .appointment(var d):
            TextField("Rendez-vous", text: Binding(get: { d.reason }, set: { d.reason = $0; proposal.item = .appointment(d) }))
            DatePicker("Date", selection: Binding(get: { d.date }, set: { d.date = $0; proposal.item = .appointment(d) }))
        }
    }
}

/// Date partielle éditable : année + mois et jour facultatifs.
struct PartialDateField: View {
    @Binding var date: PartialDate?

    var body: some View {
        HStack {
            Toggle("Date", isOn: Binding(get: { date != nil },
                                         set: { date = $0 ? PartialDate(year: Calendar.current.component(.year, from: Date())) : nil }))
            if let d = date {
                TextField("Année", value: Binding(get: { d.year }, set: { date = PartialDate(year: $0, month: d.month, day: d.day) ?? d }),
                          format: .number.grouping(.never)).frame(width: 60)
                Picker("", selection: Binding(get: { d.month ?? 0 },
                                              set: { date = PartialDate(year: d.year, month: $0 == 0 ? nil : $0, day: $0 == 0 ? nil : d.day) ?? d })) {
                    Text("—").tag(0)
                    ForEach(1...12, id: \.self) { Text(PartialDate.monthNames[$0 - 1]).tag($0) }
                }.labelsHidden().fixedSize()
                if d.month != nil {
                    Picker("", selection: Binding(get: { d.day ?? 0 },
                                                  set: { date = PartialDate(year: d.year, month: d.month, day: $0 == 0 ? nil : $0) ?? d })) {
                        Text("—").tag(0)
                        ForEach(1...31, id: \.self) { Text("\($0)").tag($0) }
                    }.labelsHidden().fixedSize()
                }
            }
        }
    }
}
```

- [ ] **Step 2 : créer `ReviewView.swift`**

```swift
import SwiftData
import SwiftUI

struct ReviewView: View {
    @Environment(MedicalFolder.self) private var folder
    @Environment(AnalysisQueue.self) private var queue
    @Environment(\.modelContext) private var context
    @Query(sort: \DocumentAnalysis.relativePath) private var analyses: [DocumentAnalysis]
    @State private var selection: String?

    var body: some View {
        let pending = analyses.filter { $0.state == .pending }
        let failed = analyses.filter { $0.state == .failed }
        let toAnalyze = queue.pending(folder: folder, context: context)
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                PageHeader(title: "À vérifier", subtitle: "\(pending.count) document(s) analysé(s) en attente",
                           symbol: "tray.full.fill", color: .mint)
                if queue.isRunning {
                    ProgressView(value: Double(queue.done), total: Double(max(queue.total, 1))).frame(width: 160)
                    Text("\(queue.done)/\(queue.total) — \(queue.currentName)").font(.caption).lineLimit(1)
                    Button("Arrêter") { queue.stop() }
                } else {
                    Button { queue.start(toAnalyze, folder: folder, context: context) } label: {
                        Label(toAnalyze.isEmpty ? "Tout est analysé" : "Analyser tout le dossier (\(toAnalyze.count))",
                              systemImage: "sparkles")
                    }.disabled(toAnalyze.isEmpty)
                    if analyses.contains(where: { $0.engine == .rules && $0.state == .pending }) && AppleModelAnalyzer.isAvailable {
                        Button("Réanalyser avec l'IA") {
                            let urls = analyses.filter { $0.engine == .rules && $0.state == .pending }
                                .map { folder.url(forRelativePath: $0.relativePath) }
                            queue.start(urls, folder: folder, context: context)
                        }
                    }
                }
            }
            HSplitView {
                List(selection: $selection) {
                    Section("En attente") {
                        ForEach(pending) { a in
                            VStack(alignment: .leading) {
                                Text((a.relativePath as NSString).lastPathComponent).lineLimit(1)
                                Text(a.relativePath.split(separator: "/").first.map(String.init) ?? "").font(.caption).foregroundStyle(.secondary)
                            }.tag(a.relativePath)
                        }
                    }
                    if !failed.isEmpty {
                        Section("Échecs") {
                            ForEach(failed) { a in
                                VStack(alignment: .leading) {
                                    Text((a.relativePath as NSString).lastPathComponent).lineLimit(1)
                                    Text(a.failureReason).font(.caption).foregroundStyle(.red)
                                }.tag(a.relativePath)
                            }
                        }
                    }
                }
                .frame(minWidth: 220, idealWidth: 260)
                if let a = analyses.first(where: { $0.relativePath == selection }) {
                    FilePreview(url: folder.url(forRelativePath: a.relativePath)).frame(minWidth: 320)
                    AnalysisDetail(analysis: a, folder: folder, queue: queue).frame(minWidth: 380)
                } else {
                    EmptyHint(text: pending.isEmpty ? "Rien à vérifier" : "Sélectionnez un document", symbol: "tray")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .padding()
        .onAppear { if selection == nil { selection = pending.first?.relativePath } }
    }
}

private struct AnalysisDetail: View {
    @Bindable var analysis: DocumentAnalysis
    var folder: MedicalFolder
    var queue: AnalysisQueue
    @Environment(\.modelContext) private var context
    @State private var proposals: [Proposal] = []
    @State private var error: String?

    private func section(_ title: String, _ match: (Proposal.Item) -> Bool) -> [Int] {
        proposals.indices.filter { match(proposals[$0].item) }
    }

    var body: some View {
        let names = Dictionary(proposals.compactMap { p -> (PractitionerRef, String)? in
            if case .practitioner(let d) = p.item { return (d.ref, d.existingName ?? d.name) } else { return nil }
        }, uniquingKeysWith: { a, _ in a })
        VStack(alignment: .leading, spacing: 8) {
            if let doc = analysis.extracted {
                Text(doc.kind.label).font(.headline)
                if !doc.summary.isEmpty { Text(doc.summary).foregroundStyle(.secondary) }
            }
            HStack(spacing: 8) {
                if analysis.engine == .rules { Label("Analyse simplifiée", systemImage: "wand.and.rays.inverse").font(.caption) }
                if analysis.usedOCR { Label("Texte lu par OCR", systemImage: "text.viewfinder").font(.caption) }
            }.foregroundStyle(.orange)
            Form {
                ForEach([("Praticien", { (i: Proposal.Item) in if case .practitioner = i { true } else { false } }),
                         ("Événements", { if case .event = $0 { true } else { false } }),
                         ("Traitements", { if case .treatment = $0 { true } else { false } }),
                         ("Suivis", { if case .reminder = $0 { true } else if case .appointment = $0 { true } else { false } })],
                        id: \.0) { title, match in
                    let idx = section(title, match)
                    if !idx.isEmpty {
                        Section(title) {
                            ForEach(idx, id: \.self) { i in ProposalRow(proposal: $proposals[i], practitionerChoices: names) }
                        }
                    }
                }
            }.formStyle(.grouped)
            HStack {
                Button("Réanalyser") { queue.start([folder.url(forRelativePath: analysis.relativePath)], folder: folder, context: context) }
                Spacer()
                Button("Ignorer ce document") { analysis.state = .ignored; try? context.save() }
                Button("Valider la sélection") {
                    analysis.proposals = proposals
                    do { try ProposalApplier.apply(analysis, in: context); NotificationScheduler.refresh(context) }
                    catch { self.error = error.localizedDescription }
                }.keyboardShortcut(.defaultAction).disabled(analysis.state != .pending)
            }
        }
        .onAppear { proposals = analysis.proposals }
        .onChange(of: analysis.relativePath) { proposals = analysis.proposals }
        .onChange(of: analysis.analyzedAt) { proposals = analysis.proposals }
        .alert("Erreur", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") {}
        } message: { Text(error ?? "") }
    }
}
```

Le menu « rattacher à un autre praticien » de la spec : dans `ProposalRow`, cas `.practitioner`,
ajouter un `Menu("Rattacher à…")` listant les praticiens (`@Query(sort: \Practitioner.name)` dans une
petite vue `PractitionerRelinkMenu`) qui remplace `d.existingID = p.persistentModelID`,
`d.existingName = p.name`, `d.name = p.name` et vide les champs déjà remplis sur la fiche choisie :

```swift
struct PractitionerRelinkMenu: View {
    @Binding var draft: PractitionerDraft
    @Query(sort: \Practitioner.name) private var practitioners: [Practitioner]

    var body: some View {
        Menu("Rattacher à…") {
            ForEach(practitioners) { p in
                Button(p.name) {
                    draft.existingID = p.persistentModelID
                    draft.existingName = p.name
                    draft.name = p.name
                    if !p.specialty.isEmpty { draft.specialty = "" }
                    if !p.address.isEmpty { draft.address = "" }
                    if !p.phone.isEmpty { draft.phone = "" }
                    if !p.email.isEmpty { draft.email = "" }
                }
            }
        }.fixedSize()
    }
}
```

et l'insérer dans le cas `.practitioner` :
`PractitionerRelinkMenu(draft: Binding(get: { d }, set: { d = $0; proposal.item = .practitioner(d) }))`.

`NotificationScheduler.refresh(_ context:)` existe (vérifié).

- [ ] **Step 3 : lancer** — `scripts/test.sh`, attendu `TESTS OK` (compilation). Si le compilateur
  peine sur le `ForEach` de tuples de closures dans `AnalysisDetail`, remplacer par quatre appels
  explicites à une fonction `sectionView(_ title: String, _ indices: [Int])`.

- [ ] **Step 4 : commit**

```bash
git add SuiviSante/Views/Review
git commit -m "Vue À vérifier : aperçu du document, propositions cochables et modifiables, validation"
```

---

### Task 13 : intégration (barre latérale, tableau de bord, praticiens, documents, réglages)

**Files :**
- Modify : `SuiviSante/Views/MainView.swift`, `SuiviSante/SuiviSanteApp.swift`,
  `SuiviSante/Views/Dashboard/DashboardView.swift`, `SuiviSante/Views/Practitioners/PractitionersView.swift`,
  `SuiviSante/Views/Documents/CategoryView.swift`
- Create : `SuiviSante/Views/Review/AnalysisSettingsPanel.swift`

- [ ] **Step 1 : `MainView.swift`**

Dans `SidebarItem` : ajouter les cas `history, review` ; `title` : `"Historique médical"`, `"À vérifier"` ;
`symbol` : `"clock.arrow.circlepath"`, `"tray.full.fill"` ; `color` : `.brown`, `.mint`.

Dans `SidebarView.mainItems` :
`[.dashboard, .history, .review, .labs, .vaccinations, .treatments, .measures, .agenda, .practitioners]`.

Badge sur « À vérifier » : dans `SidebarView`, ajouter
`@Query private var analyses: [DocumentAnalysis]` et, dans le `ForEach(mainItems…)`, remplacer le label
par :

```swift
Label { Text(item.title) } icon: { ReliefIcon(item.symbol, color: item.color, size: 22) }
    .badge(item == .review ? analyses.filter { $0.state == .pending }.count : 0)
    .tag(item)
    .padding(.vertical, 2)
```

Dans `MainView` : ajouter `@State private var queue = AnalysisQueue()`, les cas du `switch` :
`case .history: HistoryView()` et `case .review: ReviewView()`, puis sur le `NavigationSplitView` :

```swift
.environment(queue)
.onChange(of: folder.allFiles) { old, new in
    queue.pruneMissing(folder: folder, context: context)
    guard AppSettings.autoAnalyzeNewDocuments else { return }
    let added = Set(new).subtracting(old)
    let toAnalyze = queue.pending(folder: folder, context: context).filter { added.contains($0) }
    queue.start(toAnalyze, folder: folder, context: context)
}
```

(`folder.allFiles` est `[URL]`, `Equatable` : `onChange` fonctionne.)

- [ ] **Step 2 : `AnalysisSettingsPanel.swift`**

```swift
import FoundationModels
import SwiftUI

struct AnalysisSettingsPanel: View {
    @State private var auto = AppSettings.autoAnalyzeNewDocuments

    private var modelStatus: (String, Color) {
        switch SystemLanguageModel.default.availability {
        case .available: ("Disponible — analyse complète, sur ce Mac", .green)
        case .unavailable(.appleIntelligenceNotEnabled): ("Apple Intelligence est désactivée (Réglages Système)", .orange)
        case .unavailable(.modelNotReady): ("Modèle en cours de téléchargement", .orange)
        case .unavailable: ("Indisponible sur ce Mac — analyse simplifiée", .red)
        }
    }

    var body: some View {
        Form {
            Toggle("Analyser automatiquement les nouveaux documents", isOn: $auto)
                .onChange(of: auto) { AppSettings.autoAnalyzeNewDocuments = auto }
            LabeledContent("IA d'Apple") {
                Label(modelStatus.0, systemImage: "circle.fill").foregroundStyle(modelStatus.1)
            }
            Text("Le texte des documents ne quitte jamais ce Mac : lecture (OCR) et analyse se font en local.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .padding()
    }
}
```

Si un cas de `SystemLanguageModel.Availability.UnavailableReason` a un autre nom dans le SDK installé,
vérifier avec `swift -e 'import FoundationModels; print(SystemLanguageModel.Availability.UnavailableReason.self)'`
ou l'autocomplétion, et adapter.

- [ ] **Step 3 : `SuiviSanteApp.swift`** — remplacer `Settings { MedicineCatalogPanel() }` par :

```swift
Settings {
    TabView {
        MedicineCatalogPanel().tabItem { Label("Médicaments", systemImage: "pills.fill") }
        AnalysisSettingsPanel().tabItem { Label("Analyse des documents", systemImage: "sparkles") }
    }
}
```

- [ ] **Step 4 : `DashboardView.swift`** — ajouter
`@Query private var events: [HealthEvent]` et `@Query private var analyses: [DocumentAnalysis]`, puis
dans la `LazyVGrid`, en premier :

```swift
Card(title: "Historique médical", symbol: "clock.arrow.circlepath", color: .brown) {
    let recent = events.filter { $0.kind != .allergy && $0.partialDate != nil }
        .sorted { $0.partialDate! > $1.partialDate! }.prefix(3)
    if recent.isEmpty { Text("Aucun événement enregistré.").foregroundStyle(.secondary) }
    ForEach(Array(recent)) { e in
        Label("\(e.partialDate!.display) — \(e.title)", systemImage: e.kind.symbol)
    }
    let waiting = analyses.filter { $0.state == .pending }.count
    if waiting > 0 {
        Label("\(waiting) document(s) à vérifier", systemImage: "tray.full.fill").foregroundStyle(.orange)
        link("À vérifier", .review)
    }
    link("Historique", .history)
}
```

(`link(_:_:)` est la fonction existante de `DashboardView` utilisée par les autres cartes.)

- [ ] **Step 5 : `PractitionersView.swift`** — dans `PractitionerDetail`, ajouter
`@Query private var events: [HealthEvent]` et, après la carte « Rendez-vous » :

```swift
let pEvents = events.filter { $0.practitioner == p }.sorted { ($0.partialDate ?? .init(year: 1900)!) > ($1.partialDate ?? .init(year: 1900)!) }
Card(title: "Événements", symbol: "clock.arrow.circlepath", color: .brown) {
    if pEvents.isEmpty { Text("Aucun événement.").foregroundStyle(.secondary) }
    ForEach(pEvents) { e in
        Label("\(e.partialDate?.display ?? "Date à compléter") — \(e.title)", systemImage: e.kind.symbol)
    }
}
```

- [ ] **Step 6 : `CategoryView.swift`** — ajouter `@Environment(AnalysisQueue.self) private var queue`
et `@Environment(\.modelContext) private var context` (s'il n'y est pas déjà) dans la vue qui porte le
`.contextMenu` (ligne ~55), puis dans le menu :

```swift
if DocumentReader.isSupported(item.url) {
    Button("Analyser / réanalyser") { queue.start([item.url], folder: folder, context: context) }
}
```

- [ ] **Step 7 : lancer** — `scripts/test.sh`, attendu `TESTS OK`.

- [ ] **Step 8 : commit**

```bash
git add SuiviSante
git commit -m "Intégration : barre latérale, badge, tableau de bord, praticiens, documents, réglages"
```

---

### Task 14 : essai réel sur une copie du dossier MEDICAL

Aucun résultat réel ne doit être committé ni copié dans le dépôt.

- [ ] **Step 1 : copie fraîche**

```bash
rm -rf /private/tmp/claude-501/s/159136054332/scratchpad/MEDICAL-copie
cp -R "$HOME/Library/Mobile Documents/com~apple~CloudDocs/Documents/MEDICAL" /private/tmp/claude-501/s/159136054332/scratchpad/MEDICAL-copie
```

- [ ] **Step 2 : test d'intégration temporaire** (fichier non committé,
  `SuiviSanteTests/ZZRealFolderTrial.swift`, supprimé à la fin) : ouvre la copie avec un conteneur en
  mémoire, lance `AnalysisQueue` sur `pending`, attend, puis affiche **uniquement des compteurs** dans la
  console : nombre de documents, échecs (avec motif générique), moteur utilisé, OCR utilisé, nombre de
  propositions par type, durée totale.

```swift
import SwiftData
import XCTest
@testable import SuiviSante

@MainActor
final class ZZRealFolderTrial: XCTestCase {
    func testTrial() async throws {
        guard let path = ProcessInfo.processInfo.environment["TRIAL_FOLDER"] else { throw XCTSkip("TRIAL_FOLDER absent") }
        let container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let folder = MedicalFolder(root: URL(fileURLWithPath: path))
        let queue = AnalysisQueue()
        let start = Date()
        queue.start(queue.pending(folder: folder, context: container.mainContext), folder: folder, context: container.mainContext)
        await queue.waitUntilIdle()
        let all = try container.mainContext.fetch(FetchDescriptor<DocumentAnalysis>())
        var counts: [String: Int] = [:]
        for a in all { for p in a.proposals { counts["\(p.item)".prefix(while: { $0 != "(" }).description, default: 0] += 1 } }
        print("TRIAL documents=\(all.count) échecs=\(all.filter { $0.state == .failed }.count) ia=\(all.filter { $0.engine == .apple }.count) ocr=\(all.filter(\.usedOCR).count) durée=\(Int(Date().timeIntervalSince(start)))s propositions=\(counts)")
    }
}
```

Run : `TRIAL_FOLDER=/private/tmp/claude-501/s/159136054332/scratchpad/MEDICAL-copie scripts/test.sh -only-testing:SuiviSanteTests/ZZRealFolderTrial`
(si la variable n'arrive pas jusqu'au test, la passer via `TEST_RUNNER_TRIAL_FOLDER=…`, préfixe reconnu par xcodebuild).

Attendu : 0 échec hors fichiers vides ; le scan connu passe par l'OCR ; IA utilisée sur tous les documents.

- [ ] **Step 3 : contrôle de qualité avec l'utilisateur** — lancer l'app Debug sur la copie
  (dossier choisi = la copie, app installée fermée ; noter et restaurer `medicalFolderPath` comme à la
  Task 5), lancer « Analyser tout le dossier », puis demander à l'utilisateur de parcourir « À vérifier »
  et de signaler les erreurs typiques (dates, médecins, types). Corriger les règles / descriptions
  `@Guide` en conséquence, en ajoutant à chaque fois un test **fictif** qui reproduit le cas.
  Captures d'écran : mode `SUIVISANTE_SNAPSHOT=<dossier>` ajouté pour `.history` et `.review` dans
  `SnapshotRunner` si utile (images gardées hors dépôt).

- [ ] **Step 4 : supprimer le test temporaire et la copie**

```bash
rm SuiviSanteTests/ZZRealFolderTrial.swift
rm -rf /private/tmp/claude-501/s/159136054332/scratchpad/MEDICAL-copie
git status --short   # ne doit montrer que des fichiers volontaires
```

- [ ] **Step 5 : commit des corrections éventuelles** (tests fictifs inclus).

---

### Task 15 : documentation et version 1.3

**Files :**
- Modify : `project.yml` (`MARKETING_VERSION: "1.3"`, `CURRENT_PROJECT_VERSION: "4"`), `CHANGELOG.md`,
  `docs/GUIDE-UTILISATEUR.md`, `docs/ARCHITECTURE.md`, `README.md` (liste des fonctions)

- [ ] **Step 1 : CHANGELOG** — en tête :

```markdown
## 1.3 — décembre 2026

**Historique médical construit à partir de vos documents**, analysés sur le Mac par l'IA d'Apple.

- Lecture de tous les documents : PDF, scans et photos (reconnaissance de texte), fichiers Word.
- **Historique médical** : frise par année (opérations, hospitalisations, consultations, examens,
  diagnostics, urgences, vaccinations), antécédents anciens cités dans les courriers, allergies en tête,
  filtres, saisie manuelle avec date partielle (année seule, mois et année).
- **À vérifier** : pour chaque document, propositions cochables et modifiables — événements, praticien
  (nouveau ou fiche complétée), traitements (liste officielle belge), rappels et rendez-vous.
  Rien n'est enregistré sans validation.
- Analyse automatique des nouveaux documents (désactivable dans Réglages), bouton Analyser tout le
  dossier, réanalyse.
- Sans Apple Intelligence : analyse simplifiée par règles fixes.
- Confidentialité : aucun texte ne quitte le Mac.
```

- [ ] **Step 2 : guide utilisateur** — nouvelles sections « Historique médical » et « À vérifier »
  (même ton et même structure que les sections existantes), mention dans « Réglages » ; exemples
  fictifs uniquement.

- [ ] **Step 3 : architecture** — section « Analyse des documents » : schéma de la chaîne, rôle de
  chaque fichier, choix (règles toujours + modèle, morceaux de 6 000 caractères, propositions en JSON
  dans `DocumentAnalysis`, empreinte taille + date).

- [ ] **Step 4 : tests complets + vérification données réelles**

```bash
scripts/test.sh
git grep -n -iE "<noms de médecins et de lieux réels de l'utilisateur, à demander/relever localement>" -- . ':!*.lzfse' || echo "rien de réel"
```

- [ ] **Step 5 : commit**

```bash
git add -A
git commit -m "SuiviSanté 1.3 : historique médical par analyse des documents (OCR + IA Apple locale)"
```

- [ ] **Step 6 : livraison** — **demander l'accord de l'utilisateur** avant chaque action visible
  à l'extérieur :
  1. `scripts/make-dmg.sh` → `dist/SuiviSante-1.3.dmg` ;
  2. `scripts/install.sh` (remplace l'app installée ; l'app doit être fermée) ;
  3. avec accord : `git push origin main`, `git tag v1.3 && git push origin v1.3`,
     `gh release create v1.3 dist/SuiviSante-1.3.dmg --title "SuiviSanté 1.3" --notes-file <extrait CHANGELOG>`.
  4. Mettre à jour la mémoire `suivisante-app.md` (version 1.3, ce qui a été livré).
