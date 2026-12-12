import AppKit
import SwiftUI

/// Fenêtre à trois colonnes, sur le modèle de Mail.
struct FenetrePrincipale: View {
    @EnvironmentObject var store: Store
    @Environment(\.openWindow) private var openWindow
    @AppStorage("affichage") private var affichage = "liste"
    @State private var rubrique: Rubrique? = .tous
    @State private var selection: String?
    @State private var selectionTableau: Set<String> = []
    @State private var recherche = ""

    var body: some View {
        Group {
            if affichage == "tableau" {
                NavigationSplitView {
                    BarreLaterale(rubrique: $rubrique)
                        .navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 320)
                } detail: {
                    VueTableau(rubrique: rubrique ?? .tous, recherche: recherche, selection: $selectionTableau)
                        .inspector(isPresented: inspecteurVisible) {
                            if selectionTableau.count == 1, let uid = selectionTableau.first,
                               let a = store.amendements[uid] {
                                DetailAmendementVue(amendement: a)
                                    .inspectorColumnWidth(min: 360, ideal: 460, max: 680)
                            }
                        }
                }
            } else {
                NavigationSplitView {
                    BarreLaterale(rubrique: $rubrique)
                        .navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 320)
                } content: {
                    ListeAmendements(rubrique: rubrique ?? .tous, recherche: recherche, selection: $selection)
                        .navigationSplitViewColumnWidth(min: 320, ideal: 400, max: 560)
                } detail: {
                    if let uid = selection, let a = store.amendements[uid] {
                        DetailAmendementVue(amendement: a)
                    } else {
                        EtatVide()
                    }
                }
            }
        }
        .searchable(text: $recherche, placement: .toolbar, prompt: "Numéro, article, auteur, groupe…")
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Picker("Affichage", selection: $affichage) {
                    Label("Liste", systemImage: "list.bullet").tag("liste")
                    Label("Tableau", systemImage: "tablecells").tag("tableau")
                }
                .pickerStyle(.segmented)
                .help("Afficher en liste (façon Mail) ou en tableau triable")
            }
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    openWindow(id: "legifrance", value: CibleLegifrance(recherche: recherche))
                } label: {
                    Label("Légifrance", systemImage: "text.book.closed")
                }
                .help("Rechercher dans Légifrance, dans un nouvel onglet (⌘L)")
                if store.chargement {
                    ProgressView().controlSize(.small)
                } else {
                    Button {
                        Task { await store.actualiser() }
                    } label: { Label("Actualiser", systemImage: "arrow.clockwise") }
                    .help("Actualiser les données (⌘R)")
                }
            }
        }
        .onChange(of: rubrique) { _, _ in
            selection = nil
            selectionTableau = []
        }
        .onChange(of: selection) { _, nouveau in
            if let uid = nouveau { store.marquerLu(uid) }
        }
        .onChange(of: selectionTableau) { _, nouveau in
            if nouveau.count == 1, let uid = nouveau.first { store.marquerLu(uid) }
        }
        .overlay(alignment: .bottom) {
            VStack(spacing: 8) {
                BandeauExport()
                if let e = store.erreur {
                    BandeauErreur(message: e)
                }
            }
        }
    }

    private var inspecteurVisible: Binding<Bool> {
        Binding(get: { selectionTableau.count == 1 },
                set: { visible in if !visible { selectionTableau = [] } })
    }
}

/// Progression et résultat de l'export PDF.
struct BandeauExport: View {
    @ObservedObject private var export = ExportPDF.shared

    var body: some View {
        if export.enCours {
            HStack(spacing: 10) {
                Image(systemName: "arrow.down.doc").foregroundStyle(.secondary)
                Text("Export PDF : \(export.faits) / \(export.total)").font(.callout).monospacedDigit()
                ProgressView(value: Double(export.faits), total: Double(max(export.total, 1)))
                    .frame(width: 160)
                Button("Annuler") { export.annuler() }
            }
            .padding(10)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
            .padding(.horizontal, 12)
        } else if let m = export.message {
            HStack(spacing: 8) {
                Image(systemName: "doc.richtext").foregroundStyle(.secondary)
                Text(m).font(.callout).lineLimit(2)
                Spacer()
                Button { export.message = nil } label: { Image(systemName: "xmark") }
                    .buttonStyle(.borderless)
            }
            .padding(10)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
            .padding(.horizontal, 12)
        }
    }
}

