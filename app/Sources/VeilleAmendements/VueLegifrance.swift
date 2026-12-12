import AppKit
import SwiftUI

// MARK: - Favoris et historique (partagés entre tous les onglets)

@MainActor
final class CarnetLegifrance: ObservableObject {
    static let shared = CarnetLegifrance()

    @Published private(set) var favoris: [ResultatLF] = []
    @Published private(set) var historique: [ResultatLF] = []

    private init() {
        if let d = UserDefaults.standard.data(forKey: "lf.favoris"),
           let f = try? JSONDecoder().decode([ResultatLF].self, from: d) { favoris = f }
        if let d = UserDefaults.standard.data(forKey: "lf.historique"),
           let h = try? JSONDecoder().decode([ResultatLF].self, from: d) { historique = h }
    }

    func estFavori(_ id: String) -> Bool { favoris.contains { $0.id == id } }

    func basculerFavori(_ r: ResultatLF) {
        if let i = favoris.firstIndex(where: { $0.id == r.id }) { favoris.remove(at: i) } else { favoris.insert(r, at: 0) }
        sauver()
    }

    func noterConsultation(_ r: ResultatLF) {
        historique.removeAll { $0.id == r.id }
        historique.insert(r, at: 0)
        if historique.count > 60 { historique.removeLast(historique.count - 60) }
        sauver()
    }

    private func sauver() {
        if let d = try? JSONEncoder().encode(favoris) { UserDefaults.standard.set(d, forKey: "lf.favoris") }
        if let d = try? JSONEncoder().encode(historique) { UserDefaults.standard.set(d, forKey: "lf.historique") }
    }
}

extension ArticleLF {
    var commeResultat: ResultatLF {
        ResultatLF(id: id, titre: titreTexte, num: num, extrait: "", section: chemin.last ?? "",
                   estArticle: true, texteID: nil)
    }
}

// MARK: - État d'un onglet Légifrance

enum RubriqueLF: Hashable {
    case recherche, favoris, historique
    case code(String)
}

@MainActor
final class ModeleLegifrance: ObservableObject {
    @Published var rubrique: RubriqueLF? = .recherche
    @Published var requete = ""
    @Published var portee: PorteeLF = .codes
    @Published private(set) var resultats: [ResultatLF] = []
    @Published private(set) var rechercheEnCours = false
    @Published private(set) var tables: [String: [NoeudLF]] = [:]
    @Published private(set) var tableEnCours: String?
    @Published private(set) var article: ArticleLF?
    @Published private(set) var articleEnCours = false
    @Published var erreur: String?
    @Published var selection: String?

    private var dejaOuvert = false

    func demarrer(_ cible: CibleLegifrance) async {
        guard !dejaOuvert else { return }
        dejaOuvert = true
        if let code = cible.code, let num = cible.numero {
            requete = "\(num) \(code)"
            await ouvrir(code: code, numero: num)
        } else if let id = cible.articleID {
            await ouvrirArticle(id)
        } else if !cible.recherche.isEmpty {
            requete = cible.recherche
            await rechercher()
        }
    }

    func rechercher() async {
        let q = requete.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        rubrique = .recherche
        rechercheEnCours = true
        erreur = nil
        defer { rechercheEnCours = false }
        do {
            resultats = try await LegifranceAPI.shared.rechercher(q, portee: portee)
            if resultats.isEmpty { erreur = "Aucun résultat pour « \(q) »." }
        } catch {
            resultats = []
            erreur = error.localizedDescription
        }
    }

    func ouvrirArticle(_ id: String) async {
        articleEnCours = true
        erreur = nil
        defer { articleEnCours = false }
        do {
            let a = try await LegifranceAPI.shared.article(id)
            article = a
            CarnetLegifrance.shared.noterConsultation(a.commeResultat)
        } catch {
            erreur = error.localizedDescription
        }
    }

    func ouvrir(code: String, numero: String) async {
        articleEnCours = true
        erreur = nil
        defer { articleEnCours = false }
        do {
            let a = try await LegifranceAPI.shared.trouverArticle(code: code, numero: numero)
            article = a
            CarnetLegifrance.shared.noterConsultation(a.commeResultat)
        } catch {
            erreur = error.localizedDescription
        }
    }

    func chargerTable(_ code: String) async {
        guard tables[code] == nil else { return }
        tableEnCours = code
        erreur = nil
        defer { tableEnCours = nil }
        do {
            tables[code] = try await LegifranceAPI.shared.tableDesMatieres(code: code)
        } catch {
            erreur = error.localizedDescription
        }
    }

