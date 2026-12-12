import Foundation
import SwiftUI

/// Référence au droit en vigueur repérée dans le texte d'un amendement.
struct ReferenceJuridique: Identifiable, Hashable {
    enum Genre: Hashable {
        case article(code: String, numero: String)
        case loi(numero: String)
    }

    var genre: Genre
    var libelle: String          // « Art. L162-1-7 · Code de la sécurité sociale »
    var plage: NSRange           // position dans le texte analysé

    var id: String {
        switch genre {
        case .article(let c, let n): return "art|\(c)|\(n)"
        case .loi(let n): return "loi|\(n)"
        }
    }

    /// Lien interne interprété par l'app (ouvre Légifrance dans un onglet).
    var lienInterne: URL? {
        var c = URLComponents()
        c.scheme = "veillelf"
        switch genre {
        case .article(let code, let numero):
            c.host = "article"
            c.queryItems = [URLQueryItem(name: "code", value: code), URLQueryItem(name: "num", value: numero)]
        case .loi(let numero):
            c.host = "loi"
            c.queryItems = [URLQueryItem(name: "num", value: numero)]
        }
        return c.url
    }

    /// Recherche sur le site Légifrance, utilisée quand l'API n'est pas configurée.
    var urlRechercheSite: URL? {
        switch genre {
        case .article(let code, let numero): return LegifranceAPI.urlRechercheSite("article \(numero) \(code)")
        case .loi(let numero): return LegifranceAPI.urlRechercheSite("loi n° \(numero)")
        }
    }

    static func depuisLienInterne(_ url: URL) -> Genre? {
        guard url.scheme == "veillelf",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return nil }
        let valeur = { (nom: String) in items.first { $0.name == nom }?.value }
        switch url.host {
        case "article":
            guard let c = valeur("code"), let n = valeur("num") else { return nil }
            return .article(code: c, numero: n)
        case "loi":
            guard let n = valeur("num") else { return nil }
            return .loi(numero: n)
        default: return nil
        }
    }
}

