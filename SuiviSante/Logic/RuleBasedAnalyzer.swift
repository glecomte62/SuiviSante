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
    private static let phoneRegex = try! NSRegularExpression(pattern: #"(?:\+32|\+33|0)[0-9](?:[ ./]?[0-9]{2,3}){3,4}"#)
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
