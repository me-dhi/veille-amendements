import Foundation

// MARK: - Données publiées par la collecte (dossier data/ du dépôt)

struct IndexCollecte: Codable {
    var maj: String
    var statut: String
    var message: String?
    var dossiers: [DossierIndex]
    var derniere_collecte_complete: String?
}

struct DossierIndex: Codable, Hashable, Identifiable {
    var uid: String
    var nom: String
    var examens: [ExamenIndex]
    var id: String { uid }
}

struct ExamenIndex: Codable, Hashable, Identifiable {
    var uid: String
    var lecture: String
    var texte: String
    var organe: String
    var total: Int
    var fichier: String
    var maj: String?
    var id: String { uid }

    /// « Séance publique » → « Séance », « Finances » reste « Finances »
    var organeCourt: String {
        organe.replacingOccurrences(of: "Séance publique", with: "Séance")
    }
}

struct FichierExamen: Codable {
    var examen: String
    var dossier: String
    var dossier_nom: String?
    var organe: String
    var lecture: String
    var amendements: [Amendement]
}

struct Amendement: Codable, Hashable, Identifiable {
    var uid: String
    var num: String
    var art: String
    var aut: String
    var grp: String
    var etat: String
    var sort: String
    var dex: String
    var ddep: String
    var url: String
    var ord: Int?          // rang dans l'ordre de passage (ordre de la liasse)

    // Contexte ajouté par l'app au chargement (absent du JSON)
    var dossierUID: String = ""
    var dossierNom: String = ""
    var examenUID: String = ""
    var organe: String = ""
    var lecture: String = ""

    enum CodingKeys: String, CodingKey {
        case uid, num, art, aut, grp, etat, sort, dex, ddep, url, ord
    }

    var id: String { uid }

    /// Le sort s'il existe, sinon l'état (« En traitement », « Irrecevable »…)
    var statut: String { sort.isEmpty ? etat : sort }

    var estGouvernement: Bool { aut.localizedCaseInsensitiveContains("gouvernement") }
    var estRapporteur: Bool { aut.localizedCaseInsensitiveContains("rapporteur") }

    /// Date affichée dans la liste : examen si l'amendement a un sort, sinon dépôt
    var dateReference: String { (!sort.isEmpty && !dex.isEmpty) ? dex : ddep }

    // Clés de tri pour le tableau
    var texteLibelle: String {
        [dossierNom, organe, lecture].filter { !$0.isEmpty }.joined(separator: " · ")
    }
    var numeroTri: Int { Int(num.filter(\.isNumber)) ?? 0 }
    var ordreTri: Int { ord ?? Int.max }
    var auteurTri: String { aut.replacingOccurrences(of: "Mme ", with: "").replacingOccurrences(of: "M. ", with: "") }
}

struct Evenement: Codable, Hashable, Identifiable {
    var id: String
    var ts: String
    var type: String      // nouveau | sort | etat
    var uid: String
    var num: String
    var art: String
    var aut: String
    var grp: String
    var url: String
    var avant: String
    var apres: String
    var dossier: String
    var dossier_nom: String
    var examen: String
    var organe: String
    var lecture: String

    var date: Date { Dates.iso(ts) ?? .distantPast }

    var resume: String {
        switch type {
        case "nouveau": return "Nouvel amendement n° \(num)"
        default: return "\(apres) · n° \(num)"
        }
    }
}

struct FichierChangements: Codable {
    var evenements: [Evenement]
    var maj: String?
}

// MARK: - Configuration (config.json à la racine du dépôt)

struct ConfigDepot: Codable, Equatable {
    var legislature: Int
    var dossiers: [DossierSuivi]
    var alertes: ReglesAlertes
}

struct DossierSuivi: Codable, Hashable, Identifiable {
    var uid: String
    var nom: String
    var id: String { uid }
}

struct ReglesAlertes: Codable, Equatable {
    var types: [String]
    var groupes_ou_auteurs: [String]
    var organes: [String]
    var articles: [String]
    var resume_au_dela_de: Int
}

struct DossierDisponible: Codable, Hashable, Identifiable {
    var uid: String
    var libelle: String
    var id: String { uid }
}

// MARK: - Détail d'un amendement (fiche JSON open data de l'Assemblée)

struct DetailAmendement {
    var dispositif: String = ""
    var expose: String = ""
    var signataires: String = ""
    var nbCosignataires: Int = 0
    var division: String = ""
    var dateDepot: String = ""
    var datePublication: String = ""
    var dateSort: String = ""
}

// MARK: - Outils de date

enum Dates {
    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static let jourFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Europe/Paris")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func iso(_ s: String) -> Date? { isoFormatter.date(from: s) }
    static func isoString(_ d: Date) -> String { isoFormatter.string(from: d) }
    static func jour(_ s: String) -> Date? { s.isEmpty ? nil : jourFormatter.date(from: s) }

    /// Format court façon Mail : heure aujourd'hui, « Hier », jour de semaine, sinon date
    static func courte(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return d.formatted(date: .omitted, time: .shortened) }
        if cal.isDateInYesterday(d) { return "Hier" }
        if let semaine = cal.date(byAdding: .day, value: -6, to: Date()), d > semaine {
            return d.formatted(.dateTime.weekday(.wide)).capitalized
        }
        return d.formatted(.dateTime.day().month(.abbreviated))
    }

    static func jourCourt(_ s: String) -> String {
        guard let d = jour(s) else { return "" }
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "Aujourd'hui" }
        if cal.isDateInYesterday(d) { return "Hier" }
        return d.formatted(.dateTime.day().month(.abbreviated))
    }

    static func jourLong(_ s: String) -> String {
        guard let d = jour(s) else { return s }
        return d.formatted(.dateTime.day().month(.wide).year())
    }
}
