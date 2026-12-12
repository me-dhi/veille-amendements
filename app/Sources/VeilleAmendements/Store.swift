import AppKit
import Foundation
import SwiftUI
import UserNotifications

/// Rubriques de la barre latérale, comme les boîtes aux lettres de Mail.
enum Rubrique: Hashable {
    case tous
    case nonLus
    case suivis
    case recents
    case dossier(String)
    case examen(String)
    case filtre(FiltreIntelligent)
}

enum FiltreIntelligent: String, CaseIterable, Hashable, Identifiable {
    case gouvernement, rapporteurs, adoptes, irrecevables, enDiscussion
    var id: String { rawValue }

    var titre: String {
        switch self {
        case .gouvernement: return "Gouvernement"
        case .rapporteurs: return "Rapporteurs"
        case .adoptes: return "Adoptés"
        case .irrecevables: return "Irrecevables"
        case .enDiscussion: return "À discuter"
        }
    }

    var icone: String {
        switch self {
        case .gouvernement: return "building.columns"
        case .rapporteurs: return "person.text.rectangle"
        case .adoptes: return "checkmark.circle"
        case .irrecevables: return "nosign"
        case .enDiscussion: return "text.bubble"
        }
    }

    func correspond(_ a: Amendement) -> Bool {
        switch self {
        case .gouvernement: return a.estGouvernement
        case .rapporteurs: return a.estRapporteur
        case .adoptes: return a.sort == "Adopté"
        case .irrecevables: return a.etat.hasPrefix("Irrecevable")
        case .enDiscussion: return a.etat == "A discuter"
        }
    }
}

@MainActor
final class Store: ObservableObject {
    static let shared = Store()

    // Réglages (partagés avec la fenêtre Réglages via @AppStorage)
    @AppStorage("depot") var depot: String = ""
    @AppStorage("branche") var branche: String = "main"
    @AppStorage("notifications") var notificationsActives: Bool = true
    @AppStorage("intervalleMinutes") var intervalleMinutes: Int = 5

    // Données
    @Published private(set) var index: IndexCollecte?
    @Published private(set) var amendements: [String: Amendement] = [:]
    @Published private(set) var evenements: [Evenement] = []
    @Published private(set) var dernierEvenementParUID: [String: Date] = [:]
    @Published private(set) var details: [String: DetailAmendement] = [:]
    @Published private(set) var chargement = false
    @Published var erreur: String?
    @Published private(set) var derniereActualisation: Date?

    // État local (lu / suivi), conservé sur le Mac
    @Published private(set) var lus: [String: Date] = [:]
    @Published private(set) var suivis: Set<String> = []

    private var examensCharges: [String: String] = [:]  // uid examen -> maj
    private var parExamen: [String: [String]] = [:]     // uid examen -> uids amendements
    private var boucle: Task<Void, Never>?
    private let defaults = UserDefaults.standard
    private let session: URLSession

    private init() {
        let conf = URLSessionConfiguration.default
        conf.urlCache = URLCache(memoryCapacity: 64 << 20, diskCapacity: 512 << 20)
        conf.requestCachePolicy = .useProtocolCachePolicy
        conf.timeoutIntervalForRequest = 60
        session = URLSession(configuration: conf)

        if defaults.object(forKey: "premiereOuverture") == nil {
            defaults.set(Date(), forKey: "premiereOuverture")
        }
        if let data = defaults.data(forKey: "lus"),
           let d = try? JSONDecoder().decode([String: Date].self, from: data) { lus = d }
        suivis = Set(defaults.stringArray(forKey: "suivis") ?? [])
    }

    var premiereOuverture: Date { defaults.object(forKey: "premiereOuverture") as? Date ?? Date() }
    var estConfigure: Bool { depot.contains("/") }

    // MARK: Actualisation

    func demarrer() {
        guard boucle == nil else { return }
        demanderAutorisationNotifications()
        boucle = Task { [weak self] in
            while !Task.isCancelled {
                await self?.actualiser()
                let minutes = max(1, self?.intervalleMinutes ?? 5)
                try? await Task.sleep(nanoseconds: UInt64(minutes) * 60 * 1_000_000_000)
            }
        }
    }