    /// Ouvre un résultat : un article s'affiche dans l'app, un texte entier sur le site.
    func choisir(_ r: ResultatLF) async {
        if r.estArticle {
            await ouvrirArticle(r.id)
        } else if let url = r.urlSite {
            NSWorkspace.shared.open(url)
        }
    }
}

// MARK: - Fenêtre (ou onglet) Légifrance

struct VueLegifrance: View {
    let cible: CibleLegifrance
    @StateObject private var m = ModeleLegifrance()
    @ObservedObject private var carnet = CarnetLegifrance.shared
    @State private var filtreCodes = ""
    @State private var configure = LegifranceAPI.estConfigure

    var body: some View {
        NavigationSplitView {
            barreLaterale
                .navigationSplitViewColumnWidth(min: 220, ideal: 250, max: 340)
        } content: {
            colonneCentrale
                .navigationSplitViewColumnWidth(min: 300, ideal: 380, max: 560)
        } detail: {
            if let a = m.article {
                VueArticleLF(article: a) { id in Task { await m.ouvrirArticle(id) } }
            } else if m.articleEnCours {
                ProgressView("Chargement de l'article…")
            } else {
                ContentUnavailableView("Aucun article sélectionné", systemImage: "text.book.closed",
                                       description: Text("Recherchez un article ou parcourez un code."))
            }
        }
        .navigationTitle("Légifrance")
        .searchable(text: $m.requete, placement: .toolbar, prompt: "Rechercher dans Légifrance")
        .onSubmit(of: .search) { Task { await m.rechercher() } }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Picker("Portée", selection: $m.portee) {
                    ForEach(PorteeLF.allCases) { Text($0.titre).tag($0) }
                }
                .pickerStyle(.menu)
                .help("Où chercher")
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    if let url = LegifranceAPI.urlRechercheSite(m.requete) { NSWorkspace.shared.open(url) }
                } label: { Label("Ouvrir sur legifrance.gouv.fr", systemImage: "safari") }
                .help("Lancer la même recherche sur legifrance.gouv.fr")
            }
        }
        .overlay(alignment: .bottom) {
            if let e = m.erreur {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
                    Text(e).font(.callout).lineLimit(3)
                    Spacer()
                    Button { m.erreur = nil } label: { Image(systemName: "xmark") }.buttonStyle(.borderless)
                }
                .padding(10)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                .padding(12)
            }
        }
        .onChange(of: m.rubrique) { _, nouvelle in
            m.selection = nil
            if case .code(let nom)? = nouvelle { Task { await m.chargerTable(nom) } }
        }
        .onChange(of: m.selection) { _, id in
            guard let id else { return }
            if let r = (m.resultats + carnet.favoris + carnet.historique).first(where: { $0.id == id }) {
                Task { await m.choisir(r) }
            } else {
                Task { await m.ouvrirArticle(id) }   // article choisi dans une table des matières
            }
        }
        .task {
            configure = LegifranceAPI.estConfigure
            if configure { await m.demarrer(cible) }
        }
        .background(OngletsFenetre())
    }

    // Barre latérale : recherche, favoris, historique, codes
    private var barreLaterale: some View {
        List(selection: $m.rubrique) {
            Section {
                Label("Recherche", systemImage: "magnifyingglass").tag(RubriqueLF.recherche)
                Label("Favoris", systemImage: "star").badge(carnet.favoris.count).tag(RubriqueLF.favoris)
                Label("Consultés", systemImage: "clock").tag(RubriqueLF.historique)
            }
            Section("Codes") {
                TextField("Filtrer les codes", text: $filtreCodes)
                    .textFieldStyle(.roundedBorder)
                ForEach(codesFiltres, id: \.self) { nom in
                    Label(nom, systemImage: "book.closed")
                        .lineLimit(2)
                        .tag(RubriqueLF.code(nom))
                }
            }
        }
        .listStyle(.sidebar)
    }

    private var codesFiltres: [String] {
        let tous = ReferencesJuridiques.codes.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        let q = filtreCodes.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? tous : tous.filter { $0.localizedCaseInsensitiveContains(q) }
    }

    @ViewBuilder
    private var colonneCentrale: some View {
        if !configure {
            ContentUnavailableView {
                Label("Connecter Légifrance", systemImage: "key")
            } description: {
                Text("Ajoutez vos identifiants PISTE (gratuits) dans Réglages › Légifrance pour consulter les textes dans l'app. En attendant, le bouton Safari lance la recherche sur legifrance.gouv.fr.")
            } actions: {
                SettingsLink { Text("Ouvrir les Réglages") }
                Button("J'ai ajouté mes identifiants") {
                    configure = LegifranceAPI.estConfigure
                    if configure { Task { await m.demarrer(cible) } }
                }
            }
        } else {
            switch m.rubrique ?? .recherche {
            case .recherche:
                listeResultats(m.resultats, titre: "Recherche",
                               vide: m.rechercheEnCours ? nil : "Tapez une recherche (⏎) : mots-clés, « L162-1-7 », « 1609 nonies C »…")
                    .overlay { if m.rechercheEnCours { ProgressView() } }
            case .favoris:
                listeResultats(carnet.favoris, titre: "Favoris", vide: "Aucun favori : utilisez l'étoile d'un article.")
            case .historique:
                listeResultats(carnet.historique, titre: "Consultés", vide: "Aucun article consulté.")
            case .code(let nom):
                tableDesMatieres(nom)
            }
        }
    }

    private func listeResultats(_ liste: [ResultatLF], titre: String, vide: String?) -> some View {
        List(selection: $m.selection) {
            ForEach(liste) { r in
                LigneResultatLF(resultat: r, favori: carnet.estFavori(r.id)).tag(r.id)
                    .contextMenu {
                        Button(carnet.estFavori(r.id) ? "Retirer des favoris" : "Ajouter aux favoris") {
                            carnet.basculerFavori(r)
                        }
                        if let url = r.urlSite {
                            Button("Ouvrir sur legifrance.gouv.fr") { NSWorkspace.shared.open(url) }
                        }
                    }
            }
        }
        .listStyle(.inset)
        .overlay {
            if liste.isEmpty, let vide {
                ContentUnavailableView(titre, systemImage: "doc.text.magnifyingglass", description: Text(vide))
            }
        }
        .navigationTitle(titre)
        .navigationSubtitle(liste.isEmpty ? "" : "\(liste.count) résultat\(liste.count > 1 ? "s" : "")")
    }

    @ViewBuilder
    private func tableDesMatieres(_ nom: String) -> some View {
        if let noeuds = m.tables[nom] {
            List(selection: $m.selection) {
                OutlineGroup(noeuds, children: \.enfants) { n in
                    if let id = n.articleID {
                        Text(n.titre)
                            .foregroundStyle(n.abroge ? Color.secondary : Color.primary)
                            .tag(id)
                    } else {
                        Text(n.titre).font(.system(size: 12, weight: .medium)).lineLimit(3)
                    }
                }
            }
            .listStyle(.inset)
            .navigationTitle(nom)
        } else if m.tableEnCours == nom {
            ProgressView("Chargement du plan du code…")
        } else {
            ContentUnavailableView(nom, systemImage: "book.closed",
                                   description: Text("Plan du code indisponible pour le moment."))
        }
    }
}

