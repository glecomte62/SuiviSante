import XCTest
@testable import SuiviSante

/// Extrait fictif au format de l'export SAM v2 (médicaments et laboratoires inventés).
private let samFixture = """
<?xml version="1.0" encoding="UTF-8"?>
<ns4:ExportActualMedicines xmlns="urn:be:fgov:ehealth:samws:v2:actual:common" xmlns:ns2="urn:be:fgov:ehealth:samws:v2:core" xmlns:ns3="urn:be:fgov:ehealth:samws:v2:company:submit" xmlns:ns4="urn:be:fgov:ehealth:samws:v2:export" xmlns:ns5="urn:be:fgov:ehealth:samws:v2:refdata">
  <ns4:Amp vmpCode="1" code="SAM000001-00">
    <ns4:Data from="2010-01-01" to="2020-12-31">
      <OfficialName>Fictivol 10 mg</OfficialName>
      <Status>REVOKED</Status>
      <Name><ns2:Fr>Ancien Fictivol</ns2:Fr><ns2:Nl>Oud Fictivol</ns2:Nl></Name>
    </ns4:Data>
    <ns4:Data from="2021-01-01">
      <OfficialName>Fictivol 10 mg</OfficialName>
      <Status>AUTHORIZED</Status>
      <Name><ns2:Fr>Fictivol  10 mg</ns2:Fr><ns2:Nl>Fictivol 10 mg</ns2:Nl></Name>
      <PrescriptionNameFamhp><ns2:Fr>Fictivol 10 mg compr. pellic.</ns2:Fr></PrescriptionNameFamhp>
      <ns4:Company actorNr="1">
        <ns4:Data from="2000-01-01" to="2022-01-01"><ns3:Denomination>Labo Ancien</ns3:Denomination></ns4:Data>
        <ns4:Data from="2022-01-02"><ns3:Denomination>Labo Imaginaire</ns3:Denomination></ns4:Data>
      </ns4:Company>
    </ns4:Data>
    <ns4:AmpComponent sequenceNr="1">
      <ns4:Data from="2021-01-01">
        <ns4:PharmaceuticalForm code="1"><ns5:Name><ns2:Fr>Comprimé pelliculé</ns2:Fr></ns5:Name></ns4:PharmaceuticalForm>
        <ns4:RouteOfAdministration code="2"><ns5:Name><ns2:Fr>Voie orale</ns2:Fr></ns5:Name></ns4:RouteOfAdministration>
      </ns4:Data>
      <ns4:RealActualIngredient rank="1">
        <ns4:Data from="2021-01-01">
          <Type>ACTIVE_SUBSTANCE</Type>
          <Strength><Operator>=</Operator><Quantity unit="mg">10.3600</Quantity></Strength>
          <ns4:Substance code="99"><ns5:Type>CHEMICAL</ns5:Type><ns5:Name><ns2:Fr>Fictivastatine Calcique</ns2:Fr></ns5:Name></ns4:Substance>
        </ns4:Data>
      </ns4:RealActualIngredient>
      <ns4:RealActualIngredient rank="2">
        <ns4:Data from="2021-01-01">
          <Type>EXCIPIENT_WITH_KNOWN_EFFECT</Type>
          <ns4:Substance code="98"><ns5:Name><ns2:Fr>Lactose</ns2:Fr></ns5:Name></ns4:Substance>
        </ns4:Data>
      </ns4:RealActualIngredient>
    </ns4:AmpComponent>
    <ns4:Ampp ctiExtended="000001-01">
      <ns4:Data from="2021-01-01">
        <LeafletLink><ns2:Fr>https://exemple.invalid/notice-fictivol</ns2:Fr></LeafletLink>
        <SpcLink><ns2:Fr>https://exemple.invalid/rcp-fictivol</ns2:Fr></SpcLink>
        <Status>AUTHORIZED</Status>
        <ns4:Atc code="Z99ZZ01"><ns5:Description><ns2:Fr>fictivastatine</ns2:Fr></ns5:Description></ns4:Atc>
      </ns4:Data>
    </ns4:Ampp>
  </ns4:Amp>
  <ns4:Amp code="SAM000002-00">
    <ns4:Data from="2015-01-01">
      <OfficialName>Imaginex</OfficialName>
      <Status>REVOKED</Status>
      <Name><ns2:Fr>Imaginex</ns2:Fr></Name>
      <PrescriptionNameFamhp><ns2:Fr>Imaginex sirop</ns2:Fr></PrescriptionNameFamhp>
    </ns4:Data>
    <ns4:AmpComponent sequenceNr="1">
      <ns4:Data from="2015-01-01">
        <ns4:PharmaceuticalForm code="3"><ns5:Name><ns2:Fr>Sirop</ns2:Fr></ns5:Name></ns4:PharmaceuticalForm>
      </ns4:Data>
      <ns4:RealActualIngredient rank="1">
        <ns4:Data from="2015-01-01">
          <Type>ACTIVE_SUBSTANCE</Type>
          <Strength><Operator>=</Operator><Quantity unit="mg/ml">2.5000</Quantity></Strength>
          <ns4:Substance code="97"><ns5:Name><ns2:Fr>Inventamol</ns2:Fr></ns5:Name></ns4:Substance>
        </ns4:Data>
      </ns4:RealActualIngredient>
    </ns4:AmpComponent>
  </ns4:Amp>
</ns4:ExportActualMedicines>
"""

