import Foundation

@main
struct Checks {
    @MainActor static func main() throws {
        var count = 0
        func check(_ condition: Bool, _ title: String) {
            precondition(condition, title)
            count += 1
        }
        func mustFail(_ title: String, _ operation: () throws -> Void) {
            do { try operation(); fatalError(title) } catch { count += 1 }
        }
        check(Barcode.parse("5601164907492") == "5601164907492", "EAN13")
        check(Geography.matching("Portug") == ["PT"], "Country name search")
        check(Geography.matching("pt").contains("PT"), "Country code search")
        check(CountText.beers(1) == "1 beer" && CountText.countries(1) == "1 country", "Singular labels")
        check(CountText.tastings(2) == "2 tastings" && CountText.beers(0) == "0 beers", "Plural labels")
        check(Barcode.parse("https://id.gs1.org/01/05601164907492/10/lot") == "5601164907492", "GS1")
        check(Barcode.parse("https://example.com/promo") == nil, "Generic website")
        check(Barcode.parse("5601164907491") == nil, "Invalid checksum")
        check(Barcode.parse("75041670") == "75041670", "EAN8")
        check(Barcode.parse("036000291452") == "0036000291452", "UPC")
        let fixture = Data(#"{"hits":[{"product_name":"Punk IPA","code":"5014379017663","categories":["en:beers"],"brands":["xx:brewdog"],"countries":["en:portugal"],"nutriments":{"alcohol_100g":5.4},"image_front_url":"https://images.openfoodfacts.org/images/products/a.jpg"},{"product_name":"x","code":"0"}]}"#.utf8)
        let matches = try Catalog.decode(fixture)
        check(matches.count == 1, "Discard malformed records")
        var beer = matches[0]
        check(beer.country.isEmpty, "A market cannot imply origin")
        check(beer.brewery == "Brewdog" && beer.style == "IPA" && beer.abv == 5.4, "Catalog details")
        let mixed = Data(#"""
        {"hits":[
          {"code":"8410712000588","product_name":"coral","brands":["xx:turrón"]},
          {"code":"8410712002018","product_name":"coral","categories":["en:wafers"]},
          {"code":"8720181327056","product_name":"Coral","brands":["xx:waschmittel"]},
          {"code":"15265975","product_name":"Coral"},
          {"code":"5602120131579","product_name":"Coral Cerveja Madeira 1872","categories":["en:beverages","en:beers"]},
          {"code":"5602120520458","product_name":"Coral Puro Malte","categories":["en:beers"]},
          {"code":"5601164204133","product_name":"Super Bock 0.0%","categories":["en:non-alcoholic-beers"]},
          {"code":"5412186000098","product_name":"Delirium Tremens","brands":"Huyghe","categories":["en:chocolates"]},
          {"code":"4008287054026","product_name":"Beer battered fish","categories":["en:beer-battered-fish"]},
          {"code":"0040379023163","product_name":"Root beer","categories":["en:beers","en:root-beers"]},
          {"code":"5060013160585","product_name":"Red","categories":["en:alcoholic-beverages"],"nutriments":{"alcohol_100g":5}}
        ]}
        """#.utf8)
        let filtered = try Catalog.decode(mixed, reference: .shared)
        check(filtered.compactMap(\.sourceCode) == ["5602120131579", "5602120520458", "5601164204133"],
              "Use positive category evidence before archive enrichment, including alcohol-free beer")
        let unrelated = try Catalog.decode(Data(#"{"product":{"code":"8720181327056","product_name":"Coral","categories_tags":["en:laundry-detergents"]}}"#.utf8), reference: .shared)
        check(unrelated.isEmpty, "Reject a non-beer barcode")
        let localized = try Catalog.decode(Data(#"{"product":{"code":"75041670","product_name":"Example","categories":"Bebidas, Cervejas"}}"#.utf8))
        check(localized.count == 1, "Localized category string")
        let hierarchy = try Catalog.decode(Data(#"{"product":{"code":"75041670","product_name":"Example","categories_tags":[],"categories_hierarchy":["en:beverages","en:beers"]}}"#.utf8))
        check(hierarchy.count == 1, "Use the category hierarchy when tags are missing")
        check(BeerReference.shared.search("Coral").contains { $0.country == "PT" && $0.brewery.key.contains("madeira") },
              "Madeira remains available offline")
        let bottle = try Catalog.decode(Data(#"{"product":{"code":"5412186000098","categories_tags":["en:beers"],"product_name":"","product_name_de":"Delirium Tremens (8,5%)","product_name_fr":"Delirium tremens","brands":"Delirium tremens, Huyghe","ingredients_text_en":"water, barley malt, hops, yeast","image_front_url":"https://images.openfoodfacts.org/images/products/541/218/600/0098/front_de.34.400.jpg"}}"#.utf8))
        check(bottle.count == 1 && bottle.first?.name.key == "delirium tremens", "Missing default name on the 33 cl bottle")
        let dt = BeerReference.shared.completing(bottle[0])
        check(dt.brewery == "Brouwerij Huyghe" && dt.city == "Melle" && dt.country == "BE", "Delirium brewery")
        check(dt.abv == 8.5 && dt.ibu == nil && dt.family == "Ale" && dt.imageURL != nil, "No invented bitterness, online label retained")
        let translations = try Catalog.decode(Data(#"{"hits":[{"code":"75041670","product_name":" ","product_name_en":"","product_name_fr":"Bière test","manufacturing_places":["Melle","Belgique"],"categories":["en:beers","en:blonde-ales"]},{"code":"036000291452","categories":["en:beers"],"product_name_de":"Pils","manufacturing_places":"Portugal,Spain"},{"code":"56043600","categories":["en:beers"],"product_name":"Super Bock Stout","brands":["xx:Super Bock"]},{"code":"5412186000715","categories":["en:beers"],"product_name":"Delirium Nocturnum"},{"code":"5601164113701","categories":["en:beers"],"product_name_lc":"pt","brands":"Test brewery"}]}"#.utf8))
        check(translations.count == 5 && translations[0].name == "Bière test", "Nonempty localized name on an unrelated product")
        check(translations[0].country == "BE" && translations[0].style == "Blonde ale", "Multilingual manufacturing place and style")
        check(translations[1].country.isEmpty && translations[1].family == "Lager", "Ambiguous manufacturing places stay unset")
        check(translations[2].style == "Stout" && translations[2].abv == nil && translations[3].ibu == nil, "No cross-variant details")
        check(translations[4].name == "Test brewery", "Language marker is never a name")
        let unfilled = try Catalog.decode(Data(#"{"product":{"code":"5601164907492","categories_tags":["en:Bebidas","en:Bebidas alcohólicas","en:Cervezas"],"product_name":"Super Bock","brands":"Super Bock","nutriments":{"alcohol_100g":5.2}}}"#.utf8))[0]
        let original = BeerReference.shared.completing(unfilled)
        check(original.country == "PT" && !original.style.isEmpty && original.ibu == nil && original.family == "Lager", "Automatic archive match")
        check(BeerReference(path: nil).completing(unfilled) == unfilled, "Graceful fallback without the optional database")
        let ref = BeerReference.shared
        guard let ranker = MatchModel.bundled else { fatalError("Missing or invalid ranker") }
        func ranked(_ name: String, _ maker: String = "") -> Beer? {
            ranker.match(Beer(name: name, brewery: maker), in: ref)
        }
        check(ranked("Pilsner Urquell")?.country == "CZ", "Full product without brewery")
        check(ranked("Blunderbuss Barleywine")?.brewery == "Cambridge Brewing Company",
              "A popular suffix keeps a unique full product")
        check(ranked("Goat Milk Stout") == nil, "Competing brewery beyond the first page of suffix matches")
        check(ranked("Summer Ale") == nil, "Crowded full name remains ambiguous")
        check(ranked("Blunderbuss Barleywine", "Another brewery") == nil, "Popular suffix respects brewery conflicts")
        check(ranked("Blunderbuss Barleywine 0.0") == nil, "Popular suffix preserves variants")
        check(ranked("BrewDog Punk IPA") == nil, "Competing name and brewery matches")
        check(ranked("Punk IPA", "BrewDog")?.country == "GB", "Confirmed brewery")
        check(ranked("Delirium Tremens 33 cl")?.abv == 8.5, "Package size")
        check(ranked("Hoppel Hammer", "Whitewater")?.country == "GB", "Spacing difference")
        check(ranked("Carls berg", "Carlsberg") == nil, "Conflicting regional producers")
        check(ranked("Pale Lager") == nil && ranked("IPA") == nil, "No style-only match")
        check(ranked("Guinness Draught 0.0")?.abv ?? 0 == 0, "No crossover to alcoholic version")
        let lowAlcohol = ranked("Birra Moretti Zero")
        check(lowAlcohol?.country == "IT" && lowAlcohol?.abv == nil, "Archive cannot distinguish low ABV bounds")
        check(LabelFacts(text: "< 0,05% vol").abv == nil && LabelFacts(text: "Under 0.5% ABV").abv == nil,
              "Upper bounds are not exact measurements")
        check(LabelFacts(text: "0,0% vol").abv == 0, "Explicit zero on package")
        check(ranked("Delirium Tremens Reserve") == nil, "Keep variant words")
        check(ranked("Pilsner Urquell", "Another brewery") == nil, "Conflicting brewery")
        check(ranker.match(Beer(name: "Delirium Tremens", abv: 4.2), in: ref) == nil, "Respect known strength")
        check(ranker.match(Beer(name: "Pilsner Urquell"), in: BeerReference(path: nil)) == nil, "No archive")
        let draft = Beer(name: "Delirium Tremens", favorite: true, codes: ["5412186000098"],
                         label: Data([1, 2]), tastings: [Tasting(score: 87, notes: "Spicy")])
        let lines = ["8,2% vol", "IBU: 28", "Brewed in Belgium", "Cor: Dourada", "Ingredients: Barley, hops"]
        let details = Suggestions.review(draft, lines: lines)
        check(details.filter { $0.field == .abv }.map(\.value) == ["8.2", "8.5"], "Show competing strengths")
        check(details.filter { $0.field == .country }.map(\.value) == ["BE"], "Prefer package for same origin")
        check(details.first { $0.field == .ingredients }?.value == "Barley, hops", "Explicit ingredients")
        check(details.first { $0.field == .color }?.value == "Dourada", "Portuguese color")
        var partial = draft
        details.first { $0.field == .ibu }?.apply(to: &partial)
        var expected = draft
        expected.ibu = 28
        check(partial == expected, "Only requested field changes")
        partial.abv = 7
        details.first { $0.field == .abv }?.apply(to: &partial)
        check(partial.abv == 7, "Never overwrite an edit")
        details.first { $0.field == .brewery }?.apply(to: &partial)
        check(partial.usesReference && partial.brewery == "Brouwerij Huyghe", "Credit applied archive detail")
        let offline = Suggestions.review(draft, lines: ["Alc.", "8,5%", "25 IBU"], archive: BeerReference(path: nil), model: nil)
        check(offline.map(\.value) == ["8.5", "25.0"], "Split label without model or index")
        check(Suggestions.review(draft, lines: ["100% malt", "Sold in Spain"], model: nil).isEmpty,
              "Ignore ingredients percentages and sales markets")
        check(Suggestions.review(partial, lines: lines).allSatisfy { ![.abv, .ibu, .brewery].contains($0.field) },
              "Only offer missing values")
        for (name, brand, country) in [("Pilsner Urquell","Pilsner Urquell","CZ"),("Krombacher Pils","Krombacher","DE"),
                                       ("Asahi Super Dry","Asahi","JP"),("Corona Extra","Corona","MX"),
                                       ("Guinness Draught","Guinness","IE"),("Sapporo Premium Beer","Sapporo","JP"),
                                       ("Yakima Red","Meantime","GB"),("Leffe Blonde","Leffe","BE")] {
            let item = ref.completing(Beer(name: name, brewery: brand))
            check(item.country == country && item.referenceID != nil && !item.style.isEmpty && item.abv != nil, "Archive match for " + name)
        }
        check(ref.suggestion(for: Beer(name:"Australian Lager")) == nil, "No uncorroborated match on a generic label")
        let unseen = Beer(name: "New seasonal ale", brewery: "BrewDog", sourceCode: "75041670")
        check(ref.completing(unseen).country.isEmpty && ref.brewerySuggestion(for: unseen)?.country == "GB", "A brand needs confirmation")
        check(ref.brewerySuggestion(for: unseen)?.abv == nil, "No strength borrowed from the same brewery")
        check(ref.suggestion(for: Beer(name:"Michelob Ultra")) == nil, "No automatic choice for multiple producers")
        check(ref.suggestion(for: Beer(name:"Guinness Draught", brewery:"Guinness", abv:0)) == nil, "Zero-alcohol conflict")
        check(ref.suggestion(for: Beer(name:"Guinness Draught", brewery:"Guinness", country:"DE")) == nil, "Conflicting country")
        check(ref.suggestion(for: Beer(name:"Pale Ale", brewery:"Sierra Nevada")) == nil, "Generic name requires review")
        check(ref.suggestion(for: Beer(name:"Guinness Draught White", brewery:"Guinness")) == nil, "No partial variant")
        check(ref.search("BrewDog").contains { $0.brewery.key == "brewdog" }, "Offline brewery search")
        check(ref.search("Michelob Ultra").filter { $0.name.key == "michelob ultra" }.count > 1, "Alternatives available")
        check(ref.completing(beer).abv == 5.4 && ref.completing(beer).country == "GB", "Keep barcode strength over reference")
        let labelText = LabelFacts(text: "Hazy IPA\n5,7% vol.\nIBU: 24,5\nBrewed in Portugal")
        check(labelText.abv == 5.7 && labelText.ibu == 24.5 && labelText.style == "Hazy IPA" && labelText.country == "PT", "Read explicit units on a label")
        let noise = LabelFacts(text: "100% natural, 4% daily values. Imported by Germany")
        check(noise.abv == nil && noise.ibu == nil && noise.country.isEmpty, "Reject unrelated percentages and addresses")
        check(LabelFacts(text: "0.0% ABV").abv == 0 && LabelFacts(text: "5% vol 7% vol").abv == nil, "Zero or conflicting strengths")
        var linked = Beer(name: "My bottle", codes: ["75041670"])
        linked.enrich(from: dt)
        check(linked.codes == ["75041670","5412186000098"] && linked.name == "My bottle" && linked.ibu == nil && linked.country == "BE", "Name selection retains scanned code and fills details")
        check(!Catalog.isImageURL(URL(string:"https://images.openfoodfacts.org.fake.test/x")!), "Catalog host validation")
        let label = Data([1,2]), photo = Data([4,5]), newPhoto = Data([7,8])
        beer.label = label
        beer.country = "PT"
        beer.record(Tasting(score: 0, date: Date(timeIntervalSince1970: 1), place: "Funchal"))
        check(beer.picture == label, "Catalog fallback")
        beer.record(Tasting(score: 79, date: Date(timeIntervalSince1970: 2), place: "Funchal", photo: photo))
        check(beer.picture == photo && beer.label == label, "Personal first")
        beer.record(Tasting(score: 100, date: Date(timeIntervalSince1970: 3), place: "Porto"))
        check(beer.picture == photo && beer.rating == 10, "No photo preserves cover")
        beer.record(Tasting(score: 99, date: Date(timeIntervalSince1970: 0), place: "Porto", photo: newPhoto))
        check(beer.picture == newPhoto && beer.photos.count == 2, "All photos retained")
        beer.cover = .catalog
        check(beer.picture == label, "Select catalog")
        beer.cover = .personal(beer.photos[1].id)
        check(beer.picture == photo, "Select older photo")
        let origin = PlaceGroup.groups([beer], tasted: false)
        check(origin.count == 1 && origin[0].beers.count == 1, "Distinct beers by country")
        let places = PlaceGroup.groups([beer], tasted: true)
        check(places.count == 2 && places.first(where: { $0.name == "Funchal" })?.beers.mean == 7.9, "Place-specific latest score")
        check(places.first(where: { $0.name == "Porto" })?.beers.mean == 10, "Backdated tasting")
        let rows = NoteRow.parse("Super Bock - 7,5\nGuinness 8.6/10\nDuvel (9)\nTest – 0\nTen:10\nA - 11\nB - 9.02\nBad")
        check(rows.map(\.tenths) == [75,86,90,0,100,nil,nil,nil], "Parse and validate pasted scores")
        let initial = try NoteRow.applying(Array(rows.prefix(5)), to: [beer])
        check(initial.count == 6 && initial.first?.tastings.first?.date == nil, "No invented import date")
        mustFail("Duplicate requires review") { _ = try NoteRow.applying([rows[0]], to: initial) }
        var repeatRow = rows[0]
        repeatRow.mergeID = initial.first { $0.name == "Super Bock" }?.id
        let merged = try NoteRow.applying([repeatRow], to: initial)
        check(merged.count == 6 && merged.first?.tastings.count == 2, "Manual merge")
        var combined = NoteRow.parse("IPA - 8.5\nIPA - 9")
        combined[1].combine = true
        let batch = try NoteRow.applying(combined, to: [])
        check(batch.count == 1 && batch.first?.tastings.count == 2, "Merge in the same paste")
        let distinct = try NoteRow.applying([rows[1], rows[2]], to: [])
        check(distinct.count == 2 && distinct.allSatisfy { $0.country.isEmpty }, "No inferred countries")
        let localPhoto = try Pictures.compressed(Data(contentsOf: URL(fileURLWithPath: "Beerfolio/Assets.xcassets/AppIcon.appiconset/Icon.png")))
        check(Pictures.decode(localPhoto, limit: 64)?.width == 64, "Photo conversion and thumbnail")
        let backup = Archive(beers: merged)
        let restored = try Archive.read(backup.data())
        check(restored == merged && restored.last?.picture == photo, "JSON round trip including covers")
        check(String(decoding: backup.csv, as: UTF8.self).contains("Super Bock - 7,5"), "Original included in CSV")
        mustFail("Reject corrupt backup") { _ = try Archive.read(Data("broken".utf8)) }
        mustFail("Reject duplicate IDs") { _ = try [beer,beer].validated() }
        var invalid = beer
        invalid.tastings[0].score = 101
        mustFail("Reject out-of-range rating") { try invalid.validate() }
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let app = Library(folder: folder)
        defer { try? FileManager.default.removeItem(at: folder) }
        try app.replace(merged)
        mustFail("Reject bad save") { try app.replace([invalid]) }
        check(Library(folder: folder).beer(beer.id) == beer, "Relaunch after failed write")
        let encoder = PropertyListEncoder()
        let binary = try encoder.encode(beer)
        let decoded = try PropertyListDecoder().decode(Beer.self, from: binary)
        check(decoded == beer, "SwiftData payload round trip")
        var legacy = Beer(name: "My Super Bock", style: "My style", codes: original.codes, sourceCode: original.sourceCode)
        legacy.record(Tasting(score: 82, notes: "Keep me", photo: photo))
        try app.save(legacy)
        var filled = Library(folder: folder).beer(legacy.id)
        check(filled == legacy, "Opening the app does not silently change existing data")
        filled?.fillDetails(from: original)
        check(filled?.country == "PT" && filled?.ibu == nil && filled?.city == original.city, "Fill missing fields on request")
        check(filled?.style == "My style" && filled?.name == legacy.name && filled?.tastings == legacy.tastings && filled?.picture == photo, "Preserve edits and photos")
        let legacyData = try encoder.encode(legacy)
        var plist = try PropertyListSerialization.propertyList(from: legacyData, format: nil) as! [String: Any]
        plist["ibu"] = 19
        let oldPayload = try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0)
        check(try PropertyListDecoder().decode(Beer.self, from: oldPayload).ibu == 19, "Legacy integer IBU payload")
        linked.ibu = 24.5
        linked.record(Tasting(score: 93))
        check(try Archive.read(Archive(beers: [linked]).data())[0] == linked, "Fractional bitterness in backup")
        print("\(count) checks passed")
    }
}
