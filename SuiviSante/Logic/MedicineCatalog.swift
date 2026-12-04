import Foundation

// MARK: - Données

/// Principe actif d'un médicament (dosage tel qu'indiqué par SAM, ex. « 1000 mg »).
struct MedicineSubstance: Codable, Equatable, Hashable {
    var name: String
    var strength: String

    enum CodingKeys: String, CodingKey { case name = "n", strength = "s" }
}

/// Statut d'autorisation d'un médicament en Belgique.
enum MedicineStatus: String, Codable {
    case authorized = "AUTHORIZED", suspended = "SUSPENDED", revoked = "REVOKED", unknown = "UNKNOWN"

    var label: String {
        switch self {
        case .authorized: "Autorisé"
        case .suspended: "Suspendu"
        case .revoked: "Retiré du marché"
        case .unknown: "Statut inconnu"
        }
    }
}

/// Un médicament (produit, toutes tailles de boîte confondues) de la base SAM.
struct MedicineEntry: Codable, Equatable, Identifiable {
    var code: String
    var name: String
    var fullName: String
    var form: String
    var route: String
    var substances: [MedicineSubstance]
    var atc: String
    var company: String
    var status: MedicineStatus
    var leaflet: String
    var spc: String

    var id: String { code }

    enum CodingKeys: String, CodingKey {
        case code = "c", name = "n", fullName = "f", form = "fo", route = "r", substances = "su", atc = "a",
             company = "co", status = "st", leaflet = "l", spc = "p"
    }

    /// Texte proposé pour le champ « Dosage » : dosage écrit dans le nom (« 10 mg »), sinon celui de
    /// l'unique principe actif, puis la forme. (Les dosages SAM portent parfois sur le sel : 10,36 mg.)
    var dosageText: String {
        let single = substances.count == 1 && !substances[0].strength.hasSuffix("%") ? substances[0].strength : ""
        let dose = Self.doseInName(name) ?? single
        return [dose, form.lowercased()].filter { !$0.isEmpty }.joined(separator: " — ")
    }

    /// « Atorvastatine Teva 10 mg » → « 10 mg » ; « Co-Diovane 160 mg/12,5 mg » → « 160 mg/12,5 mg ».
    static func doseInName(_ name: String) -> String? {
        let unit = #"(?:mg|g|µg|ug|mcg|microgrammes?|ml|mL|UI|IU|U|%|mmol|mEq)"#
        let one = #"\d+(?:[.,]\d+)?\s?"# + unit + #"(?:/\s?(?:ml|mL|g|dose|h|24 ?h))?"#
        let pattern = one + #"(?:\s?[-/+]\s?"# + one + ")*"
        guard let r = name.range(of: #"(?<![\w,.])"# + pattern + #"(?![\w])"#, options: .regularExpression) else { return nil }
        return String(name[r])
    }

    var substancesText: String { substances.map(\.name).joined(separator: ", ") }
}

struct MedicineCatalogFile: Codable {
    var source: String
    var exportID: String
    var exportDate: String
    var entries: [MedicineEntry]
}

// MARK: - Catalogue et recherche

final class MedicineCatalog {
    let file: MedicineCatalogFile
    private let keys: [String]
    private let nameKeys: [String]
    private let byCode: [String: Int]

    init(file: MedicineCatalogFile) {
        self.file = file
        nameKeys = file.entries.map { TextNormalizer.key($0.name) }
        keys = file.entries.map { e in
            TextNormalizer.key(([e.name, e.fullName] + e.substances.map(\.name)).joined(separator: " "))
        }
        byCode = Dictionary(file.entries.enumerated().map { ($1.code, $0) }, uniquingKeysWith: { a, _ in a })
    }

    var entries: [MedicineEntry] { file.entries }

    func entry(code: String?) -> MedicineEntry? {
        guard let code, let i = byCode[code] else { return nil }
        return file.entries[i]
    }

