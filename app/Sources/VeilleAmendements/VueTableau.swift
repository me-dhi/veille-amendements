import AppKit
import SwiftUI

/// Affichage en tableau : colonnes triables (clic sur l'en-tête), tri par texte par défaut,
/// sélection multiple pour exporter une liasse.
struct VueTableau: View {
    @EnvironmentObject var store: Store
    let rubrique: Rubrique
    let recherche: String
    @Binding var selection: Set<String>

    // Par défaut : par texte (dossier · organe · lecture), puis ordre de passage, puis numéro
    @State private var tri: [KeyPathComparator<Amendement>] = [
        KeyPathComparator(\Amendement.texteLibelle),
        KeyPathComparator(\Amendement.ordreTri),
        KeyPathComparator(\Amendement.numeroTri),
    ]

    var body: some View {
        let elements = store.liste(rubrique, recherche: recherche).sorted(using: tri)
        Table(elements, selection: $selection, sortOrder: $tri) {
            TableColumn("") { a in
                HStack(spacing: 3) {
                    Circle()
                        .fill(store.estNonLu(a.uid) ? Color.accentColor : .clear)
                        .frame(width: 7, height: 7)
                    if store.estSuivi(a.uid) {
                        Image(systemName: "flag.fill").font(.system(size: 8)).foregroundStyle(.orange)
                    }
                }
            }
            .width(24)

            TableColumn("Texte", value: \.texteLibelle) { a in
                Text(a.texteLibelle).lineLimit(1).help(a.texteLibelle)
            }
            .width(min: 150, ideal: 240)

            TableColumn("N°", value: \.numeroTri) { a in
                Text(a.num).monospacedDigit().fontWeight(store.estNonLu(a.uid) ? .semibold : .regular)
            }
            .width(min: 50, ideal: 70)

            TableColumn("Article", value: \.art) { a in
                Text(a.art).lineLimit(1).help(a.art)
            }
            .width(min: 100, ideal: 170)

            TableColumn("Auteur", value: \.auteurTri) { a in
                Text(a.aut).lineLimit(1).help(a.aut)
            }
            .width(min: 110, ideal: 180)

            TableColumn("Groupe", value: \.grp) { a in
                Text(a.grp).lineLimit(1).foregroundStyle(.secondary).help(a.grp)
            }
            .width(min: 80, ideal: 160)

            TableColumn("Sort / état", value: \.statut) { a in
                EtiquetteStatut(statut: a.statut)
            }
            .width(min: 90, ideal: 110)

            TableColumn("Dépôt", value: \.ddep) { a in
                Text(Dates.jourCourt(a.ddep)).foregroundStyle(.secondary)
            }
            .width(min: 70, ideal: 90)
        }
        .contextMenu(forSelectionType: String.self) { ids in
            let choisis = elements.filter { ids.contains($0.uid) }
            Button("Exporter en PDF (\(choisis.count))…") {
                ExportPDF.shared.exporter(choisis, nom: nomExport(choisis))
            }
            .disabled(choisis.isEmpty)
            Divider()
            Button("Marquer comme lu") { for a in choisis { store.marquerLu(a.uid) } }
            Button("Marquer comme non lu") { for a in choisis { store.marquerLu(a.uid, false) } }
            Button("Suivre / ne plus suivre") { for a in choisis { store.basculerSuivi(a.uid) } }
            if choisis.count == 1, let url = URL(string: choisis[0].url) {
                Divider()
                Button("Ouvrir sur le site de l'Assemblée") { NSWorkspace.shared.open(url) }
            }
        } primaryAction: { ids in
            for a in elements where ids.contains(a.uid) {
                if let url = URL(string: a.url) { NSWorkspace.shared.open(url) }
            }
        }
        .overlay {
            if elements.isEmpty {
                ContentUnavailableView(recherche.isEmpty ? "Aucun amendement" : "Aucun résultat",
                                       systemImage: recherche.isEmpty ? "tray" : "magnifyingglass")
            }
        }
        .navigationTitle(store.titre(rubrique))
        .navigationSubtitle(sousTitre(elements.count))
        .toolbar {
            ToolbarItem {
                Menu {
                    Button("Sélection (\(selection.count))") {
                        let choisis = elements.filter { selection.contains($0.uid) }
                        ExportPDF.shared.exporter(choisis, nom: nomExport(choisis))
                    }
                    .disabled(selection.isEmpty)
                    Button("Toute la liste, en liasse (\(elements.count))") {
                        ExportPDF.shared.exporter(store.ordreLiasse(elements), nom: "Liasse – \(store.titre(rubrique))")
                    }
                    .disabled(elements.isEmpty)
                } label: {
                    Label("Exporter en PDF", systemImage: "arrow.down.doc")
                }
                .help("Exporter en PDF (mise en page officielle de l'Assemblée)")
            }
        }
    }

    private func sousTitre(_ n: Int) -> String {
        let base = "\(n) amendement\(n > 1 ? "s" : "")"
        return selection.count > 1 ? "\(base) · \(selection.count) sélectionnés" : base
    }

    private func nomExport(_ choisis: [Amendement]) -> String {
        if choisis.count == 1 { return "Amendement \(choisis[0].num) – \(choisis[0].dossierNom)" }
        return "Sélection de \(choisis.count) amendements – \(store.titre(rubrique))"
    }
}
