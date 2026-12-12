import Foundation

// MARK: - Modèles Légifrance

/// Ce qu'un onglet Légifrance doit afficher à l'ouverture.
struct CibleLegifrance: Codable, Hashable {
    var id = UUID()            // rend chaque onglet unique
    var recherche: String = ""
    var code: String? = nil
    var numero: String? = nil
    var articleID: String? = nil
}

enum PorteeLF: String, CaseIterable, Identifiable, Codable {
    case codes, lois, tout
    var id: String { rawValue }
    var titre: String {
        switch self {
        case .codes: return "Codes"
        case .lois: return "Lois et décrets"
        case .tout: return "Tout Légifrance"
        }
    }
    var fond: String {
        switch self {
        case .codes: return "CODE_DATE"
        case .lois: return "LODA_DATE"
        case .tout: return "ALL"
        }
    }
}

struct ResultatLF: Identifiable, Hashable, Codable {
    var id: String          // LEGIARTI… pour un article, identifiant du texte sinon
    var titre: String       // titre du code ou du texte
    var num: String         // numéro d'article (vide pour un texte)
    var extrait: String
    var section: String
    var estArticle: Bool
    var texteID: String?

    var libelle: String { num.isEmpty ? titre : "Article \(num)" }

    var urlSite: URL? {
        if estArticle {
            let chemin = titre.lowercased().hasPrefix("code") || titre.lowercased().hasPrefix("livre")
                ? "codes/article_lc" : "loda/article_lc"
            return URL(string: "https://www.legifrance.gouv.fr/\(chemin)/\(id)")
        }
        let chemin = id.hasPrefix("JORF") ? "jorf/id" : "loda/id"
        return URL(string: "https://www.legifrance.gouv.fr/\(chemin)/\(id)")
    }
}

struct VersionLF: Identifiable, Hashable {
    var id: String
    var etat: String
    var dateDebut: Date?
    var dateFin: Date?
}

struct ArticleLF: Identifiable, Hashable {
    var id: String
    var num: String
    var texte: String
    var etat: String
    var dateDebut: Date?
    var dateFin: Date?
    var titreTexte: String
    var chemin: [String]
    var nota: String
    var versions: [VersionLF]

    var enVigueur: Bool { etat.uppercased().hasPrefix("VIGUEUR") }

    var libelleEtat: String {
        switch etat.uppercased() {
        case let e where e.hasPrefix("VIGUEUR"): return "En vigueur"
        case "ABROGE", "ABROGE_DIFF": return "Abrogé"
        case "MODIFIE", "MODIFIE_MORT_NE": return "Version modifiée"
        case "PERIME": return "Périmé"
        case "ANNULE": return "Annulé"
        case "TRANSFERE": return "Transféré"
        case "": return ""
        default: return etat.capitalized
        }
    }

    var urlSite: URL? {
        let chemin = titreTexte.lowercased().hasPrefix("code") || titreTexte.lowercased().hasPrefix("livre")
            ? "codes/article_lc" : "loda/article_lc"
        return URL(string: "https://www.legifrance.gouv.fr/\(chemin)/\(id)")
    }

    var reference: String {
        titreTexte.isEmpty ? "Article \(num)" : "Article \(num) du \(titreTexte.prefix(1).lowercased() + titreTexte.dropFirst())"
    }
}

/// Nœud de table des matières d'un code (section ou article).
struct NoeudLF: Identifiable, Hashable {
    var id: String
    var titre: String
    var enfants: [NoeudLF]?
    var articleID: String?
    var abroge: Bool = false
}

// MARK: - Client de l'API Légifrance (portail PISTE)