    /// Chaque mot tapé doit commencer un mot du nom ou d'un principe actif (sans accents ni casse).
    /// Ordre : autorisés d'abord, puis nom commençant par la recherche, puis médicament d'origine avant
    /// les importations parallèles (« (Impexeco) » dans le nom complet). Doublons exacts retirés.
    func search(_ query: String, limit: Int = 12) -> [MedicineEntry] {
        let tokens = TextNormalizer.key(query).split(separator: " ").map(String.init)
        guard !tokens.isEmpty else { return [] }
        let joined = tokens.joined(separator: " ")
        var hits: [(rank: Int, index: Int)] = []
        for (i, key) in keys.enumerated() {
            let words = key.split(separator: " ")
            guard tokens.allSatisfy({ t in words.contains { $0.hasPrefix(t) } }) else { continue }
            hits.append((rank(i, prefix: joined), i))
        }
        hits.sort { a, b in
            if a.rank != b.rank { return a.rank < b.rank }
            return file.entries[a.index].fullName.localizedStandardCompare(file.entries[b.index].fullName) == .orderedAscending
        }
        var seen = Set<String>()
        var result: [MedicineEntry] = []
        for h in hits {
            let e = file.entries[h.index]
            guard seen.insert("\(e.fullName)|\(e.company)|\(e.status.rawValue)").inserted else { continue }
            result.append(e)
            if result.count == limit { break }
        }
        return result
    }

    private func rank(_ i: Int, prefix: String) -> Int {
        let e = file.entries[i]
        var r = e.status == .authorized ? 0 : 100
        if !nameKeys[i].hasPrefix(prefix) { r += 10 }
        if Self.isParallelImport(e) { r += 1 }
        return r
    }

    static func isParallelImport(_ e: MedicineEntry) -> Bool { e.fullName.contains("(") && !e.name.contains("(") }

    /// Médicament dont le nom correspond exactement. S'il y en a plusieurs (formes, importations
    /// parallèles) avec les mêmes principes actifs, on prend le plus pertinent ; sinon aucun.
    func exactMatch(name: String) -> MedicineEntry? {
        let k = TextNormalizer.key(name)
        guard !k.isEmpty else { return nil }
        let all = file.entries.indices.filter { nameKeys[$0] == k }
        let authorized = all.filter { file.entries[$0].status == .authorized }
        let pool = authorized.isEmpty ? all : authorized
        let substanceSets = Set(pool.map { Set(file.entries[$0].substances.map { TextNormalizer.key($0.name) }) })
        guard substanceSets.count == 1 else { return nil }
        return pool.min { rank($0, prefix: k) < rank($1, prefix: k) }.map { file.entries[$0] }
    }

    // MARK: Fichier compressé

    static func decode(_ data: Data) throws -> MedicineCatalogFile {
        let raw = try (data as NSData).decompressed(using: .lzfse) as Data
        return try JSONDecoder().decode(MedicineCatalogFile.self, from: raw)
    }

    static func encode(_ file: MedicineCatalogFile) throws -> Data {
        let raw = try JSONEncoder().encode(file)
        return try (raw as NSData).compressed(using: .lzfse) as Data
    }
}

// MARK: - Molécules en double

enum SubstanceOverlap {
    /// Pour chaque traitement (identifiant → liste de principes actifs), les principes actifs
    /// qu'il partage avec au moins un autre traitement de la liste.
    static func shared<ID: Hashable>(_ items: [(id: ID, substances: [String])]) -> [ID: [String]] {
        var owners: [String: Set<ID>] = [:]
        var display: [String: String] = [:]
        for item in items {
            for s in item.substances {
                let k = TextNormalizer.key(s)
                guard !k.isEmpty else { continue }
                owners[k, default: []].insert(item.id)
                display[k] = display[k] ?? s
            }
        }
        var result: [ID: [String]] = [:]
        for (k, ids) in owners where ids.count > 1 {
            for id in ids { result[id, default: []].append(display[k]!) }
        }
        return result.mapValues { $0.sorted() }
    }
}

// MARK: - Lecture de l'export SAM (fichier AMP)

/// Lit le fichier « AMP-*.xml » de l'export SAM v2 en flux et produit un médicament par élément `<Amp>`.
/// Les informations sont versionnées (`<Data from= to=>`) : on garde la version valable à la date
/// `today`, à défaut la plus récente.
final class SAMExportParser: NSObject, XMLParserDelegate {
    enum ParseError: LocalizedError {
        case invalid(String)
        var errorDescription: String? {
            switch self { case .invalid(let m): "Export SAM illisible : \(m)" }
        }
    }