struct LigneResultatLF: View {
    let resultat: ResultatLF
    let favori: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: resultat.estArticle ? "doc.text" : "books.vertical")
                .foregroundStyle(.secondary)
                .frame(width: 18)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(resultat.libelle).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Spacer(minLength: 4)
                    if favori { Image(systemName: "star.fill").font(.system(size: 10)).foregroundStyle(.yellow) }
                }
                Text(resultat.titre).font(.system(size: 12)).lineLimit(2)
                if !resultat.section.isEmpty {
                    Text(resultat.section).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                }
                if !resultat.extrait.isEmpty {
                    Text(resultat.extrait).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
                }
            }
        }
        .padding(.vertical, 3)
    }
}

// MARK: - Lecture d'un article

struct VueArticleLF: View {
    let article: ArticleLF
    var ouvrirVersion: (String) -> Void = { _ in }
    @ObservedObject private var carnet = CarnetLegifrance.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    if !article.titreTexte.isEmpty {
                        Text(article.titreTexte).font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                    Text("Article \(article.num)").font(.system(size: 22, weight: .bold))
                    HStack(spacing: 8) {
                        if !article.libelleEtat.isEmpty {
                            Text(article.libelleEtat)
                                .font(.system(size: 10, weight: .semibold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .foregroundStyle(article.enVigueur ? Color.green : Color.orange)
                                .background((article.enVigueur ? Color.green : Color.orange).opacity(0.14), in: Capsule())
                        }
                        if let d = article.dateDebut {
                            Text(periode(debut: d, fin: article.dateFin))
                                .font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                    }
                    if !article.chemin.isEmpty {
                        Text(article.chemin.joined(separator: " › "))
                            .font(.system(size: 11)).foregroundStyle(.tertiary).lineLimit(3)
                            .padding(.top, 2)
                    }
                }
                .padding(.horizontal, 28)
                .padding(.top, 22)
                .padding(.bottom, 16)

                Divider()

                VStack(alignment: .leading, spacing: 18) {
                    Text(article.texte.isEmpty ? "Texte indisponible." : article.texte)
                        .font(.system(size: 13.5))
                        .lineSpacing(3)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    if !article.nota.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("NOTA").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary).tracking(0.6)
                            Text(article.nota).font(.system(size: 12)).foregroundStyle(.secondary)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 20)
                .frame(maxWidth: 760, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(nsColor: .textBackgroundColor))
        .toolbar {
            ToolbarItemGroup {
                if article.versions.count > 1 {
                    Menu {
                        ForEach(article.versions) { v in
                            Button(libelleVersion(v)) { ouvrirVersion(v.id) }
                                .disabled(v.id == article.id)
                        }
                    } label: {
                        Label("Versions", systemImage: "clock.arrow.circlepath")
                    }
                    .help("Versions successives de l'article")
                }
                Button {
                    carnet.basculerFavori(article.commeResultat)
                } label: {
                    Label("Favori", systemImage: carnet.estFavori(article.id) ? "star.fill" : "star")
                }
                .help("Ajouter aux favoris")
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString("\(article.reference)\n\n\(article.texte)", forType: .string)
                } label: { Label("Copier", systemImage: "doc.on.doc") }
                .help("Copier la référence et le texte")
                if let url = article.urlSite {
                    Button { NSWorkspace.shared.open(url) } label: { Label("legifrance.gouv.fr", systemImage: "safari") }
                        .help("Ouvrir sur legifrance.gouv.fr")
                    ShareLink(item: url) { Label("Partager", systemImage: "square.and.arrow.up") }
                }
            }
        }
    }

