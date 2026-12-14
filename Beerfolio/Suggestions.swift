import Foundation

struct DetailSuggestion: Identifiable {
    enum Field: String, CaseIterable {
        case brewery = "Brewery", country = "Origin", style = "Style", abv = "Alcohol"
        case ibu = "Bitterness", color = "Color", ingredients = "Ingredients"

        func value(in beer: Beer) -> String {
            switch self {
            case .brewery: return beer.brewery.clean
            case .country: return beer.country
            case .style: return beer.style.clean
            case .abv: return beer.abv.map { String($0) } ?? ""
            case .ibu: return beer.ibu.map { String($0) } ?? ""
            case .color: return beer.color.clean
            case .ingredients: return beer.ingredients.clean
            }
        }
    }

    let field: Field
    let value: String
    let evidence: String
    var archiveID: Int?
    var id: String { field.rawValue + "-" + value }
    var display: String {
        switch field {
        case .country: return Geography.name(value)
        case .abv: return value + "%"
        case .ibu: return (Double(value)?.formatted() ?? value) + " IBU"
        default: return value
        }
    }

    func apply(to beer: inout Beer) {
        guard field.value(in: beer).isEmpty else { return }
        switch field {
        case .brewery: beer.brewery = value
        case .country: beer.country = value
        case .style: beer.style = value
        case .abv: beer.abv = Double(value)
        case .ibu: beer.ibu = Double(value)
        case .color: beer.color = value
        case .ingredients: beer.ingredients = value
        }
        if let archiveID { beer.referenceID = archiveID }
    }
}

enum Suggestions {
    typealias Field = DetailSuggestion.Field

    static func review(_ beer: Beer, lines: [String], archive: BeerReference = .shared,
                       model: MatchModel? = .bundled) -> [DetailSuggestion] {
        let lines = lines.prefix(80).map { String($0.clean.prefix(350)) }.filter { !$0.isEmpty }
        let facts = LabelFacts(text: lines.joined(separator: "\n"))
        var result = [DetailSuggestion]()
        func add(_ field: Field, _ value: String, _ evidence: String, _ id: Int? = nil) {
            guard field.value(in: beer).isEmpty, !value.isEmpty,
                  !result.contains(where: { $0.field == field && $0.value.key == value.key }) else { return }
            result.append(DetailSuggestion(field: field, value: value, evidence: evidence, archiveID: id))
        }

        // Preserve competing measurements on different lines as separate choices.
        for line in lines {
            let f = LabelFacts(text: line)
            let excerpt = "Label · “\(line)”"
            if let abv = f.abv { add(.abv, String(abv), excerpt) }
            if let ibu = f.ibu { add(.ibu, String(ibu), excerpt) }
            add(.country, f.country, excerpt)
            if let separator = line.firstIndex(of: ":") {
                let key = String(line[..<separator]).key
                let value = String(line[line.index(after: separator)...]).clean
                switch key {
                case "color", "colour", "cor", "couleur": add(.color, value, excerpt)
                case "ingredients", "ingredientes", "zutaten": add(.ingredients, value, excerpt)
                case "brewery", "brewed by", "cervejeira", "brasserie": add(.brewery, value, excerpt)
                case "style", "estilo", "stil": add(.style, value, excerpt)
                default: break
                }
            } else if !f.style.isEmpty, line.key == f.style.key || line.key == beer.name.key {
                add(.style, f.style, excerpt)
            }
        }
        // Vision can split a measurement across two consecutive lines.
        for (first, second) in zip(lines, lines.dropFirst()) where first.count + second.count < 64 {
            let pair = first + " " + second
            let combined = LabelFacts(text: pair)
            if let abv = combined.abv, facts.abv == abv { add(.abv, String(abv), "Label · “\(pair)”") }
            if let ibu = combined.ibu, facts.ibu == ibu { add(.ibu, String(ibu), "Label · “\(pair)”") }
        }
        let nameStyle = LabelFacts.style(beer.name)
        if !nameStyle.isEmpty { add(.style, nameStyle, "Name · “\(beer.name)”") }

        var query = beer
        if let maker = result.first(where: { $0.field == .brewery }), query.brewery.clean.isEmpty {
            query.brewery = maker.value
        }
        if let match = model?.match(query, in: archive) {
            let source = "Archive · \(match.name) · \(match.brewery)"
            for field in [Field.brewery, .country, .style, .abv] {
                add(field, field.value(in: match), source, match.referenceID)
            }
        }
        return Field.allCases.flatMap { field in result.filter { $0.field == field } }
    }
}