    static func parse(stream: InputStream, today: Date = Date(), progress: ((Int) -> Void)? = nil) throws -> [MedicineEntry] {
        let delegate = SAMExportParser(today: today, progress: progress)
        let parser = XMLParser(stream: stream)
        parser.shouldProcessNamespaces = true
        parser.delegate = delegate
        if !parser.parse() {
            throw ParseError.invalid(parser.parserError?.localizedDescription ?? "erreur inconnue")
        }
        return delegate.entries
    }

    static func parse(data: Data, today: Date = Date()) throws -> [MedicineEntry] {
        try parse(stream: InputStream(data: data), today: today)
    }

    // MARK: État

    private let todayString: String
    private let progress: ((Int) -> Void)?
    private(set) var entries: [MedicineEntry] = []

    private var stack: [String] = []
    private var text = ""

    /// Une version (`Data`) en cours de lecture : ses champs et sa priorité.
    private struct Block {
        var owner: String
        var rank: (Int, String)
        var fields: [String: String] = [:]
    }
    private var blocks: [Block] = []                // Data imbriqués en cours
    private var best: [String: Block] = [:]         // meilleure version par propriétaire
    private var ampCode = ""
    private var componentSeq = ""
    private var ingredientRank = ""
    private var amppIndex = 0
    private var currentAttrs: [String: String] = [:]

    private init(today: Date, progress: ((Int) -> Void)?) {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Europe/Brussels")
        f.dateFormat = "yyyy-MM-dd"
        todayString = f.string(from: today)
        self.progress = progress
    }