enum ReferencesJuridiques {
    /// Codes reconnus (intitulés officiels, tels que Légifrance les utilise dans ses filtres).
    static let codes: [String] = [
        "Code civil", "Code de procédure civile", "Code de commerce", "Code pénal", "Code des communes",
        "Code de l'urbanisme", "Code de justice administrative", "Code de l'action sociale et des familles",
        "Code de l'énergie", "Code de l'entrée et du séjour des étrangers et du droit d'asile",
        "Code de l'expropriation pour cause d'utilité publique", "Code de l'organisation judiciaire",
        "Code de la commande publique", "Code de la consommation", "Code de la construction et de l'habitation",
        "Code de la défense", "Code de la justice pénale des mineurs", "Code de la mutualité",
        "Code de la propriété intellectuelle", "Code de la route", "Code de la santé publique",
        "Code de la sécurité intérieure", "Code de la sécurité sociale", "Code de la voirie routière",
        "Code des procédures civiles d'exécution", "Code de procédure pénale", "Code des assurances",
        "Code des douanes", "Code des impositions sur les biens et services", "Code des juridictions financières",
        "Code des pensions civiles et militaires de retraite", "Code des pensions militaires d'invalidité et des victimes de guerre",
        "Code des postes et des communications électroniques", "Code des relations entre le public et l'administration",
        "Code du travail", "Code du cinéma et de l'image animée", "Code du domaine de l'Etat",
        "Code du domaine public fluvial et de la navigation intérieure", "Code du patrimoine", "Code du service national",
        "Code du sport", "Code forestier (nouveau)", "Code général de la fonction publique",
        "Code général de la propriété des personnes publiques", "Code général des collectivités territoriales",
        "Code général des impôts", "Code général des impôts, annexe IV", "Code minier (nouveau)",
        "Code monétaire et financier", "Code pénitentiaire", "Code rural et de la pêche maritime", "Code électoral",
        "Livre des procédures fiscales", "Code de l'environnement", "Code de l'éducation", "Code de la recherche",
        "Code des transports", "Code du travail maritime", "Code des ports maritimes", "Code de la défense",
    ].reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }

    /// Variantes écrites dans les textes (« code forestier » sans « (nouveau) »…) → intitulé officiel.
    private static let variantes: [String: String] = {
        var d: [String: String] = [:]
        for c in codes {
            let court = c.replacingOccurrences(of: " (nouveau)", with: "")
                .replacingOccurrences(of: ", annexe IV", with: "")
            d[minuscule(c)] = c
            if d[minuscule(court)] == nil { d[minuscule(court)] = c }
        }
        return d
    }()

    private static func minuscule(_ s: String) -> String {
        s.lowercased().replacingOccurrences(of: "’", with: "'")
    }

    private static let suffixesLatins = "bis|ter|quater|quinquies|sexies|septies|octies|nonies|decies|undecies|duodecies|terdecies|quaterdecies|quindecies|sexdecies|septdecies|octodecies|novodecies|vicies|unvicies|duovicies|tervicies"

    private static let motifNumero =
        "(?:L\\.?\\s?O\\.?|LO|L|R|D|A)?\\.?\\s?\\d+(?:\\s?[-–‑‐]\\s?\\d+)*(?:\\s(?:\(suffixesLatins))\\b)?(?:\\s(?:0\\s)?[A-Z]{1,2}\\b)?"

    private static let regexArticles: NSRegularExpression? = {
        let noms = variantes.keys.sorted { $0.count > $1.count }
            .map { NSRegularExpression.escapedPattern(for: $0) }
            .joined(separator: "|")
        let liste = "\(motifNumero)(?:\\s*(?:,|et|à)\\s*\(motifNumero))*"
        let motif = "\\barticles?\\s+(\(liste))\\s+(du\\s+même\\s+code|du\\s+présent\\s+code|dudit\\s+code|du\\s+(?:\(noms)))"
        return try? NSRegularExpression(pattern: motif, options: [.caseInsensitive])
    }()

    private static let regexNumero: NSRegularExpression? =
        try? NSRegularExpression(pattern: motifNumero, options: [])

    private static let regexLois: NSRegularExpression? =
        try? NSRegularExpression(pattern: "\\bloi\\s+(?:organique\\s+)?n°\\s?(\\d{2,4}-\\d+)(?:\\s+du\\s+\\d{1,2}(?:er)?\\s+\\p{L}+\\s+\\d{4})?",
                                 options: [.caseInsensitive])

    /// Normalise un numéro pour Légifrance : « L. 162-1-7 » → « L162-1-7 ».
    static func normaliser(_ numero: String) -> String {
        var s = numero.replacingOccurrences(of: "[–‑‐]", with: "-", options: .regularExpression)
            .replacingOccurrences(of: "\u{00A0}", with: " ")
        s = s.replacingOccurrences(of: "\\s*-\\s*", with: "-", options: .regularExpression)
        s = s.replacingOccurrences(of: "^([A-Z]+)\\.?\\s?(?:([A-Z])\\.?\\s?)?(?=\\d)", with: "$1$2", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespaces)
    }

    /// Toutes les références d'un texte, dans l'ordre (une par numéro d'article).
    static func extraire(_ texte: String) -> [ReferenceJuridique] {
        let source = texte.replacingOccurrences(of: "’", with: "'")  // même longueur : les positions restent valables
        let ns = source as NSString
        var dernierCode: String?
        var trouvailles: [ReferenceJuridique] = []
        regexArticles?.enumerateMatches(in: source, range: NSRange(location: 0, length: ns.length)) { m, _, _ in
            guard let m, m.numberOfRanges >= 3 else { return }
            let brutCode = minuscule(ns.substring(with: m.range(at: 2)))
                .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            let code: String?
            if brutCode.contains("même") || brutCode.contains("présent") || brutCode.hasPrefix("dudit") {
                code = dernierCode
            } else {
                code = variantes[String(brutCode.dropFirst(3))]   // sans « du »
            }
            guard let code else { return }
            dernierCode = code
            let plageListe = m.range(at: 1)
            regexNumero?.enumerateMatches(in: source, range: plageListe) { n, _, _ in
                guard let n else { return }
                let numero = normaliser(ns.substring(with: n.range))
                guard numero.contains(where: \.isNumber) else { return }
                trouvailles.append(ReferenceJuridique(
                    genre: .article(code: code, numero: numero),
                    libelle: "Art. \(numero) · \(code)",
                    plage: n.range))
            }
        }
        regexLois?.enumerateMatches(in: source, range: NSRange(location: 0, length: ns.length)) { m, _, _ in
            guard let m else { return }
            let numero = ns.substring(with: m.range(at: 1))
            let libelle = ns.substring(with: m.range).replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            trouvailles.append(ReferenceJuridique(genre: .loi(numero: numero),
                                                  libelle: libelle.prefix(1).uppercased() + libelle.dropFirst(),
                                                  plage: m.range))
        }
        return trouvailles.sorted { $0.plage.location < $1.plage.location }
    }

    /// Références distinctes (pour la rubrique « Droit cité »).
    static func distinctes(_ textes: [String]) -> [ReferenceJuridique] {
        var vues = Set<String>()
        var out: [ReferenceJuridique] = []
        for t in textes {
            for r in extraire(t) where !vues.contains(r.id) {
                vues.insert(r.id)
                out.append(r)
            }
        }
        return out
    }

    /// Texte avec les références transformées en liens cliquables.
    static func texteAvecLiens(_ texte: String) -> AttributedString {
        let ns = texte as NSString
        let resultat = NSMutableAttributedString(string: texte)
        for r in extraire(texte) {
            guard let url = r.lienInterne, r.plage.location + r.plage.length <= ns.length else { continue }
            resultat.addAttribute(.link, value: url, range: r.plage)
        }
        var a = (try? AttributedString(resultat, including: \.foundation)) ?? AttributedString(texte)
        let plages = a.runs.filter { $0.link != nil }.map(\.range)
        for p in plages {
            a[p].foregroundColor = Color.accentColor
            a[p].underlineStyle = Text.LineStyle(pattern: .dot)
        }
        return a
    }
}
