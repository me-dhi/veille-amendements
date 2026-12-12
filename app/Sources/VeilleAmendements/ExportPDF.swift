import AppKit
import Foundation
import PDFKit
import UniformTypeIdentifiers

/// Export PDF : on récupère les PDF officiels de l'Assemblée (identiques à l'export du site)
/// et on les assemble en un seul document, dans l'ordre demandé.
@MainActor
final class ExportPDF: ObservableObject {
    static let shared = ExportPDF()

    @Published private(set) var enCours = false
    @Published private(set) var faits = 0
    @Published private(set) var total = 0
    @Published var message: String?

    private var tache: Task<Void, Never>?

    /// Ouvre la fenêtre d'enregistrement puis lance l'export.
    func exporter(_ amendements: [Amendement], nom: String) {
        let liste = amendements.filter { $0.uid.hasPrefix("AMA") }
        guard !liste.isEmpty, !enCours else { return }

        if liste.count > 300 {
            let alerte = NSAlert()
            alerte.messageText = "Exporter \(liste.count) amendements ?"
            alerte.informativeText = "Chaque amendement est téléchargé depuis le site de l'Assemblée : comptez une à quelques minutes pour une liasse de cette taille."
            alerte.addButton(withTitle: "Exporter")
            alerte.addButton(withTitle: "Annuler")
            guard alerte.runModal() == .alertFirstButtonReturn else { return }
        }

        let panneau = NSSavePanel()
        panneau.allowedContentTypes = [.pdf]
        panneau.canCreateDirectories = true
        panneau.nameFieldStringValue = Self.nomDeFichier(nom) + ".pdf"
        guard panneau.runModal() == .OK, let destination = panneau.url else { return }

        enCours = true
        faits = 0
        total = liste.count
        message = nil
        let uids = liste.map(\.uid)

        tache = Task { [weak self] in
            let donnees = await Self.telecharger(uids) { n in
                await MainActor.run { self?.faits = n }
            }
            guard let self else { return }
            if Task.isCancelled {
                self.enCours = false
                self.message = "Export annulé."
                return
            }
            let document = PDFDocument()
            var manquants: [String] = []
            for (i, data) in donnees.enumerated() {
                guard let data, let source = PDFDocument(data: data) else {
                    manquants.append(liste[i].num)
                    continue
                }
                for p in 0..<source.pageCount {
                    if let page = source.page(at: p)?.copy() as? PDFPage {
                        document.insert(page, at: document.pageCount)
                    }
                }
            }
            document.documentAttributes = [
                PDFDocumentAttribute.titleAttribute: nom,
                PDFDocumentAttribute.creatorAttribute: "Veille amendements",
            ]
            self.enCours = false
            if document.pageCount == 0 {
                self.message = "Aucun PDF n'a pu être récupéré sur le site de l'Assemblée."
                return
            }
            if document.write(to: destination) {
                NSWorkspace.shared.activateFileViewerSelecting([destination])
                if manquants.isEmpty {
                    self.message = "PDF enregistré : \(liste.count) amendement\(liste.count > 1 ? "s" : "")."
                } else {
                    let apercu = manquants.prefix(8).joined(separator: ", ")
                    self.message = "PDF enregistré, sauf \(manquants.count) amendement(s) pas encore publiés en PDF : \(apercu)\(manquants.count > 8 ? "…" : "")."
                }
            } else {
                self.message = "Impossible d'écrire le fichier PDF."
            }
        }
    }

    func annuler() {
        tache?.cancel()
    }

    // MARK: Téléchargement (6 en parallèle, dans l'ordre d'origine)

    nonisolated static func telecharger(_ uids: [String],
                                        avancement: @escaping @Sendable (Int) async -> Void) async -> [Data?] {
        var resultats = [Data?](repeating: nil, count: uids.count)
        await withTaskGroup(of: (Int, Data?).self) { groupe in
            var suivant = 0
            var termines = 0
            let simultanes = min(6, uids.count)
            for _ in 0..<simultanes {
                let i = suivant
                suivant += 1
                groupe.addTask { (i, await charger(uids[i])) }
            }
            while let resultat = await groupe.next() {
                resultats[resultat.0] = resultat.1
                termines += 1
                await avancement(termines)
                if Task.isCancelled {
                    groupe.cancelAll()
                    break
                }
                if suivant < uids.count {
                    let j = suivant
                    suivant += 1
                    groupe.addTask { (j, await charger(uids[j])) }
                }
            }
        }
        return resultats
    }

    nonisolated static func charger(_ uid: String) async -> Data? {
        guard let url = URL(string: "https://www.assemblee-nationale.fr/dyn/opendata/\(uid).pdf") else { return nil }
        for essai in 1...3 {
            if Task.isCancelled { return nil }
            if let reponse = try? await URLSession.shared.data(from: url),
               (reponse.1 as? HTTPURLResponse)?.statusCode == 200,
               reponse.0.starts(with: Data("%PDF".utf8)) {
                return reponse.0
            }
            try? await Task.sleep(nanoseconds: UInt64(essai) * 800_000_000)
        }
        return nil
    }

    static func nomDeFichier(_ s: String) -> String {
        let interdits = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        return s.components(separatedBy: interdits).joined(separator: "-")
            .trimmingCharacters(in: .whitespaces)
    }
}