    private func periode(debut: Date, fin: Date?) -> String {
        let d = debut.formatted(.dateTime.day().month(.wide).year())
        if let fin { return "Du \(d) au \(fin.formatted(.dateTime.day().month(.wide).year()))" }
        return "En vigueur depuis le \(d)"
    }

    private func libelleVersion(_ v: VersionLF) -> String {
        let debut = v.dateDebut?.formatted(.dateTime.day().month(.abbreviated).year()) ?? "?"
        let fin = v.dateFin?.formatted(.dateTime.day().month(.abbreviated).year())
        let etat = v.etat.uppercased().hasPrefix("VIGUEUR") ? " (en vigueur)" : ""
        return fin == nil ? "Depuis le \(debut)\(etat)" : "Du \(debut) au \(fin!)\(etat)"
    }
}

// MARK: - Aperçu d'un article cité dans un amendement (fenêtre flottante)

struct ApercuReference: View {
    let reference: ReferenceJuridique
    var ouvrirOnglet: () -> Void
    @State private var article: ArticleLF?
    @State private var loi: ResultatLF?
    @State private var erreur: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(reference.libelle).font(.headline)
            Divider()
            if let a = article {
                HStack(spacing: 6) {
                    Text(a.libelleEtat).font(.caption).foregroundStyle(a.enVigueur ? Color.green : Color.orange)
                    if let d = a.dateDebut {
                        Text("depuis le \(d.formatted(.dateTime.day().month(.abbreviated).year()))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                ScrollView {
                    Text(a.texte).font(.system(size: 12.5)).lineSpacing(2).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 320)
            } else if let l = loi {
                Text(l.titre).font(.callout)
            } else if let e = erreur {
                Text(e).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            } else {
                HStack { ProgressView().controlSize(.small); Text("Chargement…").foregroundStyle(.secondary) }
            }
            HStack {
                if article != nil || !LegifranceAPI.estConfigure {
                    Button("Ouvrir dans un onglet Légifrance", action: ouvrirOnglet)
                }
                Spacer()
                Button("legifrance.gouv.fr") {
                    if let url = article?.urlSite ?? loi?.urlSite ?? reference.urlRechercheSite {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
            .controlSize(.small)
        }
        .padding(14)
        .frame(width: 460)
        .task { await charger() }
    }

    private func charger() async {
        guard LegifranceAPI.estConfigure else {
            erreur = "Ajoutez vos identifiants PISTE dans Réglages › Légifrance pour afficher le texte ici."
            return
        }
        do {
            switch reference.genre {
            case .article(let code, let numero):
                article = try await LegifranceAPI.shared.trouverArticle(code: code, numero: numero)
            case .loi(let numero):
                loi = try await LegifranceAPI.shared.trouverLoi(numero: numero)
            }
        } catch {
            erreur = error.localizedDescription
        }
    }
}
