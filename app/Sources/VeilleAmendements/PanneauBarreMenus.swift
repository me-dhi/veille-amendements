import AppKit
import SwiftUI

/// Panneau qui s'ouvre depuis l'icône de la barre de menus.
struct PanneauBarreMenus: View {
    @EnvironmentObject var store: Store
    @Environment(\.openWindow) private var openWindow
    @State private var rechercheLF = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Veille amendements").font(.headline)
                Spacer()
                if store.chargement { ProgressView().controlSize(.small) }
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 6)

            if let e = store.erreur {
                Label(e, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .lineLimit(3)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 6)
            }

            Divider()

            let recents = Array(store.evenements.prefix(8))
            if recents.isEmpty {
                Text(store.estConfigure ? "Aucun changement récent." : "Configurez votre dépôt dans les Réglages.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(20)
            } else {
                VStack(spacing: 0) {
                    ForEach(recents) { e in
                        LigneEvenement(evenement: e, nonLu: store.estNonLu(e.uid))
                            .contentShape(Rectangle())
                            .onTapGesture {
                                if let url = URL(string: e.url) { NSWorkspace.shared.open(url) }
                                store.marquerLu(e.uid)
                            }
                        Divider().padding(.leading, 52)
                    }
                }
            }

            HStack(spacing: 6) {
                Image(systemName: "text.book.closed").foregroundStyle(.secondary)
                TextField("Rechercher dans Légifrance", text: $rechercheLF)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        openWindow(id: "legifrance", value: CibleLegifrance(recherche: rechercheLF))
                        NSApp.activate(ignoringOtherApps: true)
                        rechercheLF = ""
                    }
            }
            .padding(.horizontal, 14)
            .padding(.top, 10)

            HStack {
                Button("Ouvrir l'app") {
                    openWindow(id: "principale")
                    NSApp.activate(ignoringOtherApps: true)
                }
                Spacer()
                Button {
                    Task { await store.actualiser() }
                } label: { Image(systemName: "arrow.clockwise") }
                .help("Actualiser")
                SettingsLink { Image(systemName: "gearshape") }
                    .help("Réglages")
                Button {
                    NSApp.terminate(nil)
                } label: { Image(systemName: "power") }
                .help("Quitter")
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .frame(width: 360)
    }
}

struct LigneEvenement: View {
    let evenement: Evenement
    let nonLu: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Pastille(auteur: evenement.aut, groupe: evenement.grp, taille: 28)
            VStack(alignment: .leading, spacing: 1) {
                HStack {
                    Text(evenement.resume)
                        .font(.system(size: 12, weight: nonLu ? .semibold : .regular))
                        .lineLimit(1)
                    Spacer()
                    Text(Dates.courte(evenement.date))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                Text("\(evenement.aut) — \(evenement.art)")
                    .font(.system(size: 11))
                    .lineLimit(1)
                Text("\(evenement.dossier_nom) · \(evenement.organe)")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
    }
}