// MARK: - Barre latérale

struct BarreLaterale: View {
    @EnvironmentObject var store: Store
    @Binding var rubrique: Rubrique?

    var body: some View {
        List(selection: $rubrique) {
            Section("Favoris") {
                ligne("Tous", "tray.full", .tous)
                ligne("Non lus", "envelope.badge", .nonLus)
                ligne("Suivis", "flag", .suivis)
                ligne("Dernières 24 h", "clock", .recents)
            }

            ForEach(store.index?.dossiers ?? []) { dossier in
                Section(dossier.nom) {
                    ligne("Tous les amendements", "doc.on.doc", .dossier(dossier.uid))
                        .contextMenu {
                            Button("Exporter tout le texte en PDF…") {
                                ExportPDF.shared.exporter(store.ordreLiasse(store.liste(.dossier(dossier.uid), recherche: "")),
                                                          nom: "Liasse – \(dossier.nom)")
                            }
                        }
                    ForEach(dossier.examens) { ex in
                        ligne(ex.organeCourt, icone(ex), .examen(ex.uid), sousTitre: ex.lecture)
                            .contextMenu {
                                Button("Exporter la liasse en PDF…") {
                                    ExportPDF.shared.exporter(store.liasse(ex.uid),
                                                              nom: "Liasse – \(dossier.nom) – \(ex.organeCourt) – \(ex.lecture)")
                                }
                            }
                    }
                }
            }

            Section("Filtres") {
                ForEach(FiltreIntelligent.allCases) { f in
                    ligne(f.titre, f.icone, .filtre(f))
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            PiedBarreLaterale()
        }
    }

    private func icone(_ ex: ExamenIndex) -> String {
        ex.organe.contains("Séance") ? "building.columns" : "person.3"
    }

    @ViewBuilder
    private func ligne(_ titre: String, _ icone: String, _ r: Rubrique, sousTitre: String? = nil) -> some View {
        let n = r == .nonLus ? store.compte(.nonLus) : store.compte(r)
        Label {
            VStack(alignment: .leading, spacing: 0) {
                Text(titre).lineLimit(1)
                if let s = sousTitre, !s.isEmpty {
                    Text(s).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        } icon: {
            Image(systemName: icone)
        }
        .badge(n > 0 ? Text("\(n)") : nil)
        .tag(r)
    }
}

struct PiedBarreLaterale: View {
    @EnvironmentObject var store: Store
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let idx = store.index, let d = Dates.iso(idx.maj) {
                Text("Collecte : \(d.formatted(date: .omitted, time: .shortened))")
            } else if !store.estConfigure {
                Text("Indiquez votre dépôt GitHub dans les Réglages (⌘,)")
            }
            if let d = store.derniereActualisation {
                Text("Actualisé à \(d.formatted(date: .omitted, time: .shortened))")
            }
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

// MARK: - Liste des amendements (colonne centrale)

struct ListeAmendements: View {
    @EnvironmentObject var store: Store
    let rubrique: Rubrique
    let recherche: String
    @Binding var selection: String?

    var body: some View {
        let elements = store.liste(rubrique, recherche: recherche)
        List(selection: $selection) {
            ForEach(elements) { a in
                LigneAmendement(amendement: a, nonLu: store.estNonLu(a.uid), suivi: store.estSuivi(a.uid))
                    .tag(a.uid)
                    .swipeActions(edge: .leading) {
                        Button {
                            store.marquerLu(a.uid, store.estNonLu(a.uid))
                        } label: {
                            Label(store.estNonLu(a.uid) ? "Lu" : "Non lu",
                                  systemImage: store.estNonLu(a.uid) ? "envelope.open" : "envelope.badge")
                        }
                        .tint(.blue)
                    }
                    .swipeActions(edge: .trailing) {
                        Button {
                            store.basculerSuivi(a.uid)
                        } label: {
                            Label("Suivre", systemImage: "flag")
                        }
                        .tint(.orange)
                    }
                    .contextMenu { MenuContextuel(amendement: a) }
            }
        }
        .listStyle(.inset)
        .overlay {
            if elements.isEmpty {
                ContentUnavailableView(recherche.isEmpty ? "Aucun amendement" : "Aucun résultat",
                                       systemImage: recherche.isEmpty ? "tray" : "magnifyingglass")
            }
        }
        .navigationTitle(titre)
        .navigationSubtitle("\(elements.count) amendement\(elements.count > 1 ? "s" : "")")
        .toolbar {
            ToolbarItem {
                Menu {
                    Button("Amendement sélectionné") {
                        if let uid = selection, let a = store.amendements[uid] {
                            ExportPDF.shared.exporter([a], nom: "Amendement \(a.num) – \(a.dossierNom)")
                        }
                    }
                    .disabled(selection == nil)
                    Button("Toute la liste, en liasse (\(elements.count))") {
                        ExportPDF.shared.exporter(store.ordreLiasse(elements), nom: "Liasse – \(titre)")
                    }
                    .disabled(elements.isEmpty)
                } label: {
                    Label("Exporter en PDF", systemImage: "arrow.down.doc")
                }
                .help("Exporter en PDF (mise en page officielle de l'Assemblée)")
            }
            ToolbarItem {
                Button {
                    store.toutMarquerLu(elements.map(\.uid))
                } label: { Label("Tout marquer comme lu", systemImage: "envelope.open") }
                .help("Tout marquer comme lu")
            }
        }
    }

    private var titre: String { store.titre(rubrique) }
}

struct MenuContextuel: View {
    @EnvironmentObject var store: Store
    let amendement: Amendement
    var body: some View {
        Button(store.estNonLu(amendement.uid) ? "Marquer comme lu" : "Marquer comme non lu") {
            store.marquerLu(amendement.uid, store.estNonLu(amendement.uid))
        }
        Button(store.estSuivi(amendement.uid) ? "Ne plus suivre" : "Suivre (drapeau)") {
            store.basculerSuivi(amendement.uid)
        }
        Divider()
        if let url = URL(string: amendement.url) {
            Button("Ouvrir sur le site de l'Assemblée") { NSWorkspace.shared.open(url) }
            Button("Copier le lien") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(url.absoluteString, forType: .string)
            }
        }
    }
}

/// Ligne façon Mail : pastille, auteur en gras, date à droite, objet, aperçu.
struct LigneAmendement: View {
    let amendement: Amendement
    let nonLu: Bool
    let suivi: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(spacing: 6) {
                Circle()
                    .fill(nonLu ? Color.accentColor : .clear)
                    .frame(width: 8, height: 8)
                if suivi {
                    Image(systemName: "flag.fill").font(.system(size: 9)).foregroundStyle(.orange)
                }
            }
            .frame(width: 10)
            .padding(.top, 5)

            Pastille(auteur: amendement.aut, groupe: amendement.grp, taille: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(amendement.aut.isEmpty ? "Auteur inconnu" : amendement.aut)
                        .font(.system(size: 13, weight: nonLu ? .semibold : .medium))
                        .lineLimit(1)
                    Spacer(minLength: 6)
                    Text(Dates.jourCourt(amendement.dateReference))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Text("n° \(amendement.num) · \(amendement.art)")
                    .font(.system(size: 12, weight: nonLu ? .medium : .regular))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(sousTitre)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    EtiquetteStatut(statut: amendement.statut)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private var sousTitre: String {
        [amendement.grp, amendement.organe, amendement.dossierNom]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }
}

struct EtatVide: View {
    @EnvironmentObject var store: Store
    var body: some View {
        if !store.estConfigure {
            ContentUnavailableView {
                Label("Bienvenue", systemImage: "doc.text.magnifyingglass")
            } description: {
                Text("Ouvrez les Réglages (⌘,) et indiquez votre dépôt GitHub, au format compte/veille-amendements.")
            } actions: {
                SettingsLink { Text("Ouvrir les Réglages") }
            }
        } else {
            ContentUnavailableView("Aucun amendement sélectionné", systemImage: "doc.text")
        }
    }
}

struct BandeauErreur: View {
    @EnvironmentObject var store: Store
    let message: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
            Text(message).font(.callout).lineLimit(2)
            Spacer()
            Button { store.erreur = nil } label: { Image(systemName: "xmark") }
                .buttonStyle(.borderless)
        }
        .padding(10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
        .padding(12)
    }
}
