import Foundation

/// Extraction de secours, sans IA : type par mots-clés, date, auteur « Dr … », coordonnées.
/// Toujours exécutée ; complète ce que le modèle d'Apple n'a pas trouvé.
enum RuleBasedAnalyzer {
    /// Mots-clés forts : valables n'importe où dans le texte.
    private static let strongKeywords: [(DocumentKind, [String])] = [
        (.surgeryReport, ["compte rendu operatoire", "protocole operatoire", "rapport operatoire"]),
        (.hospitalization, ["lettre de sortie"]),
        (.emergency, ["passage aux urgences", "admis aux urgences", "compte rendu des urgences"]),
        (.certificate, ["certificat"]),
        (.invoice, ["facture", "note d honoraires", "attestation de soins"]),
    ]

    /// Mots-clés faibles : seulement dans les 300 premiers caractères (en-tête du document).
    private static let weakKeywords: [(DocumentKind, [String])] = [
        (.hospitalization, ["hospitalisation"]),
        (.prescription, ["ordonnance", "prescription"]),
        (.examResult, ["radiographie", "echographie", "irm", "scanner", "resultat", "protocole d examen"]),
        (.consultationReport, ["consultation"]),
    ]

    private static let letterKeywords = ["cher confrere", "chere consoeur", "chere collegue", "cher collegue"]

    private static let categoryKinds: [(String, DocumentKind)] = [
        ("urgence", .emergency), ("prise de sang", .examResult), ("demande examen", .examResult),
        ("pharmacie", .prescription), ("vaccin", .certificate),
    ]

    /// Spécialité déduite du nom de catégorie (clé normalisée contenue dans le nom).
    static let categorySpecialties: [(String, String)] = [
        ("generaliste", "Médecin généraliste"), ("dentiste", "Dentiste"), ("dermato", "Dermatologue"),
        ("orl ", "ORL"), ("orthodont", "Orthodontiste"), ("orthophon", "Orthophoniste"),
        ("ortho", "Orthopédiste"), ("psychiatre", "Psychiatre"), ("psycholog", "Psychologue"),
        ("cardio", "Cardiologue"), ("ophtalmo", "Ophtalmologue"), ("lunette", "Ophtalmologue"),
        ("kine", "Kinésithérapeute"), ("gyneco", "Gynécologue"), ("pediatre", "Pédiatre"),
        ("gastro", "Gastro-entérologue"),
    ]

    private static let specialtyWords: [(String, String)] = [
        ("chirurgien", "Chirurgien"), ("cardiologue", "Cardiologue"), ("dermatologue", "Dermatologue"),
        ("generaliste", "Médecin généraliste"), ("radiologue", "Radiologue"), ("ophtalmologue", "Ophtalmologue"),
        ("psychiatre", "Psychiatre"), ("orthopediste", "Orthopédiste"), ("gastro enterologue", "Gastro-entérologue"),
        ("neurologue", "Neurologue"), ("pneumologue", "Pneumologue"), ("urologue", "Urologue"),
    ]

    private static let recipientMarkers: Set<String> = [
        "cher", "chere", "au", "aux", "copie", "cc", "attention", "traitant", "destinataire",
    ]
    private static let recipientBigrams: Set<String> = [
        "adresse par", "envoye par", "refere par", "demande par", "prescrit par",
    ]
    private static let nameStopWords: Set<String> = {
        var set: Set<String> = ["tel", "gsm", "inami", "cabinet", "service", "clinique", "hopital", "cordialement", "medecin", "specialiste"]
        for (word, _) in specialtyWords { set.formUnion(word.split(separator: " ").map(String.init)) }
        return set
    }()
    private static let particles: Set<String> = ["de", "du", "van", "von", "der", "den", "le", "la"]