actor LegifranceAPI {
    static let shared = LegifranceAPI()

    static let compteID = "piste-client-id"
    static let compteSecret = "piste-client-secret"

    private let base = "https://api.piste.gouv.fr/dila/legifrance/lf-engine-app/"
    private let urlJeton = URL(string: "https://oauth.piste.gouv.fr/api/oauth/token")!
    private var jeton: String?
    private var expiration = Date.distantPast
    private var idsCodes: [String: String] = [:]
    private var tables: [String: [NoeudLF]] = [:]

    enum Erreur: LocalizedError {
        case identifiantsManquants, identifiantsRefuses, http(Int, String), format(String), introuvable(String)
        var errorDescription: String? {
            switch self {
            case .identifiantsManquants:
                return "Ajoutez vos identifiants PISTE dans Réglages › Légifrance."
            case .identifiantsRefuses:
                return "PISTE a refusé les identifiants. Vérifiez le Client ID, le Client Secret et que l'API Légifrance est bien cochée pour votre application."
            case .http(let code, let msg):
                return "Légifrance a répondu \(code)\(msg.isEmpty ? "" : " : \(msg)")"
            case .format(let quoi):
                return "Réponse inattendue de Légifrance (\(quoi))."
            case .introuvable(let quoi):
                return "\(quoi) introuvable sur Légifrance."
            }
        }
    }

    static var estConfigure: Bool {
        !(Trousseau.lire(compte: compteID) ?? "").isEmpty && !(Trousseau.lire(compte: compteSecret) ?? "").isEmpty
    }

    // MARK: Authentification OAuth (client credentials)

    func reinitialiser() {
        jeton = nil
        expiration = .distantPast
    }

    func testerConnexion() async throws {
        reinitialiser()
        _ = try await jetonValide()
    }

    private func jetonValide() async throws -> String {
        if let j = jeton, Date() < expiration { return j }
        guard let id = Trousseau.lire(compte: Self.compteID), !id.isEmpty,
              let secret = Trousseau.lire(compte: Self.compteSecret), !secret.isEmpty else {
            throw Erreur.identifiantsManquants
        }
        var r = URLRequest(url: urlJeton)
        r.httpMethod = "POST"
        r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let champs = [("grant_type", "client_credentials"), ("client_id", id),
                      ("client_secret", secret), ("scope", "openid")]
        r.httpBody = Data(champs.map { "\($0.0)=\(Self.encoder($0.1))" }.joined(separator: "&").utf8)
        let (data, rep) = try await URLSession.shared.data(for: r)
        let code = (rep as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200,
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let nouveau = obj["access_token"] as? String else {
            if code == 400 || code == 401 { throw Erreur.identifiantsRefuses }
            throw Erreur.http(code, String(data: data.prefix(200), encoding: .utf8) ?? "")
        }
        let duree = (obj["expires_in"] as? NSNumber)?.doubleValue ?? 3600
        jeton = nouveau
        expiration = Date().addingTimeInterval(max(60, duree - 60))
        return nouveau
    }

    private static func encoder(_ s: String) -> String {
        var permis = CharacterSet.alphanumerics
        permis.insert(charactersIn: "-._~")
        return s.addingPercentEncoding(withAllowedCharacters: permis) ?? s
    }

    private func appeler(_ chemin: String, _ corps: [String: Any]) async throws -> [String: Any] {
        guard let url = URL(string: base + chemin) else { throw Erreur.format(chemin) }
        let donnees = try JSONSerialization.data(withJSONObject: corps)
        for tentative in 0..<2 {
            let j = try await jetonValide()
            var r = URLRequest(url: url)
            r.httpMethod = "POST"
            r.timeoutInterval = 60
            r.setValue("Bearer \(j)", forHTTPHeaderField: "Authorization")
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
            r.setValue("application/json", forHTTPHeaderField: "Accept")
            r.httpBody = donnees
            let (data, rep) = try await URLSession.shared.data(for: r)
            let code = (rep as? HTTPURLResponse)?.statusCode ?? 0
            if code == 401, tentative == 0 {
                reinitialiser()
                continue
            }
            guard (200..<300).contains(code) else {
                let msg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["message"] as? String
                throw Erreur.http(code, msg ?? "")
            }
            guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw Erreur.format(chemin)
            }
            return obj
        }
        throw Erreur.identifiantsRefuses
    }

    // MARK: Recherche

    private static func maintenantMs() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

    private static func jour() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Europe/Paris")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    private func requeteRecherche(fond: String, champs: [[String: Any]], filtres: [[String: Any]],
                                  taille: Int = 25, page: Int = 1) -> [String: Any] {
        ["fond": fond,
         "recherche": [
            "champs": champs,
            "filtres": filtres,
            "pageNumber": page,
            "pageSize": taille,
            "operateur": "ET",
            "sort": "PERTINENCE",
            "typePagination": "DEFAUT",
         ] as [String: Any]]
    }

    private static func champ(_ type: String, _ valeur: String, _ recherche: String) -> [String: Any] {
        ["typeChamp": type,
         "criteres": [["typeRecherche": recherche, "valeur": valeur, "operateur": "ET"]],
         "operateur": "ET"]
    }

    func rechercher(_ texte: String, portee: PorteeLF, page: Int = 1) async throws -> [ResultatLF] {
        var filtres: [[String: Any]] = []
        if portee != .tout {
            filtres.append(["facette": "DATE_VERSION", "singleDate": Self.maintenantMs()])
        }
        let corps = requeteRecherche(fond: portee.fond,
                                     champs: [Self.champ("ALL", texte, "TOUS_LES_MOTS_DANS_UN_CHAMP")],
                                     filtres: filtres, page: page)
        return Self.resultats(try await appeler("search", corps))
    }

    /// Article d'un code à partir de son numéro (« L162-1-7 », « 1609 nonies C »).
    func trouverArticle(code: String, numero: String) async throws -> ArticleLF {
        let corps = requeteRecherche(
            fond: "CODE_DATE",
            champs: [Self.champ("NUM_ARTICLE", numero, "EXACTE")],
            filtres: [["facette": "NOM_CODE", "valeurs": [code]],
                      ["facette": "DATE_VERSION", "singleDate": Self.maintenantMs()]],
            taille: 10)
        let res = Self.resultats(try await appeler("search", corps)).filter(\.estArticle)
        let cle = Self.cleNumero(numero)
        guard let r = res.first(where: { Self.cleNumero($0.num) == cle }) ?? res.first else {
            throw Erreur.introuvable("L'article \(numero) du \(code.lowercased())")
        }
        return try await article(r.id)
    }

    /// Texte de loi à partir de son numéro (« 2024-1234 »).
    func trouverLoi(numero: String) async throws -> ResultatLF {
        let corps = requeteRecherche(fond: "LODA_DATE",
                                     champs: [Self.champ("NUM", numero, "EXACTE")],
                                     filtres: [["facette": "DATE_VERSION", "singleDate": Self.maintenantMs()]],
                                     taille: 5)
        let res = Self.resultats(try await appeler("search", corps))
        guard let texte = res.first(where: { !$0.estArticle }) ?? res.first else {
            throw Erreur.introuvable("La loi n° \(numero)")
        }
        if texte.estArticle, let tid = texte.texteID {
            return ResultatLF(id: tid, titre: texte.titre, num: "", extrait: "", section: "", estArticle: false, texteID: tid)
        }
        return texte
    }

    // MARK: Consultation

    func article(_ id: String) async throws -> ArticleLF {
        let rep = try await appeler("consult/getArticle", ["id": id])
        guard let a = rep["article"] as? [String: Any] else { throw Erreur.format("article") }
        return Self.analyserArticle(a)
    }

    /// Identifiant LEGITEXT d'un code, à partir de son nom.
    func identifiantCode(_ nom: String) async throws -> String {
        if let id = idsCodes[nom] { return id }
        let corps = requeteRecherche(
            fond: "CODE_DATE", champs: [],
            filtres: [["facette": "NOM_CODE", "valeurs": [nom]],
                      ["facette": "DATE_VERSION", "singleDate": Self.maintenantMs()]],
            taille: 1)
        let res = Self.resultats(try await appeler("search", corps))
        guard let id = res.compactMap(\.texteID).first(where: { $0.hasPrefix("LEGITEXT") }) ?? res.first?.texteID else {
            throw Erreur.introuvable(nom)
        }
        idsCodes[nom] = id
        return id
    }

    func tableDesMatieres(code nom: String) async throws -> [NoeudLF] {
        if let t = tables[nom] { return t }
        let id = try await identifiantCode(nom)
        let rep = try await appeler("consult/legi/tableMatieres",
                                    ["textId": id, "date": Self.jour(), "nature": "CODE"])
        var racine = Self.noeuds(rep["sections"] as? [[String: Any]] ?? [])
        racine += Self.articles(rep["articles"] as? [[String: Any]] ?? [])
        guard !racine.isEmpty else { throw Erreur.format("table des matières") }
        tables[nom] = racine
        return racine
    }

    // MARK: Analyse des réponses

    static func resultats(_ rep: [String: Any]) -> [ResultatLF] {
        var out: [ResultatLF] = []
        var vus = Set<String>()
        for item in rep["results"] as? [[String: Any]] ?? [] {
            let titres = item["titles"] as? [[String: Any]] ?? []
            let titre = nettoyer(titres.first?["title"] as? String ?? item["title"] as? String ?? "")
            let texteID = titres.first?["cid"] as? String ?? titres.first?["id"] as? String ?? item["id"] as? String
            var nbArticles = 0
            for section in item["sections"] as? [[String: Any]] ?? [] {
                let titreSection = nettoyer(section["title"] as? String ?? "")
                for ex in section["extracts"] as? [[String: Any]] ?? [] {
                    guard (ex["type"] as? String ?? "articles") == "articles",
                          let id = ex["id"] as? String, !vus.contains(id) else { continue }
                    vus.insert(id)
                    let valeurs = (ex["values"] as? [String]) ?? []
                    out.append(ResultatLF(id: id, titre: titre, num: ex["num"] as? String ?? "",
                                          extrait: nettoyer(valeurs.joined(separator: " … ")),
                                          section: titreSection, estArticle: true, texteID: texteID))
                    nbArticles += 1
                }
            }
            if nbArticles == 0, let tid = texteID, !vus.contains(tid) {
                vus.insert(tid)
                out.append(ResultatLF(id: tid, titre: titre, num: "", extrait: "", section: "",
                                      estArticle: false, texteID: tid))
            }
        }
        return out
    }

    static func analyserArticle(_ a: [String: Any]) -> ArticleLF {
        let html = a["texteHtml"] as? String ?? ""
        let brut = a["texte"] as? String ?? ""
        let titresTexte = (a["textTitles"] as? [[String: Any]]) ?? []
        var titreTexte = titresTexte.first?["titre"] as? String ?? titresTexte.first?["titreCourt"] as? String ?? ""
        let contexte = a["context"] as? [String: Any]
        if titreTexte.isEmpty,
           let titresTxt = contexte?["titreTxt"] as? [[String: Any]] {
            titreTexte = titresTxt.first?["titre"] as? String ?? ""
        }
        let chemin = (contexte?["titresTM"] as? [[String: Any]] ?? []).compactMap { $0["titre"] as? String }.map(nettoyer)
        let versions: [VersionLF] = (a["articleVersions"] as? [[String: Any]] ?? []).compactMap { v in
            guard let id = v["id"] as? String else { return nil }
            return VersionLF(id: id, etat: v["etat"] as? String ?? "",
                             dateDebut: date(v["dateDebut"]), dateFin: date(v["dateFin"]))
        }.sorted { ($0.dateDebut ?? .distantPast) > ($1.dateDebut ?? .distantPast) }
        return ArticleLF(
            id: a["id"] as? String ?? "",
            num: a["num"] as? String ?? "",
            texte: texteLisible(html.isEmpty ? brut : html),
            etat: a["etat"] as? String ?? a["etatText"] as? String ?? "",
            dateDebut: date(a["dateDebut"]),
            dateFin: date(a["dateFin"]),
            titreTexte: nettoyer(titreTexte),
            chemin: chemin,
            nota: texteLisible(a["notaHtml"] as? String ?? a["nota"] as? String ?? ""),
            versions: versions)
    }

    private static func noeuds(_ liste: [[String: Any]]) -> [NoeudLF] {
        liste.map { s in
            var enfants = noeuds(s["sections"] as? [[String: Any]] ?? [])
            enfants += articles(s["articles"] as? [[String: Any]] ?? [])
            return NoeudLF(id: s["id"] as? String ?? s["cid"] as? String ?? UUID().uuidString,
                           titre: nettoyer(s["title"] as? String ?? s["titre"] as? String ?? "Section"),
                           enfants: enfants.isEmpty ? nil : enfants,
                           articleID: nil)
        }
    }

    private static func articles(_ liste: [[String: Any]]) -> [NoeudLF] {
        liste.compactMap { a in
            guard let id = a["id"] as? String else { return nil }
            let etat = (a["etat"] as? String ?? "").uppercased()
            return NoeudLF(id: id, titre: "Article \(a["num"] as? String ?? "")", enfants: nil,
                           articleID: id, abroge: !etat.isEmpty && !etat.hasPrefix("VIGUEUR"))
        }
    }

    // MARK: Outils

    /// Les dates Légifrance sont des millisecondes depuis 1970 ; 2999 signifie « sans fin ».
    static func date(_ v: Any?) -> Date? {
        var ms: Double?
        if let n = v as? NSNumber { ms = n.doubleValue }
        if let s = v as? String { ms = Double(s) }
        guard let m = ms, m > 0 else { return nil }
        let d = Date(timeIntervalSince1970: m / 1000)
        return d.timeIntervalSince1970 > 32_000_000_000 ? nil : d
    }

    static func cleNumero(_ s: String) -> String {
        s.lowercased().filter { !$0.isWhitespace && $0 != "." }
    }

    static func nettoyer(_ s: String) -> String {
        var t = s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        for (a, b) in [("&nbsp;", " "), ("&#160;", " "), ("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"),
                       ("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'")] {
            t = t.replacingOccurrences(of: a, with: b)
        }
        return t.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    /// HTML d'article → texte avec paragraphes.
    static func texteLisible(_ html: String) -> String {
        var t = html.replacingOccurrences(of: "(?i)<br\\s*/?>", with: "\n", options: .regularExpression)
        t = t.replacingOccurrences(of: "(?i)</p>|</li>|</div>|</h[1-6]>", with: "\n", options: .regularExpression)
        t = t.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        for (a, b) in [("&nbsp;", " "), ("&#160;", " "), ("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"),
                       ("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'")] {
            t = t.replacingOccurrences(of: a, with: b)
        }
        let lignes = t.components(separatedBy: "\n")
            .map { $0.replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return lignes.joined(separator: "\n\n")
    }

    // MARK: Adresses du site (sans API)

    static func urlRechercheSite(_ requete: String) -> URL? {
        var c = URLComponents(string: "https://www.legifrance.gouv.fr/search/all")
        c?.queryItems = [URLQueryItem(name: "tab_selection", value: "all"),
                         URLQueryItem(name: "searchField", value: "ALL"),
                         URLQueryItem(name: "query", value: requete),
                         URLQueryItem(name: "page", value: "1"),
                         URLQueryItem(name: "init", value: "true")]
        return c?.url
    }
}
