# SuiviSanté 1.3 — historique médical par analyse des documents

Date : 2026-12-06

## Objectif

Lire tous les documents du dossier MEDICAL (y compris scans et photos), en comprendre le contenu
avec l'IA d'Apple **sur le Mac**, et proposer d'alimenter la base : chronologie des événements de
santé (opérations, hospitalisations, consultations, examens, diagnostics, allergies, y compris des
antécédents anciens cités dans un courrier récent), praticiens (création ou complément de fiche),
traitements, rendez-vous et rappels. Rien n'entre dans la base sans validation de l'utilisateur.

## Hors périmètre

- Envoi de données à un service externe (aucune API distante).
- Remplacement des importeurs existants : PRISE DE SANG (`LabReportParser`) et VACCINATIONS
  (`Vaccines`) gardent leur import dédié ; l'analyse générale leur ajoute seulement un événement
  dans la chronologie.
- Analyse des fichiers hors du dossier MEDICAL.

## Chaîne d'analyse

```
fichier ─► DocumentReader ─► texte ─► DocumentAnalyzer ─► ExtractedDocument
        ─► ProposalMatcher (base existante) ─► propositions ─► file « À vérifier » ─► ProposalApplier
```

### 1. `Services/DocumentReader.swift` — texte d'un fichier

- PDF : texte de PDFKit (`PDFTextExtractor`) ; si moins de 50 caractères utiles sur une page,
  cette page est rendue en image et passée à l'OCR.
- Images (`jpg`, `jpeg`, `png`, `heic`, `tiff`) : OCR.
- `docx` : texte via `NSAttributedString` (type `.officeOpenXML`).
- OCR : Vision `RecognizeTextRequest`, niveau précis, langues `fr-FR` puis `nl-BE`, `en-US`,
  correction linguistique activée.
- Retour : `ReadResult { text: String, usedOCR: Bool }`. Fichier illisible → erreur typée.

### 2. `Services/DocumentAnalyzer.swift` — compréhension

Protocole `DocumentUnderstanding { func analyze(text:fileName:category:) async throws -> ExtractedDocument }`
avec deux implémentations :

- **`AppleModelAnalyzer`** (FoundationModels, `SystemLanguageModel.default`) : session avec
  instructions en français, génération guidée (`@Generable`) vers la structure ci-dessous.
  Le nom du fichier et la catégorie (sous-dossier) sont fournis comme indices.
  Texte trop long pour la fenêtre du modèle → découpage en morceaux (par pages puis paragraphes),
  une analyse par morceau, fusion par `ExtractionMerger` (logique pure).
- **`RuleBasedAnalyzer`** (secours, logique pure) : dates (`jj/mm/aaaa`, `jj mois aaaa`,
  `mois aaaa`, `en aaaa`), « Dr / Docteur / Prof. Nom », spécialité par mots-clés et par
  catégorie du dossier, type de document par mots-clés (« compte-rendu opératoire »,
  « ordonnance », « hospitalisation », « urgences »…). Pas de résumé ni de médicaments.

Choix : `AppleModelAnalyzer` si `SystemLanguageModel.default.availability == .available`, sinon
`RuleBasedAnalyzer` et l'analyse est marquée « simplifiée ».

Structure extraite (`ExtractedDocument`, `Codable`, `Sendable`) :

- `documentKind` : compte-rendu opératoire, compte-rendu de consultation, lettre, ordonnance,
  résultat d'examen, hospitalisation, urgences, certificat, facture, autre ;
- `documentDate` : `PartialDate?` ;
- `author` : `ExtractedPractitioner?` (nom, spécialité, adresse, téléphone, email) ;
- `otherPractitioners` : `[ExtractedPractitioner]` (destinataire, médecin traitant cité) ;
- `events` : `[ExtractedEvent]` (type, date partielle, titre court, détail) — le document lui-même
  donne un événement ; les antécédents cités en donnent d'autres ;