    private static let authorRegex: NSRegularExpression = {
        let tok = #"(?:[A-ZÀ-Ý]\.|[A-ZÀ-Ý][\p{L}'’-]+)"#
        let part = "(?:de|du|van|von|der|den|le|la)"
        let title = #"(?i:\b(?:(?:prof(?:esseur)?\.?[ \t]+)?(?:dr|docteur)|prof(?:esseur)?)\b\.?)"#
        return try! NSRegularExpression(pattern: "\(title)[ \t]+(\(tok)(?:[ \t]+(?:\(tok)|\(part)(?=[ \t]+[A-ZÀ-Ý]))){0,3})")
    }()
    private static let phoneRegex = try! NSRegularExpression(
        pattern: #"(?<![0-9A-Za-z])(?:\+32|\+33|0)[0-9](?:[ ./-]?[0-9]{2,3}){3,4}(?![0-9])"#)
    private static let emailRegex = try! NSRegularExpression(pattern: #"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}"#,
                                                             options: .caseInsensitive)
    private static let dateShape = try! NSRegularExpression(pattern: #"^[0-9]{2}[./ -][0-9]{2}[./ -][0-9]{2,4}$"#)
    private static let embeddedDates = [
        try! NSRegularExpression(pattern: #"[0-9]{2}[./ -][0-9]{2}[./ -](?:19|20)[0-9]{2}"#),
        try! NSRegularExpression(pattern: #"(?<![0-9])(?<![0-9][./-])[0-9]{2}[./-][0-9]{2}[./-][0-9]{2}(?![0-9]|[./-][0-9])"#),
    ]
    private static let bornRegex = try! NSRegularExpression(pattern: #"\bnée?[ \t]+le\b"#, options: .caseInsensitive)
    private static let companyShape = try! NSRegularExpression(pattern: #"^0[0-9]{3}[./ -][0-9]{3}[./ -][0-9]{3}$"#)

    // MARK: - Point d'entrée

    static func analyze(text: String, fileName: String, category: String) -> ExtractedDocument {
        let key = TextNormalizer.key(text)
        let catKey = TextNormalizer.key(category)
        var doc = ExtractedDocument()
        doc.kind = detectKind(key: key, catKey: catKey)
        doc.date = PartialDate.first(in: withoutBirthLines(text)) ?? PartialDate.fromFileName(fileName)
        if let found = findAuthor(in: text) {
            var p = ExtractedPractitioner(name: found.name)
            p.specialty = findSpecialty(in: text, from: found.location) ?? categorySpecialty(catKey) ?? ""
            p.phone = findPhone(in: text, near: found.end) ?? ""
            p.email = pickNear(matches(emailRegex, in: text), after: found.end) ?? ""
            doc.author = p
        }
        let eventKind: HealthEventKind = hasWordPrefix(catKey, "vaccin") ? .vaccination : doc.kind.eventKind
        let title = [eventKind.label, doc.author?.specialty ?? ""].filter { !$0.isEmpty }.joined(separator: " — ")
        doc.events = [ExtractedEvent(kind: eventKind, date: doc.date, title: title)]
        return doc
    }

    // MARK: - Type de document

    private static func detectKind(key: String, catKey: String) -> DocumentKind {
        let strong = strongKeywords.first { $0.1.contains { hasWord(key, $0) } }?.0
        let fromCategory = categoryKinds.first { hasWordPrefix(catKey, $0.0) }?.1
        let head = String(key.prefix(300))
        let weak = weakKeywords.first { $0.1.contains { hasWord(head, $0) } }?.0
        let letter: DocumentKind? = letterKeywords.contains { hasWord(key, $0) } ? .letter : nil
        return strong ?? fromCategory ?? weak ?? letter ?? .other
    }

    /// Mot(s) entier(s) dans une clé normalisée, pluriel en s/x toléré.
    private static func hasWord(_ key: String, _ word: String) -> Bool {
        let padded = " " + key + " "
        return ["", "s", "x"].contains { padded.contains(" " + word + $0 + " ") }
    }

    /// Préfixe en début de mot dans une clé normalisée.
    private static func hasWordPrefix(_ key: String, _ prefix: String) -> Bool {
        (" " + key).contains(" " + prefix)
    }

    private static func categorySpecialty(_ catKey: String) -> String? {
        categorySpecialties.first { hasWordPrefix(catKey + " ", $0.0) }?.1
    }

    // MARK: - Date

    private static func withoutBirthLines(_ text: String) -> String {
        text.components(separatedBy: .newlines).filter { line in
            let range = NSRange(location: 0, length: (line as NSString).length)
            if bornRegex.firstMatch(in: line, range: range) != nil { return false }
            let k = TextNormalizer.key(line)
            return !["naissance", "ddn"].contains { hasWord(k, $0) }
        }.joined(separator: "\n")
    }

    // MARK: - Auteur

    private struct AuthorMatch { let name: String; let location: Int; let end: Int }

    private static func findAuthor(in text: String) -> AuthorMatch? {
        let ns = text as NSString
        var counts: [String: Int] = [:]
        var firsts: [String: AuthorMatch] = [:]
        var order: [String] = []
        for m in authorRegex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            guard !isRecipient(ns, before: m.range.location),
                  let name = cleanName(ns.substring(with: m.range(at: 1))) else { continue }
            let id = TextNormalizer.key(name)
            if firsts[id] == nil {
                firsts[id] = AuthorMatch(name: name, location: m.range.location, end: m.range.location + m.range.length)
                order.append(id)
            }
            counts[id, default: 0] += 1
        }
        // Nom le plus fréquent ; à égalité, le premier rencontré.
        let top = counts.values.max() ?? 0
        return order.first { counts[$0] == top }.flatMap { firsts[$0] }
    }

    /// Retire les mots parasites en fin de nom (spécialité, « tel », particule orpheline…).
    private static func cleanName(_ raw: String) -> String? {
        var tokens = raw.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
        while let last = tokens.last {
            let k = TextNormalizer.key(last)
            if nameStopWords.contains(k) || particles.contains(last) { tokens.removeLast() } else { break }
        }
        return tokens.isEmpty ? nil : tokens.joined(separator: " ")
    }

    /// Vrai si les 1–2 mots précédents, sur la même ligne, désignent un destinataire.
    private static func isRecipient(_ ns: NSString, before location: Int) -> Bool {
        let start = max(0, location - 40)
        var window = ns.substring(with: NSRange(location: start, length: location - start))
        window = window.components(separatedBy: .newlines).last ?? window
        let tokens = TextNormalizer.key(window).split(separator: " ").map(String.init).suffix(3)
        if tokens.suffix(2).contains(where: { recipientMarkers.contains($0) }) { return true }
        return zip(tokens, tokens.dropFirst()).contains { recipientBigrams.contains($0 + " " + $1) }
    }

    private static func findSpecialty(in text: String, from start: Int) -> String? {
        let ns = text as NSString
        let len = min(150, ns.length - start)
        guard len > 0 else { return nil }
        let window = " " + TextNormalizer.key(ns.substring(with: NSRange(location: start, length: len))) + " "
        var best: (pos: Int, label: String)?
        for (word, label) in specialtyWords {
            for suffix in ["", "s"] {
                if let r = window.range(of: " " + word + suffix + " ") {
                    let pos = window.distance(from: window.startIndex, to: r.lowerBound)
                    if best == nil || pos < best!.pos { best = (pos, label) }
                }
            }
        }
        return best?.label
    }

    // MARK: - Coordonnées

    private static func findPhone(in text: String, near end: Int) -> String? {
        let ns = text as NSString
        let valid: [(String, Int)] = matches(phoneRegex, in: text).filter { value, loc in
            let before = ns.substring(with: NSRange(location: max(0, loc - 12), length: min(12, loc)))
            return isValidPhone(value) && !before.lowercased().contains("fax")
        }
        return pickNear(valid, after: end)
    }

    private static func isValidPhone(_ value: String) -> Bool {
        let range = NSRange(location: 0, length: (value as NSString).length)
        if dateShape.firstMatch(in: value, range: range) != nil { return false }
        if companyShape.firstMatch(in: value, range: range) != nil { return false }
        if embeddedDates.contains(where: { $0.firstMatch(in: value, range: range) != nil }) { return false }
        var digits = value.filter { $0.isASCII && $0.isNumber }
        digits = value.hasPrefix("+") ? String(digits.dropFirst(2)) : String(digits.dropFirst(1))
        return (8...9).contains(digits.count)
    }

    private static func matches(_ regex: NSRegularExpression, in text: String) -> [(String, Int)] {
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map {
            (ns.substring(with: $0.range).trimmingCharacters(in: .whitespaces), $0.range.location)
        }
    }

    /// Première valeur dans les 300 caractères suivant l'auteur, sinon la première tout court.
    private static func pickNear(_ items: [(String, Int)], after end: Int) -> String? {
        items.first { $0.1 >= end && $0.1 <= end + 300 }?.0 ?? items.first?.0
    }
}
