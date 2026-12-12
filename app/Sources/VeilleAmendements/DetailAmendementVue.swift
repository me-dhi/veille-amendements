import AppKit
import SwiftUI

/// Volet de lecture, sur le modèle d'un message ouvert dans Mail.
struct DetailAmendementVue: View {
    @EnvironmentObject var store: Store
    @Environment(\.openWindow) private var openWindow
    let amendement: Amendement

    var body: some View {
        let detail = store.details[amendement.uid]
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                enTete(detail)
                    .padding(.horizontal, 28)
                    .padding(.top, 22)
                    .padding(.bottom, 16)

                Divider()

                VStack(alignment: .leading, spacing: 22) {
                    if let d = detail {
                        droitCite(ReferencesJuridiques.distinctes([d.dispositif, d.expose]))
                        bloc("Dispositif", d.dispositif, liens: true)
                        bloc("Exposé sommaire", d.expose, liens: true)
                        if !d.signataires.isEmpty {
                            bloc(d.nbCosignataires > 0 ? "Signataires (\(d.nbCosignataires + 1))" : "Signataire",
                                 d.signataires, secondaire: true)
                        }
                    } else {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("Chargement du texte…").foregroundStyle(.secondary)
                        }
                        .padding(.top, 8)
                    }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 20)
                .frame(maxWidth: 760, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(nsColor: .textBackgroundColor))
        .environment(\.openURL, OpenURLAction { url in
            if let genre = ReferenceJuridique.depuisLienInterne(url) {
                ouvrirReference(genre)
                return .handled
            }
            return .systemAction
        })
        .task(id: amendement.uid) { await store.chargerDetail(amendement) }
        .toolbar {
            ToolbarItemGroup {
                Button {
                    store.basculerSuivi(amendement.uid)
                } label: {
                    Label("Suivre", systemImage: store.estSuivi(amendement.uid) ? "flag.fill" : "flag")
                }
                .help(store.estSuivi(amendement.uid) ? "Ne plus suivre" : "Suivre (drapeau)")

                Button {
                    store.marquerLu(amendement.uid, store.estNonLu(amendement.uid))
                } label: {
                    Label("Lu / non lu", systemImage: store.estNonLu(amendement.uid) ? "envelope.open" : "envelope.badge")
                }
                .help(store.estNonLu(amendement.uid) ? "Marquer comme lu" : "Marquer comme non lu")

                Button {
                    ExportPDF.shared.exporter([amendement], nom: "Amendement \(amendement.num) – \(amendement.dossierNom)")
                } label: {
                    Label("Exporter en PDF", systemImage: "arrow.down.doc")
                }
                .help("Exporter en PDF (mise en page officielle de l'Assemblée)")

                if let url = URL(string: amendement.url) {
                    Button { NSWorkspace.shared.open(url) } label: {
                        Label("Ouvrir sur le site", systemImage: "safari")
                    }
                    .help("Ouvrir sur le site de l'Assemblée")
                    ShareLink(item: url) { Label("Partager", systemImage: "square.and.arrow.up") }
                }
            }
        }
    }

    @ViewBuilder
    private func enTete(_ d: DetailAmendement?) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Pastille(auteur: amendement.aut, groupe: amendement.grp, taille: 44)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(amendement.aut).font(.system(size: 15, weight: .semibold))
                    Spacer()
                    Text(Dates.jourLong(amendement.ddep))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                if !amendement.grp.isEmpty {
                    Text(amendement.grp).font(.system(size: 12)).foregroundStyle(.secondary)
                }
                Text("Amendement n° \(amendement.num) · \(amendement.art)")
                    .font(.system(size: 13, weight: .medium))
                    .padding(.top, 4)
                HStack(spacing: 8) {
                    Text([amendement.dossierNom, amendement.organe, amendement.lecture]
                        .filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    EtiquetteStatut(statut: amendement.statut)
                    if !amendement.sort.isEmpty, !amendement.dex.isEmpty {
                        Text("examiné le \(Dates.jourLong(amendement.dex))")
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        }
    }

    /// Ouvre un article ou une loi cités : onglet Légifrance dans l'app, ou site si l'API n'est pas configurée.
    private func ouvrirReference(_ genre: ReferenceJuridique.Genre) {
        if LegifranceAPI.estConfigure {
            switch genre {
            case .article(let code, let numero):
                openWindow(id: "legifrance", value: CibleLegifrance(code: code, numero: numero))
            case .loi(let numero):
                openWindow(id: "legifrance", value: CibleLegifrance(recherche: "loi n° \(numero)"))
            }
        } else {
            let r = ReferenceJuridique(genre: genre, libelle: "", plage: NSRange(location: 0, length: 0))
            if let url = r.urlRechercheSite { NSWorkspace.shared.open(url) }
        }
    }

    @ViewBuilder
    private func droitCite(_ refs: [ReferenceJuridique]) -> some View {
        if !refs.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("DROIT CITÉ")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .tracking(0.6)
                ForEach(refs) { r in
                    LigneReference(reference: r) { ouvrirReference(r.genre) }
                }
            }
        }
    }

    @ViewBuilder
    private func bloc(_ titre: String, _ texte: String, secondaire: Bool = false, liens: Bool = false) -> some View {
        if !texte.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(titre.uppercased())
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .tracking(0.6)
                Text(liens ? ReferencesJuridiques.texteAvecLiens(texte) : AttributedString(texte))
                    .font(.system(size: secondaire ? 12 : 13.5))
                    .foregroundStyle(secondaire ? Color.secondary : Color.primary)
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Une ligne de la rubrique « Droit cité » : un clic affiche le texte de l'article.
struct LigneReference: View {
    let reference: ReferenceJuridique
    var ouvrir: () -> Void
    @State private var apercu = false

    var body: some View {
        Button {
            apercu = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: reference.libelle.hasPrefix("Art.") ? "text.book.closed" : "books.vertical")
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 16)
                Text(reference.libelle).font(.system(size: 12.5)).foregroundStyle(Color.primary)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 10)).foregroundStyle(.tertiary)
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 10)
            .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .popover(isPresented: $apercu, arrowEdge: .leading) {
            ApercuReference(reference: reference) {
                apercu = false
                ouvrir()
            }
        }
    }
}
