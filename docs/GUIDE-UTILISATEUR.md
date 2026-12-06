# Guide d'utilisation de SuiviSanté

SuiviSanté réunit sur votre Mac vos documents médicaux, vos prises de sang, vos vaccinations, vos
traitements, vos mesures, vos rendez-vous et vos praticiens.

> SuiviSanté est un outil personnel d'organisation, **pas un dispositif médical**. Les indications
> « hors normes », « en moins bien » ou « en retard » reprennent les valeurs de référence du laboratoire
> ou des rythmes de rappel indicatifs : elles ne remplacent jamais l'avis de votre médecin.

## Sommaire

1. [Installation et premier lancement](#1-installation-et-premier-lancement)
2. [Le dossier médical et vos données](#2-le-dossier-médical-et-vos-données)
3. [Tableau de bord](#3-tableau-de-bord)
4. [Documents](#4-documents)
5. [Historique médical](#5-historique-médical)
6. [À vérifier](#6-à-vérifier)
7. [Analyses (prises de sang)](#7-analyses-prises-de-sang)
8. [Vaccinations](#8-vaccinations)
9. [Traitements et liste des médicaments belges](#9-traitements-et-liste-des-médicaments-belges)
10. [Mesures et import depuis l'app Santé](#10-mesures-et-import-depuis-lapp-santé)
11. [Rendez-vous et rappels](#11-rendez-vous-et-rappels)
12. [Praticiens](#12-praticiens)
13. [Notifications](#13-notifications)
14. [Confidentialité](#14-confidentialité)
15. [Questions fréquentes](#15-questions-fréquentes)

---

## 1. Installation et premier lancement

1. Ouvrez le fichier `SuiviSante-<version>.dmg` (page *Releases* du dépôt GitHub) et faites glisser
   **SuiviSante** sur le dossier **Applications**.
2. L'app n'est pas enregistrée auprès d'Apple : au premier lancement, macOS refuse de l'ouvrir.
   Cliquez sur **OK**, puis ouvrez **Réglages Système → Confidentialité et sécurité**, section
   *Sécurité*, et cliquez sur **Ouvrir quand même** à côté de « SuiviSante ». Confirmez avec votre mot
   de passe ou Touch ID. Les fois suivantes, l'app s'ouvre normalement.
   (Équivalent en Terminal : `xattr -dr com.apple.quarantine /Applications/SuiviSante.app`.)
3. Acceptez les **notifications** : elles servent aux rendez-vous, rappels et vaccins.
4. Choisissez votre **dossier médical** (voir ci-dessous).

Configuration requise : macOS 27 ou plus récent.

> **Mise à jour importante (1.3).** Le premier lancement de la version 1.3 **met à jour la base de
> données** du dossier `MEDICAL/.suivisante`. **Sauvegardez-la d'abord** : copiez le dossier
> `.suivisante` (Finder : Cmd + Maj + point pour afficher les dossiers cachés). Ensuite, la version 1.2
> peut ne plus pouvoir ouvrir cette base : si un autre Mac utilise le même dossier iCloud, installez
> aussi la 1.3 dessus.

## 2. Le dossier médical et vos données

### Le dossier

Au premier lancement, l'écran **Bienvenue dans SuiviSanté** demande de choisir le dossier où sont
rangés vos documents médicaux, par exemple un dossier `MEDICAL` sur iCloud Drive.

- **Chaque sous-dossier devient une catégorie** (Dentiste, ORL, Prise de sang, Vaccinations…) avec
  une icône choisie d'après son nom :

  | Mots dans le nom du dossier | Icône |
  |---|---|
  | sang, analyse, biologie, labo | goutte rouge (dossier des prises de sang) |
  | gastro, entérologie, digestif, hépato | couvert (fourchette et couteau) |
  | dent, orthodontie | bouche |
  | ORL, oreille, audio | oreille |
  | vaccin | seringue |
  | pharmacie, médicament, ordonnance | pilules |
  | psy… | profil avec cerveau |
  | autisme, TSA, neuro | pièce de puzzle |
  | généraliste, médecin, traitant | stéthoscope |
  | lunettes, ophtalmo, optique, yeux, vue | lunettes |
  | ortho, kiné, ostéo, genou, dos | silhouette qui marche |
  | urgences, hôpital, clinique | trousse de secours |
  | dermato, peau | main |
  | cardio, cœur | cœur |
  | examen, radio, scanner, IRM, imagerie, écho | électrocardiogramme |
  | mutuelle, facture, assurance | euro |
  | autre | dossier gris |

  Clic droit sur une catégorie → **Changer l'icône…** pour choisir un autre symbole et une autre
  couleur (**Par défaut** revient au choix automatique).
- **Les fichiers restent où ils sont.** L'app lit le dossier sans rien déplacer. Un fichier ajouté
  dans le Finder apparaît tout seul dans l'app.
- **Ajouter un document** : faites-le glisser sur une catégorie de la barre latérale ; il est
  **copié** dans le sous-dossier (si un fichier du même nom existe, « (2) » est ajouté au nom).
- **Nouvelle catégorie** : bouton en bas de la barre latérale ; un sous-dossier est créé.
- **Changer de dossier médical** : menu de la barre latérale → **Changer de dossier médical…**.

### Où sont enregistrées vos saisies

Tout ce que vous saisissez (bilans, traitements, mesures, rendez-vous…) est enregistré dans un
sous-dossier caché **`.suivisante`** de votre dossier médical. Si le dossier est sur iCloud Drive,
vos données sont donc sauvegardées et synchronisées avec vos documents.

> ⚠️ **N'ouvrez pas SuiviSanté sur deux Mac en même temps** : la base de données n'est pas prévue
> pour être modifiée simultanément à deux endroits.

Si le dossier devient introuvable (iCloud pas encore synchronisé, disque renommé), l'app l'indique
et propose de le choisir à nouveau. Elle ne supprime jamais vos données.

## 3. Tableau de bord

La page d'accueil résume :

- **Prochains rendez-vous** (les trois suivants) ;
- **Rappels** en retard ou dans les 30 prochains jours ;
- **Dernière prise de sang** : date, nombre de valeurs et valeurs hors normes avec leur référence ;
- **Suivis** : état des thèmes (cholestérol, thyroïde…) avec ce qui va mieux ou moins bien ;
- **Vaccins** : rappels à prévoir ou en retard ;
- **Traitements en cours** ;
- **Mesures** : dernières valeurs (poids, tension…) ;
- **Historique** : les trois derniers événements et le nombre de documents à vérifier ;
- **Derniers documents** ajoutés.

Chaque carte mène à la page correspondante.

## 4. Documents

Cliquez sur une catégorie dans la barre latérale :

- liste des documents, **triés par date** (date du document si vous l'avez indiquée, sinon date de
  modification du fichier) ;
- **recherche** dans les noms de fichiers **et dans le texte des PDF** ;
- **aperçu** du PDF (ou aperçu Quick Look pour les autres formats) ;
- pastille d'**état d'analyse** et bouton **Réanalyser** (↻) sur chaque document (voir « À vérifier ») ;
- boutons **Ouvrir** et **Afficher dans le Finder** ;
- **fiche du document** : date du document, praticien lié, note.

> La fiche est liée au chemin du fichier : si vous renommez ou déplacez le fichier dans le Finder,
> sa date, son praticien et sa note sont perdus.

## 5. Historique médical

Page **Historique médical** (barre latérale) : votre parcours de santé construit à partir de vos
documents, **analysés sur le Mac** par l'IA d'Apple (reconnaissance de texte pour les scans et les
photos, lecture des PDF et des fichiers Word).

- **Frise par année** : opérations, hospitalisations, consultations, examens, diagnostics, urgences,
  vaccinations. Les **antécédents anciens** cités dans un courrier (par exemple « appendicectomie en
  1998 ») y figurent à leur année.
- **Allergies** en tête de page, modifiables.
- **Filtres** par type d'événement.
- **Saisie manuelle** : bouton d'ajout ; la date peut être partielle (année seule, ou mois et année).
  Un événement sans date apparaît comme « Date à compléter ».
- Un événement issu d'un document porte la pastille **détecté** et deux boutons : **Document**
  (ouvre le fichier) et **Réanalyser le document** (↻).
- **Modifier…** ouvre l'événement. Dès que vous modifiez un événement à la main, il devient
  **manuel** : une réanalyse ne le remplace plus jamais.

## 6. À vérifier

Rien n'est enregistré sans votre accord. Après analyse, chaque document apparaît dans **À vérifier**
avec ses **propositions**, toutes cochables et modifiables :

- **événements** de l'historique ;
- **praticien** : *Nouveau praticien*, ou *Existant* (la fiche est alors complétée). Un praticien cité
  dans plusieurs documents n'est créé qu'une fois : les propositions suivantes indiquent « Existant » ;
- **traitements** (reliés à la liste officielle belge), **rappels** et **rendez-vous** (une date précise
  sans heure donne un rendez-vous à 9 h, modifiable ; un délai donne un rappel).

Boutons : **Valider la sélection**, **Réanalyser**, **Ignorer ce document**. La mention « analyse
simplifiée » ou « texte lu par OCR » s'affiche quand c'est le cas.

### Lancer et suivre les analyses

- Les **nouveaux documents** sont analysés automatiquement (désactivable dans **Réglages**, où
  s'affiche aussi l'état de l'IA d'Apple).
- **Analyser tout le dossier** se trouve en haut de la page **À vérifier** (pas dans Réglages) :
  il traite les documents sans analyse ou modifiés depuis, avec une progression (« 12/32 ») et un
  bouton **Arrêter**.
- Dans la liste des documents d'une catégorie, une pastille indique l'état : *En cours…*,
  *À vérifier*, *Validé*, *Ignoré*, *Échec*.
- **Réanalyser un seul document** : bouton ↻ dans la liste des documents, bouton **Réanalyser** dans
  l'en-tête de la fiche du document, ou bouton **Réanalyser le document** sur un événement de
  l'historique.

### Réanalyser sans doublon

Quand une réanalyse trouve une **autre date** pour un événement déjà créé à partir du même
document, elle la propose comme **correction** : la ligne affiche « Corrige l'événement existant
(date : …) » et remplace la date après validation, au lieu de créer un doublon. Les événements que
vous avez modifiés à la main sont **manuels** et ne sont jamais écrasés.

### Échecs

Un document dont l'analyse a échoué est listé sous **Échecs** avec le motif. **Réessayer** relance
l'analyse ; **Ignorer** l'écarte de la file.

### Sans Apple Intelligence

Si l'IA d'Apple n'est pas disponible, l'analyse est **simplifiée** (règles fixes : dates, auteurs,
spécialités…). Quand elle redevient disponible, **Réanalyser avec l'IA** relance les documents
analysés en mode simplifié.

## 7. Analyses (prises de sang)

### Importer un compte-rendu

- Les PDF du dossier des prises de sang (nom contenant *sang*, *analyse*, *biologie* ou *labo*) qui
  n'ont pas encore été importés sont signalés par un bandeau **« N nouveaux bilans à importer »**.
- Vous pouvez aussi utiliser **Importer un compte-rendu PDF…** ou **Saisir un bilan à la main…**.
- L'app lit le texte du PDF : nom de l'analyse, valeur, unité, valeurs de référence, catégorie
  (ex. « Bilan lipidique »), date du prélèvement et laboratoire.
- **Écran de vérification** avant d'enregistrer : chaque ligne est modifiable et peut être décochée ;
  la date du prélèvement est modifiable ; **Ajouter une ligne** pour compléter.
- Un PDF scanné (sans texte) donne le message « Aucune valeur reconnue dans ce document » : saisissez
  alors les valeurs à la main.
- Un même PDF ne peut pas être importé deux fois.

### L'historique (antériorités)

Les comptes-rendus indiquent souvent la valeur précédente de chaque analyse (colonne
« Antériorités »). Avec la case **Importer aussi l'historique (colonne Précédent)**, cochée par
défaut, ces anciennes valeurs sont enregistrées à leur propre date :

- elles forment un bilan marqué **Historique** s'il n'existe pas encore de bilan à cette date ;
- une valeur déjà enregistrée n'est jamais écrasée par une antériorité ;
- si vous importez plus tard le vrai compte-rendu de cette date, le bilan « Historique » est complété
  et remplacé par les valeurs du PDF.

Sur les courbes, les valeurs historiques sont dessinées par des **points creux**.

### Les quatre onglets

- **Thèmes** : vos analyses regroupées par sujet — *Cholestérol*, *Glycémie*, *Inflammation*,
  *Fer & anémie*, *Thyroïde*, *Reins*, *Foie*, *Numération sanguine*, *Vitamines*. Chaque carte indique
  le nombre de valeurs hors normes et l'évolution de chaque analyse **depuis le premier bilan** :
  - **en mieux** : la valeur se rapproche des normes ou y revient — ou, pour une analyse qui n'a
    qu'un plafond (ex. LDL « < 116 »), elle baisse ;
  - **en moins bien** : l'inverse ;
  - **stable** : variation de moins de 2 %, ou valeur restée dans la zone normale aux deux dates.

  La page d'un thème montre une petite courbe par analyse ; celle du cholestérol superpose les
  courbes et calcule le **rapport cholestérol total / HDL** (repère indicatif courant : moins de 5).
- **Marqueurs** : toutes les analyses par catégorie avec leur dernière valeur et une pastille verte
  ou rouge ; option **Hors normes uniquement**. Un clic ouvre la **courbe** avec la zone normale en
  vert et les points hors normes en rouge.
- **Bilans** : la liste des prises de sang (date, nombre de valeurs, nombre hors normes), avec
  **Ouvrir le PDF** et **Supprimer** (le fichier PDF n'est pas supprimé et peut être réimporté).
- **Tableau** : comparaison de toutes les analyses (en lignes) sur tous les bilans (en colonnes).

## 8. Vaccinations

- **Certificats** : les PDF du dossier dont le nom contient *vaccin* sont signalés
  (« N certificats à analyser »). **Analyser** lit le vaccin, le numéro de lot et la date ; vous
  vérifiez avant d'enregistrer. Les doses déjà présentes sont signalées « déjà enregistrée ».
- **Nouvelle vaccination** pour une saisie manuelle (maladie, vaccin, date, lot, notes).
- **Une carte par maladie** avec la dernière dose, le prochain rappel et un statut :
  **à jour**, **à prévoir** (rappel dans les 60 jours), **en retard**, ou *pas de rappel*.
- **Rythmes de rappel proposés** (indicatifs, modifiables dans le menu **Rappel** de chaque carte) :
  - grippe : chaque automne (rappel au 15 octobre de l'année suivant la dose) ;
  - tétanos-diphtérie-polio : tous les 10 ans ;
  - autres (COVID-19, hépatites, pneumocoque, zona, ROR, méningocoque, HPV, fièvre jaune,
    encéphalite à tiques, rage…) : aucun rappel par défaut, à régler avec votre médecin.
- Une **notification** est envoyée le jour du rappel à 9 h.

## 9. Traitements et liste des médicaments belges

### Saisir un traitement

**Nouveau traitement** ouvre la fiche : médicament, dosage, fréquence, début, fin (facultative),
prescripteur, notes. Un traitement sans date de fin, ou dont la fin est à venir, est **en cours** ;
les autres passent dans **Terminés**.

### La liste officielle des médicaments

Le champ **Médicament** propose les médicaments de la base officielle belge **SAM** (AFMPS, INAMI),
environ 20 000 médicaments dont près de 14 000 autorisés :

- tapez au moins deux lettres du **nom** ou du **principe actif** (« dafalgan », « paracetamol
  codeine », « atorvastatine »…) ; les accents et majuscules sont ignorés ;
- les médicaments autorisés apparaissent d'abord, et le médicament d'origine avant ses importations
  parallèles (celles dont le nom porte un importateur entre parenthèses) ;
- en choisissant une suggestion, le **nom** et le **dosage** sont remplis (ex. « 1 g — comprimé
  effervescent ») ;
- un encadré affiche le **principe actif** et son dosage, la **forme**, le **code ATC**, le
  **laboratoire** et le **statut**, avec les boutons **Notice** (notice pour le patient) et **RCP**
  (résumé des caractéristiques du produit) qui ouvrent les documents officiels de l'AFMPS ;
- **Délier** retire le lien avec la liste (le traitement redevient une saisie libre) ;
- vous pouvez toujours écrire librement un médicament absent de la liste.

Les traitements saisis avant cette fonction sont **reliés automatiquement** quand leur nom correspond
exactement à un médicament de la liste. Sinon, ouvrez la fiche et choisissez le médicament dans les
suggestions.

> Le dosage proposé est celui écrit dans le nom du médicament (« 10 mg ») : la base officielle donne
> parfois la masse du sel (« atorvastatine calcique 10,36 mg »), visible dans l'encadré.

### Alertes

- **Retiré du marché** (rouge) ou **Suspendu** (orange) : pastille sur un traitement en cours dont le
  médicament n'est plus autorisé en Belgique.
- **Même principe actif** : avertissement orange quand deux traitements en cours contiennent la même
  molécule (par exemple deux médicaments au paracétamol), dans la liste et dans la fiche.

L'app ne vérifie pas les interactions entre molécules différentes : demandez à votre pharmacien.

### Mettre à jour la liste

La liste est livrée avec l'app. Pour la mettre à jour : **Traitements → Liste des médicaments →
Mettre à jour la liste** (ou menu **SuiviSante → Réglages…**). L'app télécharge la base officielle
(environ 120 Mo), la lit (une à deux minutes) et garde la liste à jour dans
`~/Library/Application Support/SuiviSante/`. La date de la base utilisée est affichée.

## 10. Mesures et import depuis l'app Santé

### Mesures

- Types prévus au départ : **Poids** (kg), **Tension systolique** et **diastolique** (mmHg),
  **Fréquence cardiaque** (bpm). **Nouveau type de mesure** pour en créer d'autres (nom, unité,
  symbole, couleur), **Modifier le type…** pour les changer.
- **Nouvelle mesure** : date, valeur, note.
- Pour chaque type : **courbe** sur **3 mois**, **1 an** ou **tout**, dernière valeur, moyenne et
  minimum–maximum de la période ; les pas sont affichés en barres par jour.
- **Afficher les N valeurs** pour voir, modifier ou supprimer chaque mesure.

### Importer depuis l'app Santé de l'iPhone

Le Mac n'a pas d'app Santé : on passe par l'export de l'iPhone.

1. Sur l'iPhone, ouvrez **Santé**, touchez votre **photo** en haut à droite.
2. Touchez **Exporter toutes les données de santé**, puis **Exporter**.
3. Envoyez le fichier `.zip` sur le Mac (AirDrop, iCloud Drive…).
4. Dans SuiviSanté : **Mesures → Importer depuis Santé…** et choisissez le fichier.
5. L'app affiche, pour chaque type reconnu, le nombre de valeurs et la période ; cochez ce que vous
   voulez importer (option **Seulement depuis le …** pour limiter la période), puis **Importer**.

Types reconnus : poids, température, tension systolique et diastolique, fréquence cardiaque au repos,
saturation en oxygène, glycémie capillaire, taille, masse grasse, pas (total par jour).

Un nouvel export plus tard **n'ajoute que les nouvelles valeurs** : vous pouvez réimporter sans
créer de doublons. Un gros export peut prendre une minute à lire.

## 11. Rendez-vous et rappels

- **Rendez-vous** : date et heure, praticien, motif, lieu, notes, case **Effectué**.
- **Rappels** : intitulé (ex. « Vaccin grippe », « Prise de sang de contrôle », « Détartrage »),
  prochaine échéance, **répétition** (aucune, tous les N jours, mois ou ans), praticien, case
  **Actif**. Le bouton **Fait** calcule automatiquement la prochaine échéance (ou désactive un rappel
  sans répétition).

## 12. Praticiens

Fiche par praticien : nom, spécialité, téléphone, email, adresse, notes, événements de l'historique. Les praticiens peuvent être
liés aux documents, rendez-vous, rappels et traitements (prescripteur) ; la fiche d'un praticien
liste les documents qui lui sont liés.

## 13. Notifications

| Quoi | Quand |
|---|---|
| Rendez-vous | la veille à 9 h |
| Rappel | le jour de l'échéance à 9 h |
| Rappel de vaccin | le jour du rappel à 9 h |

Les notifications se règlent dans **Réglages Système → Notifications → SuiviSante**.

## 14. Confidentialité

- Vos données restent dans votre dossier médical, sur votre Mac (et sur iCloud Drive si le dossier
  s'y trouve). **Rien n'est envoyé sur Internet.**
- La seule connexion de l'app est la mise à jour de la liste des médicaments, qui **télécharge** la
  base publique sans rien transmettre.
- L'analyse des documents (lecture des scans, IA d'Apple) se fait **sur le Mac** : aucun texte ne le quitte.
- Le code source est public ; il ne contient aucune donnée personnelle.

## 15. Questions fréquentes

**Une date d'événement est fausse.** Réanalysez le document (↻) : la date corrigée est proposée comme
« Corrige l'événement existant ». Ou modifiez l'événement à la main (il devient manuel).

**L'analyse d'un document a échoué.** Page À vérifier, section Échecs : **Réessayer** ou **Ignorer**.

**Une valeur de prise de sang est mal lue.** Corrigez-la dans l'écran de vérification avant
d'enregistrer. Après coup : supprimez le bilan (onglet Bilans) et réimportez le PDF.

**Mon compte-rendu n'est pas reconnu.** Le lecteur est calé sur la mise en page des comptes-rendus
habituels (une ligne par analyse : nom, valeur, unité, références, antériorité). Un PDF scanné n'a
pas de texte : saisissez le bilan à la main.

**J'ai renommé un fichier et sa note a disparu.** Les fiches de documents sont liées au chemin du
fichier ; c'est une limite connue.

**Un médicament n'est pas dans la liste.** Écrivez-le librement, ou mettez la liste à jour.

**Le statut d'un vaccin me paraît faux.** Vérifiez la date de la dernière dose et le rythme choisi
dans le menu **Rappel** de la carte ; les rythmes proposés sont indicatifs.

**Je change de Mac.** Installez l'app sur le nouveau Mac et choisissez le même dossier médical
(iCloud Drive) : toutes vos données y sont. Fermez l'app sur l'ancien Mac.
