# SuiviSanté v1.1 — vaccinations, suivis thématiques, import Santé

Date : 2026-12-04. Complète la spec v1 (`2026-12-04-suivi-sante-design.md`). Mêmes contraintes :
aucune donnée réelle dans le dépôt public, fixtures fictives.

## 1. Carnet de vaccination

- Modèle `Vaccination` : target (clé de `VaccineTarget`), vaccineName, date, lot, notes,
  practitioner?, documentPath?.
- `VaccineTarget` (catalogue en dur) : clé, libellé, symbole, mots-clés de détection, rappel par défaut.
  - grippe : rappel annuel « saisonnier » → échéance = 15 octobre de l'année suivant la dose
    (si la dose est faite après le 15/10 de l'année N, échéance 15/10/N+1) ;
  - covid (COVID-19), dtp (Tétanos-diphtérie-polio, 10 ans), hepatite_b, hepatite_a, pneumocoque,
    zona, ror, meningocoque, hpv, fievre_jaune, encephalite (tique), rage, autre : sans rappel par
    défaut sauf dtp.
  - Intervalle modifiable par maladie (`UserDefaults`, clé `vaccineIntervals`, valeur `Recurrence`
    encodée kind/value ; « saisonnier » réservé à la grippe).
- Statut (`VaccineStatus`, pur) : dernière dose, prochaine échéance, état `upToDate` /
  `dueSoon` (≤ 60 j) / `overdue` / `noBooster`.
- `VaccinationTextParser` (pur) : pour chaque ligne contenant un mot-clé d'une cible et une date
  JJ/MM/AA(AA) → `ParsedVaccination(target, vaccineName, lot?, date)`. vaccineName = mot-clé de
  marque trouvé (Influvac, Comirnaty…) sinon libellé de la cible. Lot : jeton alphanumérique court
  (2–12 car., contient un chiffre) situé entre le nom et la date, hors date. Lignes de date
  d'en-tête/pied (« Date du certificat », « Situation en date », « Né(e) le ») ignorées.
- Dossier de vaccinations = catégorie dont le nom contient « vaccin ». Bandeau « N documents à
  analyser » pour les PDF non encore analysés (`Vaccination.documentPath`, ou marqués « analysé »
  via `UserDefaults` `scannedVaccinationDocs` quand rien n'y a été retenu). Écran de vérification ;
  doublons (même cible + même jour) ignorés.
- Notifications : le jour de l'échéance à 9 h pour chaque cible avec rappel.
- Vue « Vaccinations » (barre latérale) : cartes par maladie (statut, dernière dose, prochaine), liste
  chronologique, ajout/modification, réglage de l'intervalle. Carte « Vaccins » au tableau de bord.

## 2. Suivis thématiques

- `LabTheme` (catalogue) : id, titre, symbole, couleur, motifs (sous-chaînes de clé normalisée de
  marqueur), `sameUnitChart` (Bool). Thèmes : lipides (cholesterol, hdl, ldl, triglycerides),
  glycemie (glycemie, hba1c, hemoglobine glyquee), inflammation (crp, vs , vitesse de sedimentation,
  fibrinogene), fer (fer, ferritine, transferrine, coefficient de saturation, hemoglobine sauf
  glyquée, vitamine b12, folate), thyroide (tsh, t4, t3), reins (creatinine, debit filt, dfg, uree,
  acide urique, sodium, potassium, chlore), foie (got, gpt, gamma, phosphatases, bilirubine),
  numeration (globules, plaquettes, hematocrite, volume, moyenne corpus, conc corpus, indice
  distribution, neutro, lympho, mono, eosino, baso), vitamines (vitamine). Un marqueur peut
  appartenir à plusieurs thèmes ; la règle d'exclusion « hemoglobine » vs « glyquee » est explicite.
- `TrendEvaluator` (pur) : delta premier→dernier, et sens : `improving` / `worsening` / `stable`.
  Borne haute seule → baisse = mieux ; basse seule → hausse = mieux ; intervalle → distance au
  centre qui diminue = mieux ; |delta| < 2 % de la valeur → stable.
- Ratio cholestérol total / HDL par bilan (repère indicatif < 5), affiché dans le thème lipides.
- Analyses : onglet « Thèmes » (grille de cartes : nb hors normes au dernier bilan, tendance) →
  détail : graphique combiné (thème lipides) + petits graphiques par marqueur avec delta.
- Tableau de bord : carte « Suivis » (thèmes ayant des données).

## 3. Import de l'export de l'app Santé (iPhone)

- HealthKit direct impossible (pas d'app Santé sur Mac, compte développeur nécessaire) → import de
  `export.zip` / `export.xml`.
- `HealthExportParser` (pur, `XMLParser` en flux, sur un `InputStream`) : lit les éléments `Record`
  (type, unit, value, startDate). Agrégation dans `HealthImportSummary` :
  - mappés : BodyMass (kg ; lb ×0.45359237), BodyTemperature (°C ; degF → (F−32)×5/9),
    BloodPressureSystolic/Diastolic (mmHg), RestingHeartRate (count/min), OxygenSaturation
    (%, valeur ×100 si ≤ 1), BloodGlucose (mg/dL ; mmol/L ×18.016), Height (cm ; m ×100 ;
    ft ×30.48 ; in ×2.54), BodyFatPercentage (%, ×100 si ≤ 1), StepCount (somme par jour et par
    source, puis maximum des sources du jour) ;
  - autres types ignorés.
- `MeasureType.healthKey` (String?) relie un type de mesure à un type Santé ; types créés à
  l'import s'ils n'existent pas (les types par défaut Poids/Tension/FC reçoivent leur clé).
- `Measure.sourceID` (String?) : `health:<clé>:<date ISO à la seconde>` (pas :
  `health:steps:<jour>`), pour ne rien importer deux fois ; pas d'un jour déjà présent → valeur mise
  à jour si plus grande.
- Écran d'import : choix du fichier, analyse en tâche de fond avec indicateur, résumé par type
  (nombre, période), cases à cocher, bouton Importer, compte rendu (ajoutées / déjà présentes).
- Mesures : sélecteur de période (3 mois / 1 an / tout) ; graphique en barres pour les pas.

## Tests

VaccinationTextParser (deux formats fictifs), VaccineStatus (saisonnier, 10 ans, aucun rappel,
statuts), LabTheme (appartenance, hémoglobine glyquée), TrendEvaluator (trois cas de bornes),
HealthExportParser (XML fictif : conversions, pas multi-sources, types ignorés),
HealthImporter (déduplication au ré-import).
