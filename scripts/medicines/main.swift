// Outil de génération de SuiviSante/Resources/medicaments-be.lzfse (voir scripts/update-medicines.sh).
import Foundation

let args = CommandLine.arguments
guard args.count == 4 else { print("usage: medicines <sam.zip> <version> <sortie.lzfse>"); exit(2) }
let (zip, version, out) = (args[1], args[2], args[3])

let list = Process()
list.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
list.arguments = ["-Z1", zip]
let pipe = Pipe()
list.standardOutput = pipe
try list.run()
let names = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).split(separator: "\n")
list.waitUntilExit()
guard let amp = names.first(where: { $0.hasPrefix("AMP-") }) else { print("AMP-*.xml absent"); exit(1) }

let (stream, process) = try ProcessStream.open(executable: "/usr/bin/unzip", arguments: ["-p", zip, String(amp)])
let entries = try SAMExportParser.parse(stream: stream) { n in if n % 5000 == 0 { print("  \(n) médicaments lus") } }
process.waitUntilExit()

let f = DateFormatter()
f.locale = Locale(identifier: "en_US_POSIX")
f.dateFormat = "yyyy-MM-dd"
let file = MedicineCatalogFile(source: "SAM v2 (AFMPS / INAMI)", exportID: version, exportDate: f.string(from: Date()),
                               entries: entries)
try MedicineCatalog.encode(file).write(to: URL(fileURLWithPath: out))
let counts = Dictionary(grouping: entries, by: \.status).mapValues(\.count)
print("\(entries.count) médicaments (\(counts[.authorized] ?? 0) autorisés) → \(out)")
