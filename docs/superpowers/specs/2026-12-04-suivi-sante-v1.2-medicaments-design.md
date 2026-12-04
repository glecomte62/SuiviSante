# SuiviSanté 1.2 — liste des médicaments belges

Date : 2026-12-04

## Objectif

Dans Traitements, proposer les médicaments autorisés en Belgique : saisie assistée, dosage rempli,
principe actif, notice et RCP, statut, alerte de molécule en double.

## Source

Base officielle **SAM v2** (AFMPS, INAMI, CBIP), données ouvertes, export complet public :
`https://www.vas.ehealth.fgov.be/websamcivics/samcivics/download/` (`samv2-full-getLastVersion?xsd=6`
puis `samv2-download?type=FULL&xsd=6&version=N`, zip d'environ 120 Mo). Seul le fichier `AMP-*.xml`
(médicaments réels, ~1,7 Go) est lu, en flux (`unzip -p` → `XMLParser`).

- Un médicament = un élément `Amp` (≈ 20 000, dont ≈ 14 000 autorisés) ; les tailles de boîte (`Ampp`)
  ne sont pas listées.
- Données versionnées (`Data from/to`) : on garde la version valable aujourd'hui, sinon la plus récente.
- Champs : nom, nom complet (`PrescriptionNameFamhp`), forme et voie (premier composant), principes
  actifs (`Type = ACTIVE_SUBSTANCE`) avec dosage, ATC, laboratoire, statut, liens notice/RCP (premier
  conditionnement autorisé qui en a).
- Dosage proposé : celui écrit dans le nom (« 10 mg »), car SAM donne parfois la masse du sel
  (« 10,36 mg »), sinon celui de l'unique principe actif ; suivi de la forme.

## Stockage et mise à jour

- Liste livrée : `SuiviSante/Resources/medicaments-be.lzfse` (JSON compressé LZFSE, ≈ 0,9 Mo),
  régénérée par `scripts/update-medicines.sh`. Données publiques : peut figurer dans le dépôt.
- Mise à jour dans l'app (Traitements > Liste des médicaments, ou Réglages) : téléchargement, lecture,
  écriture dans `~/Library/Application Support/SuiviSante/medicaments-be.lzfse`. Au chargement, la plus
  récente des deux listes est utilisée.

## Traitements

- `Treatment.medicineCode` (code SAM, nil = saisie libre) et `activeSubstances` (copie des principes
  actifs, séparés par des virgules).
- Champ Médicament : suggestions dès 2 caractères (chaque mot doit commencer un mot du nom ou d'un
  principe actif, sans accents) ; autorisés d'abord, puis nom commençant par la recherche, puis
  médicament d'origine avant importations parallèles ; doublons exacts retirés.
- Choix : nom et dosage remplis (le dosage n'est remplacé que s'il est vide ou venait du choix
  précédent) ; fiche avec principe actif, forme, ATC, laboratoire, statut, boutons Notice / RCP, Délier.
- Traitements existants saisis librement : reliés automatiquement si le nom correspond exactement et
  que tous les médicaments de ce nom ont les mêmes principes actifs.
- Alertes : pastille « Retiré du marché » / « Suspendu » sur un traitement en cours ; avertissement
  orange quand deux traitements en cours partagent un principe actif (comparaison sans accents).

## Tests

Extrait XML fictif : version courante, société imbriquée, excipients ignorés, médicament retiré,
dosage, recherche, importations parallèles et doublons, aller-retour de compression, molécules en double.
