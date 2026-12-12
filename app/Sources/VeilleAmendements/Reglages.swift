import SwiftUI

struct Reglages: View {
    var body: some View {
        TabView {
            ReglagesDepot()
                .tabItem { Label("Dépôt", systemImage: "externaldrive.connected.to.line.below") }
            ReglagesTextes()
                .tabItem { Label("Textes et alertes", systemImage: "doc.text.magnifyingglass") }
            ReglagesLegifrance()
                .tabItem { Label("Légifrance", systemImage: "text.book.closed") }
            ReglagesNotifications()
                .tabItem { Label("Notifications", systemImage: "bell.badge") }
        }
        .frame(width: 580, height: 500)
    }
}

// MARK: - Dépôt GitHub

struct ReglagesDepot: View {
    @EnvironmentObject var store: Store
    @AppStorage("depot") private var depot = ""
    @AppStorage("branche") private var branche = "main"
    @State private var jeton = Trousseau.lire() ?? ""
    @State private var message: String?
    @State private var enCours = false

    var body: some View {
        Form {
            Section {
                TextField("Dépôt", text: $depot, prompt: Text("compte/veille-amendements"))
                TextField("Branche", text: $branche)
            } header: {
                Text("Dépôt GitHub")
            } footer: {
                Text("Le dépôt public où tourne la collecte. L'app y lit les données toutes les quelques minutes.")
                    .foregroundStyle(.secondary)
            }

            Section {
                SecureField("Jeton", text: $jeton, prompt: Text("github_pat_…"))
                    .onSubmit { Trousseau.enregistrer(jeton) }
                HStack {
                    Button("Enregistrer le jeton") {
                        Trousseau.enregistrer(jeton)
                        message = jeton.isEmpty ? "Jeton supprimé." : "Jeton enregistré dans le trousseau."
                    }
                    Button("Lancer une collecte maintenant") {
                        Trousseau.enregistrer(jeton)
                        enCours = true
                        Task {
                            do {
                                try await GitHubAPI.depuisReglages().lancerCollecte()
                                message = "Collecte lancée. Les données arrivent d'ici 1 à 3 minutes."
                            } catch { message = error.localizedDescription }
                            enCours = false
                        }
                    }
                    .disabled(jeton.isEmpty || enCours)
                }
            } header: {
                Text("Jeton GitHub (facultatif)")
            } footer: {
                Text("Nécessaire seulement pour lancer une collecte à la demande et modifier les textes suivis depuis l'app. Il est rangé dans le trousseau macOS.")
                    .foregroundStyle(.secondary)
            }

            Section("État") {
                if let idx = store.index {
                    LabeledContent("Dernière collecte", value: Dates.iso(idx.maj)?.formatted(date: .abbreviated, time: .shortened) ?? idx.maj)
                    LabeledContent("Statut", value: idx.statut == "ok" ? "Opérationnelle" : "En échec")
                    if let c = idx.derniere_collecte_complete, let d = Dates.iso(c) {
                        LabeledContent("Dernière relecture complète", value: d.formatted(date: .abbreviated, time: .shortened))
                    }
                    LabeledContent("Amendements chargés", value: "\(store.amendements.count)")
                } else {
                    Text("Pas encore de données.").foregroundStyle(.secondary)
                }
                Button("Actualiser maintenant") { Task { await store.actualiser() } }
            }

            if let m = message {
                Text(m).font(.callout).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Textes suivis et règles d'alerte (config.json du dépôt)

struct ReglagesTextes: View {
    @AppStorage("depot") private var depot = ""
    @AppStorage("branche") private var branche = "main"
    @State private var config: ConfigDepot?
    @State private var disponibles: [DossierDisponible] = []
    @State private var recherche = ""
    @State private var groupes = ""
    @State private var organes = ""
    @State private var articles = ""
    @State private var message: String?
    @State private var enCours = false

    var body: some View {
        Form {
            if let c = config {
                Section("Textes suivis") {
                    ForEach(c.dossiers) { d in
                        HStack {
                            TextField("Nom court", text: Binding(
                                get: { d.nom },
                                set: { nv in
                                    modifier { cfg in
                                        if let i = cfg.dossiers.firstIndex(where: { $0.uid == d.uid }) { cfg.dossiers[i].nom = nv }
                                    }
                                }))
                            Text(d.uid).font(.caption.monospaced()).foregroundStyle(.secondary)
                            Button(role: .destructive) {
                                modifier { cfg in cfg.dossiers.removeAll { $0.uid == d.uid } }
                            } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless)
                        }
                    }
                }

                Section("Ajouter un texte") {
                    TextField("Rechercher un dossier législatif", text: $recherche)
                    ForEach(resultats.prefix(6)) { d in
                        Button {
                            modifier { cfg in
                                if !cfg.dossiers.contains(where: { $0.uid == d.uid }) {
                                    cfg.dossiers.append(DossierSuivi(uid: d.uid, nom: nomCourt(d.libelle)))
                                }
                            }
                            recherche = ""
                        } label: {
                            Text(d.libelle).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.borderless)
                    }
                }

                Section {
                    Toggle("Nouveaux amendements", isOn: typeBinding("nouveau"))
                    Toggle("Sorts (adopté, rejeté, tombé…)", isOn: typeBinding("sort"))
                    Toggle("États (irrecevable, retiré…)", isOn: typeBinding("etat"))
                    TextField("Groupes ou auteurs", text: $groupes, prompt: Text("ex. Gouvernement, Socialistes"))
                    TextField("Organes", text: $organes, prompt: Text("ex. Finances, Séance"))
                    TextField("Articles", text: $articles, prompt: Text("ex. Article 12, Article 3"))
                    Stepper("Résumé au-delà de \(c.alertes.resume_au_dela_de) changements",
                            value: Binding(get: { c.alertes.resume_au_dela_de },
                                           set: { nv in modifier { $0.alertes.resume_au_dela_de = nv } }),
                            in: 1...100)
                } header: {
                    Text("Alertes Telegram")
                } footer: {
                    Text("Laissez un champ vide pour tout recevoir. Plusieurs valeurs : séparez-les par des virgules.")
                        .foregroundStyle(.secondary)
                }

                Section {
                    HStack {
                        Button("Enregistrer sur GitHub") { enregistrer() }
                            .keyboardShortcut(.defaultAction)
                            .disabled(enCours)
                        if enCours { ProgressView().controlSize(.small) }
                        Spacer()
                        Button("Recharger") { Task { await charger() } }
                    }
                    if let m = message { Text(m).font(.callout).foregroundStyle(.secondary) }
                }
            } else {
                Section {
                    if let m = message { Text(m).foregroundStyle(.secondary) }
                    Button("Charger la configuration") { Task { await charger() } }
                }
            }
        }
        .formStyle(.grouped)
        .task { await charger() }
    }

    private func modifier(_ changement: (inout ConfigDepot) -> Void) {
        guard var c = config else { return }
        changement(&c)
        config = c
    }

    private var resultats: [DossierDisponible] {
        let q = recherche.trimmingCharacters(in: .whitespaces)
        guard q.count >= 2 else { return [] }
        return disponibles.filter { $0.libelle.localizedCaseInsensitiveContains(q) }
    }

    private func nomCourt(_ libelle: String) -> String {
        let sansTextes = libelle.components(separatedBy: " (Textes").first ?? libelle
        return sansTextes
            .replacingOccurrences(of: "Projet de loi de financement de la sécurité sociale pour", with: "PLFSS")
            .replacingOccurrences(of: "Projet de loi de finances rectificative pour", with: "PLFR")
            .replacingOccurrences(of: "Projet de loi de finances pour", with: "PLF")
    }

    private func typeBinding(_ type: String) -> Binding<Bool> {
        Binding(
            get: { config?.alertes.types.contains(type) ?? false },
            set: { actif in
                guard var c = config else { return }
                c.alertes.types.removeAll { $0 == type }
                if actif { c.alertes.types.append(type) }
                config = c
            })
    }

    private static func liste(_ s: String) -> [String] {
        s.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private func charger() async {
        message = nil
        do {
            if let jeton = Trousseau.lire(), !jeton.isEmpty {
                let (c, _) = try await GitHubAPI(depot: depot, branche: branche, jeton: jeton).lireConfig()
                config = c
            } else if let url = URL(string: "https://raw.githubusercontent.com/\(depot)/\(branche)/config.json") {
                let (data, _) = try await URLSession.shared.data(from: url)
                config = try JSONDecoder().decode(ConfigDepot.self, from: data)
                message = "Lecture seule : ajoutez un jeton GitHub pour enregistrer des modifications."
            }
            if let c = config {
                groupes = c.alertes.groupes_ou_auteurs.joined(separator: ", ")
                organes = c.alertes.organes.joined(separator: ", ")
                articles = c.alertes.articles.joined(separator: ", ")
            }
            if let url = URL(string: "https://raw.githubusercontent.com/\(depot)/\(branche)/data/dossiers_disponibles.json") {
                let (data, _) = try await URLSession.shared.data(from: url)
                disponibles = (try? JSONDecoder().decode([DossierDisponible].self, from: data)) ?? []
            }
        } catch {
            message = "Configuration introuvable : \(error.localizedDescription)"
        }
    }

    private func enregistrer() {
        guard var c = config else { return }
        c.alertes.groupes_ou_auteurs = Self.liste(groupes)
        c.alertes.organes = Self.liste(organes)
        c.alertes.articles = Self.liste(articles)
        enCours = true
        Task {
            do {
                try await GitHubAPI.depuisReglages().enregistrerConfig(c)
                config = c
                message = "Enregistré. La prochaine collecte en tiendra compte."
            } catch { message = error.localizedDescription }
            enCours = false
        }
    }
}

// MARK: - Légifrance (identifiants PISTE)

struct ReglagesLegifrance: View {
    @State private var clientID = Trousseau.lire(compte: LegifranceAPI.compteID) ?? ""
    @State private var secret = Trousseau.lire(compte: LegifranceAPI.compteSecret) ?? ""
    @State private var message: String?
    @State private var enCours = false

    var body: some View {
        Form {
            Section {
                TextField("Client ID", text: $clientID)
                SecureField("Client Secret", text: $secret)
                HStack {
                    Button("Enregistrer") {
                        enregistrer()
                        message = "Identifiants enregistrés dans le trousseau."
                    }
                    Button("Tester la connexion") {
                        enregistrer()
                        enCours = true
                        Task {
                            do {
                                try await LegifranceAPI.shared.testerConnexion()
                                message = "Connexion réussie : Légifrance est disponible dans l'app."
                            } catch { message = error.localizedDescription }
                            enCours = false
                        }
                    }
                    .disabled(clientID.isEmpty || secret.isEmpty || enCours)
                    if enCours { ProgressView().controlSize(.small) }
                }
                if let m = message { Text(m).font(.callout).foregroundStyle(.secondary) }
            } header: {
                Text("API Légifrance (portail PISTE)")
            } footer: {
                Text("Gratuit. Sur piste.gouv.fr : créez un compte, acceptez les CGU de l'API Légifrance (API › Consentement CGU API), puis dans Applications, ouvrez votre application, cochez l'API Légifrance et copiez ici ses identifiants OAuth « production ». Ils restent dans le trousseau de ce Mac.")
                    .foregroundStyle(.secondary)
            }
            Section("Sans identifiants") {
                Text("Les articles cités restent cliquables : ils ouvrent la recherche correspondante sur legifrance.gouv.fr.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func enregistrer() {
        Trousseau.enregistrer(clientID, compte: LegifranceAPI.compteID)
        Trousseau.enregistrer(secret, compte: LegifranceAPI.compteSecret)
        Task { await LegifranceAPI.shared.reinitialiser() }
    }
}

// MARK: - Notifications

struct ReglagesNotifications: View {
    @AppStorage("notifications") private var notifications = true
    @AppStorage("intervalleMinutes") private var intervalle = 5

    var body: some View {
        Form {
            Section {
                Toggle("Notifications macOS pour les nouveaux changements", isOn: $notifications)
                Picker("Vérifier les données toutes les", selection: $intervalle) {
                    Text("2 minutes").tag(2)
                    Text("5 minutes").tag(5)
                    Text("10 minutes").tag(10)
                    Text("15 minutes").tag(15)
                }
            } footer: {
                Text("La collecte sur GitHub tourne toutes les 15 minutes ; l'app relit simplement les données publiées. Les alertes Telegram, elles, arrivent même quand le Mac est éteint.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