- `allergies` : `[String]` ;
- `medications` : `[ExtractedMedication]` (nom, dosage, posologie, durée) ;
- `followUps` : `[ExtractedFollowUp]` (motif, date précise ou délai « dans 6 mois ») ;
- `summary` : 2 à 3 phrases.

`PartialDate { year: Int, month: Int?, day: Int? }` : précision jour, mois ou année ; tri et
affichage selon la précision (« 2005 », « mars 2019 », « 12 mars 2019 »). Jamais de valeur
inventée : sans date dans le texte, on prend celle du nom de fichier (motif `aaaa-mm-jj`,
`jj-mm-aaaa`, `aaaammjj`) ; sinon la date reste vide et l'événement est marqué « date à compléter ».

### 3. `Logic/ProposalMatcher.swift` — rapprochement (pur, testé)

- Praticien : clé normalisée (`TextNormalizer` : sans accents, minuscules, sans « dr », « docteur »,
  « prof », ponctuation), comparaison insensible à l'ordre nom/prénom. Correspondance trouvée →
  proposition « compléter » limitée aux champs vides de la fiche existante ; sinon « nouveau ».
- Médicament : `MedicineCatalog` existant (meilleure correspondance sur le nom) → code et
  principes actifs remplis ; ignoré si un traitement en cours porte déjà ce nom.
- Événement : ignoré si un `HealthEvent` existe avec même type, même date (à la précision la plus
  faible des deux) et titre proche.
- Allergie : ignorée si déjà présente.
- Suivi : délai converti en date à partir de la date du document ; proposé comme `Reminder`
  (délai) ou `Appointment` (date et heure précises).

### 4. `Logic/ProposalApplier.swift` — validation

Applique les propositions cochées dans un `ModelContext` : crée ou complète `Practitioner`, crée
`HealthEvent`, `Treatment`, `Reminder`, `Appointment` reliés au praticien et au document ; met à
jour `DocumentInfo` (date, praticien) ; passe l'analyse à l'état « validé ». Un praticien créé dans
la même validation est réutilisé par les autres propositions.

### Déclenchement — `Services/AnalysisQueue.swift`

- Bouton **Analyser tout le dossier** (vue À vérifier et Réglages) : documents sans analyse ou dont
  l'empreinte a changé. Tâche en arrière-plan, un document à la fois, progression « 12/32 »,
  bouton Arrêter.
- Nouveau fichier détecté par la surveillance du dossier (`MedicalFolder`) → mis en file
  automatiquement (réglage « Analyser les nouveaux documents », activé par défaut).
- **Réanalyser** sur un document (menu contextuel et vue À vérifier), et **Réanalyser avec l'IA**
  pour toutes les analyses simplifiées quand le modèle devient disponible.
- Catégories PRISE DE SANG et VACCINATIONS : un seul événement (examen / vaccination) est proposé,
  pas de traitements ni de suivis.

## Données (`Models.swift`)

```swift
@Model final class HealthEvent {
    var kindRaw: String          // HealthEventKind
    var year: Int?; var month: Int?; var day: Int?  // PartialDate ; nil = date à compléter
    var title: String
    var summary: String = ""
    var documentPath: String?
    var origin: String = "manual" // manual | detected
    var practitioner: Practitioner?
}

@Model final class DocumentAnalysis {
    @Attribute(.unique) var relativePath: String
    var stateRaw: String         // pending | validated | ignored | failed
    var analyzedAt: Date
    var engine: String           // apple | rules
    var fingerprint: String      // taille + date de modification
    var failureReason: String = ""
    var usedOCR: Bool = false
    var proposalsData: Data      // [Proposal] encodé en JSON
}
```

`HealthEventKind` : opération, hospitalisation, consultation, examen, diagnostic, allergie,
urgence, vaccination, autre (icône et couleur par type). `Proposal` (`Codable`) : identifiant,
`selected`, et un cas parmi `event`, `practitioner(new|complete)`, `treatment`, `reminder`,
`appointment`, avec les champs modifiables. Les deux modèles sont ajoutés à `SchemaModels.all`
(migration légère SwiftData : nouveaux modèles uniquement).