    private func urlBrute(_ chemin: String) -> URL? {
        let d = depot.trimmingCharacters(in: .whitespaces)
        return URL(string: "https://raw.githubusercontent.com/\(d)/\(branche)/\(chemin)")
    }

    private func telecharger<T: Decodable>(_ chemin: String, _ type: T.Type) async throws -> T {
        guard let url = urlBrute(chemin) else { throw URLError(.badURL) }
        let (data, rep) = try await session.data(from: url)
        if let http = rep as? HTTPURLResponse, http.statusCode != 200 {
            throw NSError(domain: "Veille", code: http.statusCode, userInfo: [
                NSLocalizedDescriptionKey: http.statusCode == 404
                    ? "Fichier introuvable sur GitHub (\(chemin)). La première collecte est-elle terminée ?"
                    : "GitHub a répondu \(http.statusCode) pour \(chemin)"])
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    func actualiser() async {
        guard estConfigure, !chargement else { return }
        chargement = true
        defer { chargement = false }
        do {
            let idx = try await telecharger("data/index.json", IndexCollecte.self)
            let examensActuels = Set(idx.dossiers.flatMap { $0.examens.map(\.uid) })

            // Examens retirés du suivi
            for (ex, uids) in parExamen where !examensActuels.contains(ex) {
                for u in uids { amendements.removeValue(forKey: u) }
                parExamen.removeValue(forKey: ex)
                examensCharges.removeValue(forKey: ex)
            }

            // Examens nouveaux ou modifiés depuis le dernier passage
            var nouveauxAmdts = amendements
            for dossier in idx.dossiers {
                for ex in dossier.examens where examensCharges[ex.uid] != (ex.maj ?? idx.maj) {
                    let f = try await telecharger(ex.fichier, FichierExamen.self)
                    for u in parExamen[ex.uid] ?? [] { nouveauxAmdts.removeValue(forKey: u) }
                    var uids: [String] = []
                    for var a in f.amendements {
                        a.dossierUID = dossier.uid
                        a.dossierNom = dossier.nom
                        a.examenUID = ex.uid
                        a.organe = ex.organeCourt
                        a.lecture = ex.lecture
                        nouveauxAmdts[a.uid] = a
                        uids.append(a.uid)
                    }
                    parExamen[ex.uid] = uids
                    examensCharges[ex.uid] = ex.maj ?? idx.maj
                }
            }
            amendements = nouveauxAmdts

            let ch = try await telecharger("data/changements.json", FichierChangements.self)
            let anciens = Set(evenements.map(\.id))
            evenements = ch.evenements
            var derniers: [String: Date] = [:]
            for e in ch.evenements {
                let d = e.date
                if d > (derniers[e.uid] ?? .distantPast) { derniers[e.uid] = d }
            }
            dernierEvenementParUID = derniers
            index = idx
            erreur = idx.statut == "erreur" ? "Dernière collecte en échec : \(idx.message ?? "")" : nil
            derniereActualisation = Date()
            notifierNouveautes(ch.evenements, dejaVus: anciens)
        } catch {
            erreur = error.localizedDescription
        }
    }

    // MARK: Lu / non lu / suivi

    func estNonLu(_ uid: String) -> Bool {
        if lus[uid] == .distantPast { return true }  // marqué « non lu » à la main
        guard let d = dernierEvenementParUID[uid], d > premiereOuverture else { return false }
        return d > (lus[uid] ?? .distantPast)
    }

    func marquerLu(_ uid: String, _ lu: Bool = true) {
        lus[uid] = lu ? Date() : .distantPast
        if let data = try? JSONEncoder().encode(lus) { defaults.set(data, forKey: "lus") }
    }

    func toutMarquerLu(_ uids: [String]) {
        let maintenant = Date()
        for u in uids { lus[u] = maintenant }
        if let data = try? JSONEncoder().encode(lus) { defaults.set(data, forKey: "lus") }
    }

    func estSuivi(_ uid: String) -> Bool { suivis.contains(uid) }

    func basculerSuivi(_ uid: String) {
        if suivis.contains(uid) { suivis.remove(uid) } else { suivis.insert(uid) }
        defaults.set(Array(suivis), forKey: "suivis")
    }

    // MARK: Listes

    /// Sélection brute d'une rubrique, sans tri (rapide : sert aussi aux compteurs)
    private func selection(_ rubrique: Rubrique) -> [Amendement] {
        switch rubrique {
        case .tous: return Array(amendements.values)
        case .nonLus: return amendements.values.filter { estNonLu($0.uid) }
        case .suivis: return suivis.compactMap { amendements[$0] }
        case .recents:
            let limite = Date().addingTimeInterval(-24 * 3600)
            return dernierEvenementParUID.filter { $0.value > limite }.compactMap { amendements[$0.key] }
        case .dossier(let d): return amendements.values.filter { $0.dossierUID == d }
        case .examen(let e): return (parExamen[e] ?? []).compactMap { amendements[$0] }
        case .filtre(let f): return amendements.values.filter(f.correspond)
        }
    }

    func liste(_ rubrique: Rubrique, recherche: String) -> [Amendement] {
        var res = selection(rubrique)
        let q = recherche.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty {
            res = res.filter {
                $0.num.localizedCaseInsensitiveContains(q) || $0.art.localizedCaseInsensitiveContains(q)
                    || $0.aut.localizedCaseInsensitiveContains(q) || $0.grp.localizedCaseInsensitiveContains(q)
                    || $0.statut.localizedCaseInsensitiveContains(q)
            }
        }
        // Les plus récemment modifiés d'abord, puis par date de dépôt, puis par numéro
        return res.sorted { a, b in
            let ea = dernierEvenementParUID[a.uid] ?? .distantPast
            let eb = dernierEvenementParUID[b.uid] ?? .distantPast
            if ea != eb { return ea > eb }
            if a.ddep != b.ddep { return a.ddep > b.ddep }
            return a.num.localizedStandardCompare(b.num) == .orderedDescending
        }
    }

    func titre(_ rubrique: Rubrique) -> String {
        switch rubrique {
        case .tous: return "Tous"
        case .nonLus: return "Non lus"
        case .suivis: return "Suivis"
        case .recents: return "Dernières 24 h"
        case .dossier(let d): return index?.dossiers.first { $0.uid == d }?.nom ?? "Dossier"
        case .examen(let e):
            for d in index?.dossiers ?? [] {
                if let ex = d.examens.first(where: { $0.uid == e }) { return "\(d.nom) · \(ex.organeCourt)" }
            }
            return "Examen"
        case .filtre(let f): return f.titre
        }
    }

    /// Ordre d'une liasse : par texte et lecture, puis ordre de passage, puis numéro.
    func ordreLiasse(_ liste: [Amendement]) -> [Amendement] {
        liste.sorted { a, b in
            if a.texteLibelle != b.texteLibelle { return a.texteLibelle < b.texteLibelle }
            if a.ordreTri != b.ordreTri { return a.ordreTri < b.ordreTri }
            return a.numeroTri < b.numeroTri
        }
    }

    /// Amendements d'un examen (une liasse), dans l'ordre de passage.
    func liasse(_ examen: String) -> [Amendement] {
        ordreLiasse((parExamen[examen] ?? []).compactMap { amendements[$0] })
    }

    func compte(_ rubrique: Rubrique) -> Int {
        switch rubrique {
        case .tous: return amendements.count
        case .examen(let e): return parExamen[e]?.count ?? 0
        default: return selection(rubrique).count
        }
    }

    // MARK: Détail (téléchargé à la demande sur le site de l'Assemblée)

    func chargerDetail(_ a: Amendement) async {
        guard details[a.uid] == nil,
              let url = URL(string: "https://www.assemblee-nationale.fr/dyn/opendata/\(a.uid).json") else { return }
        do {
            let (data, rep) = try await session.data(from: url)
            guard (rep as? HTTPURLResponse)?.statusCode == 200,
                  let racine = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                details[a.uid] = DetailAmendement(dispositif: "Le texte détaillé n'est pas encore publié en open data. Utilisez « Ouvrir sur le site ».")
                return
            }
            func champ(_ chemin: String...) -> Any? {
                var courant: Any? = racine
                for c in chemin { courant = (courant as? [String: Any])?[c] }
                return courant
            }
            var d = DetailAmendement()
            d.dispositif = Texte.depuisHTML(champ("corps", "contenuAuteur", "dispositif") as? String ?? "")
            d.expose = Texte.depuisHTML(champ("corps", "contenuAuteur", "exposeSommaire") as? String ?? "")
            d.signataires = Texte.depuisHTML(champ("signataires", "libelle") as? String ?? "")
            if let liste = champ("signataires", "cosignataires", "acteurRef") as? [Any] {
                d.nbCosignataires = liste.count
            } else if champ("signataires", "cosignataires", "acteurRef") is String {
                d.nbCosignataires = 1
            }
            d.division = champ("pointeurFragmentTexte", "division", "titre") as? String ?? ""
            d.dateDepot = champ("cycleDeVie", "dateDepot") as? String ?? ""
            d.datePublication = champ("cycleDeVie", "datePublication") as? String ?? ""
            d.dateSort = champ("cycleDeVie", "dateSort") as? String ?? ""
            details[a.uid] = d
        } catch {
            details[a.uid] = DetailAmendement(dispositif: "Impossible de charger le détail : \(error.localizedDescription)")
        }
    }

    // MARK: Notifications macOS

    private func demanderAutorisationNotifications() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    private func notifierNouveautes(_ tous: [Evenement], dejaVus: Set<String>) {
        let cle = "dernierEvenementNotifie"
        let reference = defaults.object(forKey: cle) as? Date ?? Date()
        let nouveaux = tous.filter { $0.date > reference && !dejaVus.contains($0.id) }
        if let plusRecent = tous.map(\.date).max(), plusRecent > reference {
            defaults.set(plusRecent, forKey: cle)
        } else if defaults.object(forKey: cle) == nil {
            defaults.set(Date(), forKey: cle)
        }
        guard notificationsActives, !nouveaux.isEmpty else { return }

        let contenu = UNMutableNotificationContent()
        contenu.sound = .default
        if nouveaux.count <= 3 {
            for e in nouveaux {
                let c = UNMutableNotificationContent()
                c.title = "\(e.dossier_nom) · \(e.organe)"
                c.subtitle = e.resume
                c.body = "\(e.aut)\(e.grp.isEmpty ? "" : " (\(e.grp))") — \(e.art)"
                c.sound = .default
                c.userInfo = ["uid": e.uid]
                envoyer(c, id: e.id)
            }
        } else {
            let nb = Dictionary(grouping: nouveaux, by: \.type)
            contenu.title = "\(nouveaux.count) changements sur les amendements"
            var parties: [String] = []
            if let n = nb["nouveau"]?.count { parties.append("\(n) nouveau\(n > 1 ? "x" : "")") }
            if let n = nb["sort"]?.count { parties.append("\(n) sort\(n > 1 ? "s" : "")") }
            if let n = nb["etat"]?.count { parties.append("\(n) changement\(n > 1 ? "s" : "") d'état") }
            contenu.body = parties.joined(separator: " · ")
            envoyer(contenu, id: "resume-\(Date().timeIntervalSince1970)")
        }
    }

    private func envoyer(_ c: UNMutableNotificationContent, id: String) {
        let req = UNNotificationRequest(identifier: id, content: c, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }
}

// MARK: - Conversion HTML → texte

enum Texte {
    @MainActor
    static func depuisHTML(_ html: String) -> String {
        guard !html.isEmpty else { return "" }
        let enveloppe = "<meta charset=\"utf-8\">" + html
        guard let data = enveloppe.data(using: .utf8),
              let attr = try? NSAttributedString(
                data: data,
                options: [.documentType: NSAttributedString.DocumentType.html,
                          .characterEncoding: String.Encoding.utf8.rawValue],
                documentAttributes: nil)
        else { return html }
        return attr.string
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