final class MedicineCatalogTests: XCTestCase {
    private let today = ISO8601DateFormatter().date(from: "2026-06-15T12:00:00Z")!

    private func parse() throws -> [MedicineEntry] {
        try SAMExportParser.parse(data: Data(samFixture.utf8), today: today)
    }

    func testParsesCurrentVersion() throws {
        let entries = try parse()
        XCTAssertEqual(entries.count, 2)
        let f = entries[0]
        XCTAssertEqual(f.code, "SAM000001-00")
        XCTAssertEqual(f.name, "Fictivol 10 mg")
        XCTAssertEqual(f.fullName, "Fictivol 10 mg compr. pellic.")
        XCTAssertEqual(f.status, .authorized)
        XCTAssertEqual(f.company, "Labo Imaginaire")
        XCTAssertEqual(f.form, "Comprimé pelliculé")
        XCTAssertEqual(f.route, "Voie orale")
        XCTAssertEqual(f.atc, "Z99ZZ01")
        XCTAssertEqual(f.leaflet, "https://exemple.invalid/notice-fictivol")
        XCTAssertEqual(f.spc, "https://exemple.invalid/rcp-fictivol")
    }

    func testKeepsOnlyActiveSubstances() throws {
        let f = try parse()[0]
        XCTAssertEqual(f.substances, [MedicineSubstance(name: "Fictivastatine Calcique", strength: "10,36 mg")])
    }

    func testRevokedMedicine() throws {
        let i = try parse()[1]
        XCTAssertEqual(i.status, .revoked)
        XCTAssertEqual(i.substances.first?.strength, "2,5 mg/ml")
        XCTAssertEqual(i.leaflet, "")
    }

    func testDosageText() throws {
        let entries = try parse()
        XCTAssertEqual(entries[0].dosageText, "10 mg — comprimé pelliculé")   // dosage du nom, pas du sel
        XCTAssertEqual(entries[1].dosageText, "2,5 mg/ml — sirop")
        XCTAssertEqual(MedicineEntry.doseInName("Combinol 160 mg - 12.5 mg"), "160 mg - 12.5 mg")
        XCTAssertEqual(MedicineEntry.doseInName("Gouttol 0,5 mg/ml"), "0,5 mg/ml")
        XCTAssertNil(MedicineEntry.doseInName("Imaginex"))
    }

    func testSearch() throws {
        let catalog = MedicineCatalog(file: MedicineCatalogFile(source: "SAM", exportID: "1", exportDate: "2026-06-15",
                                                                entries: try parse()))
        XCTAssertEqual(catalog.search("fictiv").map(\.code), ["SAM000001-00"])
        XCTAssertEqual(catalog.search("FICTIVOL 10").count, 1)
        XCTAssertEqual(catalog.search("inventamol").map(\.name), ["Imaginex"])   // par principe actif
        XCTAssertEqual(catalog.search("i").map(\.name), ["Imaginex"])
        XCTAssertTrue(catalog.search("   ").isEmpty)
        XCTAssertEqual(catalog.exactMatch(name: "fictivol 10 MG")?.code, "SAM000001-00")
        XCTAssertNil(catalog.exactMatch(name: "Fictivol"))
        XCTAssertEqual(catalog.entry(code: "SAM000002-00")?.name, "Imaginex")
    }

    func testAuthorizedFirst() throws {
        var entries = try parse()
        entries[1].name = "Fictivol sirop"
        let catalog = MedicineCatalog(file: MedicineCatalogFile(source: "SAM", exportID: "1", exportDate: "", entries: entries.reversed()))
        XCTAssertEqual(catalog.search("fictivol").map(\.code), ["SAM000001-00", "SAM000002-00"])
    }

    func testOriginalBeforeParallelImportAndNoDuplicates() throws {
        let original = try parse()[0]
        var parallel = original
        parallel.code = "SAM000003-00"
        parallel.fullName = "Fictivol 10 mg (Importateur) compr. pellic."
        parallel.company = "Importateur"
        var duplicate = original
        duplicate.code = "SAM000004-00"
        let catalog = MedicineCatalog(file: MedicineCatalogFile(source: "SAM", exportID: "1", exportDate: "",
                                                                entries: [parallel, duplicate, original]))
        XCTAssertEqual(catalog.search("fictivol").map(\.company), ["Labo Imaginaire", "Importateur"])
        // Même nom, mêmes principes actifs : le médicament d'origine est relié.
        XCTAssertEqual(catalog.exactMatch(name: "Fictivol 10 mg")?.company, "Labo Imaginaire")
    }

    func testEncodeDecodeRoundTrip() throws {
        let file = MedicineCatalogFile(source: "SAM", exportID: "42", exportDate: "2026-06-15", entries: try parse())
        let back = try MedicineCatalog.decode(MedicineCatalog.encode(file))
        XCTAssertEqual(back.entries, file.entries)
        XCTAssertEqual(back.exportID, "42")
    }

    func testSharedSubstances() {
        let shared = SubstanceOverlap.shared([
            (id: 1, substances: ["Paracétamol"]),
            (id: 2, substances: ["Codéine", "paracetamol"]),
            (id: 3, substances: ["Ibuprofène"]),
        ])
        XCTAssertEqual(shared[1], ["Paracétamol"])
        XCTAssertEqual(shared[2], ["Paracétamol"])
        XCTAssertNil(shared[3])
    }
}