    private func owner() -> String? {
        // Parent immédiat de l'élément Data.
        guard stack.count >= 2 else { return nil }
        switch stack[stack.count - 2] {
        case "Amp": return "amp"
        case "AmpComponent": return "comp|\(componentSeq)"
        case "RealActualIngredient": return "ing|\(componentSeq)|\(ingredientRank)"
        case "Ampp": return "ampp|\(amppIndex)"
        default: return nil
        }
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
                attributes: [String: String] = [:]) {
        stack.append(name)
        text = ""
        switch name {
        case "Amp":
            ampCode = attributes["code"] ?? ""
            best = [:]; blocks = []; amppIndex = 0
        case "AmpComponent": componentSeq = attributes["sequenceNr"] ?? "0"
        case "RealActualIngredient": ingredientRank = attributes["rank"] ?? "0"
        case "Ampp": amppIndex += 1
        case "Data":
            let from = attributes["from"] ?? ""
            let to = attributes["to"]
            let active = from <= todayString && (to == nil || to! >= todayString)
            if let o = owner() {
                blocks.append(Block(owner: o, rank: (active ? 1 : 0, from)))
            } else if !blocks.isEmpty {
                // Data imbriqué (société) : on le note comme marqueur dans le bloc parent.
                blocks[blocks.count - 1].fields["_nestedActive"] = active ? "1" : "0"
            }
        case "Quantity": set("unit", attributes["unit"] ?? "")
        case "Atc": set("atc", attributes["code"] ?? "")
        case "Substance": set("substanceCode", attributes["code"] ?? "")
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        defer { stack.removeLast(); text = "" }
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let parent = stack.count >= 2 ? stack[stack.count - 2] : ""
        let grand = stack.count >= 3 ? stack[stack.count - 3] : ""
        switch name {
        case "OfficialName" where parent == "Data", "Status" where parent == "Data", "Type" where parent == "Data":
            set(name, value)
        case "Quantity": set("quantity", value)
        case "Denomination":
            // Société : version active de préférence.
            if !blocks.isEmpty {
                let nestedActive = blocks[blocks.count - 1].fields["_nestedActive"] == "1"
                if nestedActive || blocks[blocks.count - 1].fields["company"] == nil { set("company", value) }
            }
        case "Fr":
            switch parent {
            case "Name" where grand == "Data": set("name", value)
            case "PrescriptionNameFamhp": set("fullName", value)
            case "LeafletLink": set("leaflet", value)
            case "SpcLink": set("spc", value)
            case "Name":
                // ns5:Name d'une forme, d'une voie ou d'une substance.
                if grand == "PharmaceuticalForm" { set("form", value) }
                else if grand == "RouteOfAdministration" { set("route", value) }
                else if grand == "Substance" { set("substance", value) }
            default: break
            }
        case "Data":
            if owner() != nil, let block = blocks.popLast() {
                if let old = best[block.owner] {
                    if block.rank > old.rank { best[block.owner] = block }
                } else {
                    best[block.owner] = block
                }
            }
        case "Amp":
            if let e = makeEntry() { entries.append(e) }
            if entries.count % 500 == 0 { progress?(entries.count) }
        default: break
        }
    }

    private func set(_ key: String, _ value: String) {
        guard !blocks.isEmpty else { return }
        blocks[blocks.count - 1].fields[key] = value
    }

    private func makeEntry() -> MedicineEntry? {
        guard let amp = best["amp"]?.fields else { return nil }
        let name = Self.clean(amp["name"] ?? amp["OfficialName"] ?? "")
        guard !name.isEmpty else { return nil }

        let components = best.keys.filter { $0.hasPrefix("comp|") }.sorted()
        let firstComp = components.first.flatMap { best[$0]?.fields } ?? [:]

        var substances: [MedicineSubstance] = []
        var seen = Set<String>()
        for key in best.keys.filter({ $0.hasPrefix("ing|") }).sorted() {
            guard let f = best[key]?.fields, f["Type"] == "ACTIVE_SUBSTANCE", let s = f["substance"] else { continue }
            let id = f["substanceCode"] ?? s
            guard seen.insert(id).inserted else { continue }
            substances.append(MedicineSubstance(name: s, strength: Self.strength(f["quantity"], f["unit"])))
        }

        let ampps = best.keys.filter { $0.hasPrefix("ampp|") }
            .sorted { Int($0.dropFirst(5)) ?? 0 < Int($1.dropFirst(5)) ?? 0 }
            .compactMap { best[$0]?.fields }
        let preferred = ampps.first { $0["Status"] == "AUTHORIZED" && $0["leaflet"] != nil }
            ?? ampps.first { $0["leaflet"] != nil } ?? ampps.first ?? [:]

        return MedicineEntry(
            code: ampCode, name: name, fullName: Self.clean(amp["fullName"] ?? name),
            form: firstComp["form"] ?? "", route: firstComp["route"] ?? "", substances: substances,
            atc: ampps.lazy.compactMap { $0["atc"] }.first ?? "", company: amp["company"] ?? "",
            status: MedicineStatus(rawValue: amp["Status"] ?? "") ?? .unknown,
            leaflet: preferred["leaflet"] ?? "", spc: preferred["spc"] ?? ampps.lazy.compactMap { $0["spc"] }.first ?? "")
    }

    static func clean(_ s: String) -> String {
        s.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// « 1000.0000 » + « mg » → « 1000 mg » ; « 2.5000 » → « 2,5 ».
    static func strength(_ quantity: String?, _ unit: String?) -> String {
        guard let q = quantity, let d = Double(q) else { return "" }
        let f = NumberFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.maximumFractionDigits = 4
        f.minimumFractionDigits = 0
        f.usesGroupingSeparator = false
        let n = f.string(from: NSNumber(value: d)) ?? q
        return [n, unit ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
    }
}

// MARK: - Flux depuis un processus (unzip -p)

/// Fournit la sortie standard d'un processus sous forme d'`InputStream`, sans fichier intermédiaire.
enum ProcessStream {
    static func open(executable: String, arguments: [String]) throws -> (InputStream, Process) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        var input: InputStream?
        var output: OutputStream?
        Stream.getBoundStreams(withBufferSize: 1 << 20, inputStream: &input, outputStream: &output)
        guard let input, let output else { throw SAMExportParser.ParseError.invalid("flux indisponible") }
        try process.run()
        let reader = pipe.fileHandleForReading
        Thread.detachNewThread {
            output.open()
            while true {
                let chunk = reader.readData(ofLength: 1 << 18)
                if chunk.isEmpty { break }
                chunk.withUnsafeBytes { buf in
                    guard var p = buf.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return }
                    var left = chunk.count
                    while left > 0 {
                        let n = output.write(p, maxLength: left)
                        if n <= 0 { return }
                        p += n; left -= n
                    }
                }
            }
            output.close()
        }
        return (input, process)
    }
}
