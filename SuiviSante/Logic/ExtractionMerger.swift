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
        guard !ta.isEmpty, !tb.isEmpty else { return false }
        return ta == tb || ta.contains(tb) || tb.contains(ta)
    }

    private static func appendUnique<T>(_ items: [T], to list: inout [T], same: (T, T) -> Bool) {
        for i in items where !list.contains(where: { same($0, i) }) { list.append(i) }
    }

    private static func isUsable(_ p: ExtractedPractitioner) -> Bool { !practitionerKey(p.name).isEmpty }
    private static func isUsable(_ e: ExtractedEvent) -> Bool { !TextNormalizer.key(e.title).isEmpty }

    /// Fusion des analyses de plusieurs morceaux d'un même document.
    static func mergeChunks(_ parts: [ExtractedDocument]) -> ExtractedDocument {
        var out = ExtractedDocument()
        for p in parts {
            if out.kind == .other { out.kind = p.kind }
            if out.date == nil { out.date = p.date }
            if out.author == nil, let a = p.author, isUsable(a) { out.author = a }
            if out.summary.isEmpty { out.summary = p.summary }
            appendUnique(p.otherPractitioners.filter(isUsable), to: &out.otherPractitioners) { samePractitioner($0.name, $1.name) }
            appendUnique(p.events.filter(isUsable), to: &out.events, same: sameEvent)
            appendUnique(p.allergies.filter { !TextNormalizer.key($0).isEmpty }, to: &out.allergies) { TextNormalizer.key($0) == TextNormalizer.key($1) }
            appendUnique(p.medications.filter { !TextNormalizer.key($0.name).isEmpty }, to: &out.medications) { TextNormalizer.key($0.name) == TextNormalizer.key($1.name) }
            appendUnique(p.followUps.filter { !TextNormalizer.key($0.reason).isEmpty }, to: &out.followUps) { TextNormalizer.key($0.reason) == TextNormalizer.key($1.reason) }
        }
        return out
    }

    /// Résultat du modèle complété par les règles : champs vides remplis, événement du document ajouté
    /// si le modèle n'en a aucun du même type à la même date.
    static func combine(model: ExtractedDocument, rules: ExtractedDocument) -> ExtractedDocument {
        var out = model
        if let a = out.author, !isUsable(a) { out.author = nil }
        out.otherPractitioners = out.otherPractitioners.filter(isUsable)
        out.events = out.events.filter(isUsable)
        if out.kind == .other { out.kind = rules.kind }
        if out.date == nil { out.date = rules.date }
        switch (out.author, rules.author) {
        case (nil, let r?) where isUsable(r): out.author = r
        case (var m?, let r?) where samePractitioner(m.name, r.name):
            if m.specialty.isEmpty { m.specialty = r.specialty }
            if m.phone.isEmpty { m.phone = r.phone }
            if m.email.isEmpty { m.email = r.email }
            if m.address.isEmpty { m.address = r.address }
            m.name = r.name   // nom des règles : sans « Dr », tel qu'écrit
            out.author = m
        default: break
        }
        for e in rules.events where isUsable(e) && !out.events.contains(where: { $0.kind == e.kind && $0.date == e.date }) {
            out.events.append(e)
        }
        return out
    }
}
