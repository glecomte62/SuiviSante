import Foundation

enum ExtractionMerger {
    private static let titles: Set<String> = ["dr", "dre", "docteur", "docteure", "prof", "professeur", "professeure",
                                              "pr", "mme", "mlle", "m", "mr", "me", "madame", "monsieur"]

    /// Clé de praticien : mots du nom sans les titres de tête, triés (ordre nom/prénom indifférent).
    static func practitionerKey(_ name: String) -> [String] {
        var tokens = TextNormalizer.key(name).split(separator: " ").map(String.init)
        while let f = tokens.first, titles.contains(f) { tokens.removeFirst() }
        return tokens.sorted()
    }

    /// Même personne : clés égales, ou (au moins 2 mots) chaque mot de la plus courte correspond à un mot
    /// distinct de la plus longue, une initiale pouvant correspondre à un mot commençant par elle,
    /// avec au moins un mot entier identique.
    static func samePractitioner(_ a: String, _ b: String) -> Bool {
        let ka = practitionerKey(a), kb = practitionerKey(b)
        guard !ka.isEmpty, !kb.isEmpty else { return false }
        if ka == kb { return true }
        let (short, long) = ka.count <= kb.count ? (ka, kb) : (kb, ka)
        guard short.count >= 2 else { return false }
        var available = long
        var unmatched: [String] = []
        var full = 0
        for t in short {
            if let i = available.firstIndex(of: t) { available.remove(at: i); full += 1 } else { unmatched.append(t) }
        }
        guard full >= 1 else { return false }
        for t in unmatched {
            guard let i = available.firstIndex(where: { initialMatches(t, $0) }) else { return false }
            available.remove(at: i)
        }
        return true
    }

    private static func initialMatches(_ x: String, _ y: String) -> Bool {
        (x.count == 1 && y.hasPrefix(x)) || (y.count == 1 && x.hasPrefix(y))
    }

    private static let lateralities: Set<String> = ["droit", "droite", "gauche", "bilateral", "bilaterale"]

    private static func datesCompatible(_ x: PartialDate?, _ y: PartialDate?) -> Bool {
        guard let x, let y else { return true }
        return x.matches(y)
    }

    /// Même événement : même type, dates identiques (ou, avec `allowNilDate`, l'une absente), titres dont
    /// les mots entiers sont inclus l'un dans l'autre et latéralité identique.
    static func sameEvent(_ a: ExtractedEvent, _ b: ExtractedEvent, allowNilDate: Bool = false) -> Bool {
        guard a.kind == b.kind else { return false }
        switch (a.date, b.date) {
        case let (x?, y?): guard x.matches(y) else { return false }
        case (nil, nil): break
        default: guard allowNilDate else { return false }
        }
        let ta = Set(TextNormalizer.key(a.title).split(separator: " ").map(String.init))
        let tb = Set(TextNormalizer.key(b.title).split(separator: " ").map(String.init))
        guard !ta.isEmpty, !tb.isEmpty else { return false }
        guard ta.isSubset(of: tb) || tb.isSubset(of: ta) else { return false }
        return ta.intersection(lateralities) == tb.intersection(lateralities)
    }

    private static func appendUnique<T>(_ items: [T], to list: inout [T], same: (T, T) -> Bool) {
        for i in items where !list.contains(where: { same($0, i) }) { list.append(i) }
    }

    private static func score(_ d: PartialDate?) -> Int { d.map { $0.precision.rawValue + 1 } ?? 0 }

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
            for e in p.events where isUsable(e) {
                if let i = out.events.firstIndex(where: { sameEvent($0, e, allowNilDate: true) }) {
                    if score(e.date) > score(out.events[i].date) { out.events[i].date = e.date }
                    if e.detail.count > out.events[i].detail.count { out.events[i].detail = e.detail }
                } else {
                    out.events.append(e)
                }
            }
            appendUnique(p.allergies.filter { !TextNormalizer.key($0).isEmpty }, to: &out.allergies) { TextNormalizer.key($0) == TextNormalizer.key($1) }
            appendUnique(p.medications.filter { !TextNormalizer.key($0.name).isEmpty }, to: &out.medications) {
                TextNormalizer.key($0.name) == TextNormalizer.key($1.name) && TextNormalizer.key($0.dosage) == TextNormalizer.key($1.dosage)
            }
            appendUnique(p.followUps.filter { !TextNormalizer.key($0.reason).isEmpty }, to: &out.followUps) {
                TextNormalizer.key($0.reason) == TextNormalizer.key($1.reason) && datesCompatible($0.date, $1.date)
            }
        }
        removeAuthorFromOthers(&out)
        return out
    }

    private static func removeAuthorFromOthers(_ doc: inout ExtractedDocument) {
        guard let a = doc.author else { return }
        doc.otherPractitioners.removeAll { samePractitioner($0.name, a.name) }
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
            // Nom le plus complet (sans les titres) ; à égalité, celui des règles, tel qu'écrit.
            if practitionerKey(r.name).joined().count >= practitionerKey(m.name).joined().count { m.name = r.name }
            out.author = m
        default: break
        }
        for e in rules.events where isUsable(e) {
            if let i = out.events.firstIndex(where: { $0.kind == e.kind && datesCompatible($0.date, e.date) }) {
                if score(e.date) > score(out.events[i].date) { out.events[i].date = e.date }
            } else {
                out.events.append(e)
            }
        }
        removeAuthorFromOthers(&out)
        return out
    }
}