## Écrans

- **Historique médical** (barre latérale, après Tableau de bord) : bandeau « Allergies » en tête ;
  frise par année décroissante, une carte en relief par événement (icône du type, date selon sa
  précision, praticien, résumé, bouton Ouvrir le document) ; filtres type et praticien ; bouton +
  pour une saisie manuelle ; édition et suppression d'un événement.
- **À vérifier** (barre latérale, badge = nombre en attente) : liste des documents à gauche ;
  au centre l'aperçu PDF ou image ; à droite les propositions groupées (Événements, Praticien,
  Traitements, Suivis), chacune cochable et éditable. Praticien : « existant : Dr X » ou
  « nouveau », menu pour rattacher à un autre praticien. Bas : **Valider la sélection**,
  **Ignorer ce document**. Mention « analyse simplifiée » ou « texte lu par OCR » si c'est le cas.
  Échecs listés à part avec le motif.
- **Tableau de bord** : carte Historique (3 derniers événements, nombre à vérifier).
- **Praticiens** : section « Événements » dans la fiche.
- **Réglages** : « Analyser les nouveaux documents », bouton Analyser tout le dossier, état du
  modèle d'Apple (disponible / désactivé / en téléchargement).

## Erreurs

| Cas | Comportement |
|---|---|
| Modèle d'Apple indisponible | règles fixes, analyse « simplifiée », réanalyse possible plus tard |
| Texte trop long | découpage et fusion |
| Refus ou erreur du modèle sur un morceau | morceau analysé par les règles, analyse « simplifiée » |
| OCR vide, fichier corrompu | état « échec » avec motif, document toujours consultable |
| Date introuvable | date du nom de fichier, sinon « date à compléter » |
| Fichier supprimé après analyse | analyse retirée de la file au prochain scan |

## Confidentialité

Tout est local : Vision et FoundationModels fonctionnent hors ligne. Les propositions sont
stockées dans la base existante (`MEDICAL/.suivisante/`). Aucun texte de document dans les
journaux.

## Tests

Dépôt public : uniquement des données **fictives**, générées par les tests (aucun extrait réel).

- `PartialDateTests` : analyse (« en 2005 », « mars 2019 », « 12/03/2019 »), tri, affichage, date
  du nom de fichier.
- `RuleBasedAnalyzerTests` : faux compte-rendu opératoire, fausse ordonnance, faux courrier.
- `ProposalMatcherTests` : praticiens (accents, « Dr », ordre nom/prénom), médicaments, événements
  et allergies déjà présents, conversion des délais.
- `ExtractionMergerTests` : fusion et dédoublonnage des morceaux.
- `ProposalApplierTests` : base en mémoire, validation → bons objets et liens, praticien créé
  réutilisé.
- `DocumentReaderTests` : PDF fictif avec texte ; image générée (texte dessiné) lue par OCR ; docx.
- `AppleModelAnalyzerTests` (intégration, ignoré si le modèle est indisponible) : document fictif.
- Essai réel sur une **copie** du dossier MEDICAL, jamais sur l'original.

## Livraison

Version 1.3 : guide utilisateur, documentation technique, CHANGELOG, .dmg et release GitHub.
Vérifier avec `git grep` qu'aucune donnée réelle n'est committée avant chaque push.

## Ajustements après prototypes (06/12)

- Les règles fixes tournent **toujours** et complètent les champs vides du modèle d'Apple (le modèle
  a manqué le nom du médecin sur un courrier d'essai).
- Fenêtre du modèle : 8 192 jetons → morceaux de 6 000 caractères au plus.
- Date précise sans heure → rendez-vous à 9 h (modifiable) ; délai → rappel.
- Réglages : interrupteur et état du modèle ; « Analyser tout le dossier » est dans la vue À vérifier.
