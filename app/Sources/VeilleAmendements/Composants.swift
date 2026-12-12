import AppKit
import SwiftUI

/// Pastille ronde avec les initiales de l'auteur, colorée selon son groupe (comme les contacts de Mail).
struct Pastille: View {
    let auteur: String
    let groupe: String
    var taille: CGFloat = 32

    var body: some View {
        ZStack {
            Circle().fill(couleur.gradient)
            if auteur.localizedCaseInsensitiveContains("gouvernement") {
                Image(systemName: "building.columns.fill")
                    .font(.system(size: taille * 0.42))
                    .foregroundStyle(.white)
            } else {
                Text(initiales)
                    .font(.system(size: taille * 0.38, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: taille, height: taille)
        .accessibilityHidden(true)
    }

    private var initiales: String {
        let civilites: Set<String> = ["M.", "Mme", "MM.", "Mmes"]
        let mots = auteur
            .components(separatedBy: ",").first?
            .split(separator: " ")
            .map(String.init)
            .filter { !civilites.contains($0) } ?? []
        let lettres = [mots.first, mots.count > 1 ? mots.last : nil].compactMap { $0?.first }
        return lettres.isEmpty ? "?" : String(lettres).uppercased()
    }

    /// Couleur stable par groupe (le même groupe a toujours la même couleur).
    private var couleur: Color {
        if auteur.localizedCaseInsensitiveContains("gouvernement") { return Color(nsColor: .systemGray) }
        let palette: [NSColor] = [.systemBlue, .systemPurple, .systemPink, .systemRed, .systemOrange,
                                  .systemYellow, .systemGreen, .systemTeal, .systemIndigo, .systemBrown, .systemMint, .systemCyan]
        let cle = groupe.isEmpty ? auteur : groupe
        var h: UInt64 = 5381
        for u in cle.unicodeScalars { h = (h &* 33) &+ UInt64(u.value) }
        return Color(nsColor: palette[Int(h % UInt64(palette.count))])
    }
}

/// Petite étiquette discrète pour le sort ou l'état.
struct EtiquetteStatut: View {
    let statut: String

    var body: some View {
        if !statut.isEmpty {
            Text(statut)
                .font(.system(size: 10, weight: .medium))
                .padding(.horizontal, 6)
                .padding(.vertical, 1.5)
                .foregroundStyle(couleur)
                .background(couleur.opacity(0.14), in: Capsule())
        }
    }

    private var couleur: Color {
        switch statut {
        case "Adopté": return .green
        case "Rejeté": return .secondary
        case "Retiré", "Tombé", "Non soutenu": return .orange
        case let s where s.hasPrefix("Irrecevable"): return .red
        case "A discuter": return .blue
        default: return .secondary
        }
    }
}
