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
        do {
            return try await run(chunk: chunk, fileName: fileName, category: category)
        } catch let error as LanguageModelSession.GenerationError {
            guard case .exceededContextWindowSize = error else { throw error }
            // Morceau trop gros pour la fenêtre : on le coupe en deux et on fusionne.
            let halves = TextChunker.chunks(chunk, maxCharacters: max(1, chunk.count / 2))
            guard halves.count > 1 else { throw error }
            var parts: [ExtractedDocument] = []
            for h in halves { parts.append(try await run(chunk: h, fileName: fileName, category: category)) }
            return ExtractionMerger.mergeChunks(parts)
        }
    }

    private func run(chunk: String, fileName: String, category: String) async throws -> ExtractedDocument {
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
