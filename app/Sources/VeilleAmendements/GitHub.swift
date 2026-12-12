import Foundation
import Security

/// Jeton GitHub conservé dans le trousseau macOS (jamais en clair sur le disque).
enum Trousseau {
    private static let service = "VeilleAmendements"

    static func lire(compte: String = "github-token") -> String? {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: compte,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var res: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &res) == errSecSuccess,
              let data = res as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func enregistrer(_ valeur: String, compte: String = "github-token") {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: compte,
        ]
        SecItemDelete(base as CFDictionary)
        let propre = valeur.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !propre.isEmpty else { return }
        var ajout = base
        ajout[kSecValueData as String] = Data(propre.utf8)
        SecItemAdd(ajout as CFDictionary, nil)
    }
}

/// Appels à l'API GitHub : lancer une collecte, lire et modifier config.json.
struct GitHubAPI {
    let depot: String
    let branche: String
    let jeton: String

    enum Erreur: LocalizedError {
        case pasDeJeton, http(Int, String)
        var errorDescription: String? {
            switch self {
            case .pasDeJeton: return "Ajoutez un jeton GitHub dans Réglages › Dépôt."
            case .http(let code, let msg): return "GitHub a répondu \(code) : \(msg)"
            }
        }
    }

    static func depuisReglages() throws -> GitHubAPI {
        let store = UserDefaults.standard
        guard let jeton = Trousseau.lire(), !jeton.isEmpty else { throw Erreur.pasDeJeton }
        return GitHubAPI(depot: store.string(forKey: "depot") ?? "",
                         branche: store.string(forKey: "branche") ?? "main",
                         jeton: jeton)
    }

    private func requete(_ chemin: String, methode: String = "GET", corps: [String: Any]? = nil) async throws -> Data {
        guard let url = URL(string: "https://api.github.com/repos/\(depot)/\(chemin)") else { throw URLError(.badURL) }
        var r = URLRequest(url: url)
        r.httpMethod = methode
        r.cachePolicy = .reloadIgnoringLocalCacheData
        r.setValue("Bearer \(jeton)", forHTTPHeaderField: "Authorization")
        r.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        r.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        if let corps {
            r.httpBody = try JSONSerialization.data(withJSONObject: corps)
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, rep) = try await URLSession.shared.data(for: r)
        let code = (rep as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            let msg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["message"] as? String
            throw Erreur.http(code, msg ?? "erreur inconnue")
        }
        return data
    }

    /// Déclenche immédiatement le workflow de collecte.
    func lancerCollecte() async throws {
        _ = try await requete("actions/workflows/collecte.yml/dispatches", methode: "POST",
                              corps: ["ref": branche])
    }

    func lireConfig() async throws -> (ConfigDepot, String) {
        let data = try await requete("contents/config.json?ref=\(branche)")
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sha = obj["sha"] as? String,
              let b64 = obj["content"] as? String,
              let brut = Data(base64Encoded: b64.replacingOccurrences(of: "\n", with: "")) else {
            throw Erreur.http(0, "config.json illisible")
        }
        return (try JSONDecoder().decode(ConfigDepot.self, from: brut), sha)
    }

    func enregistrerConfig(_ config: ConfigDepot) async throws {
        let (_, sha) = try await lireConfig()
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try enc.encode(config) + Data("\n".utf8)
        _ = try await requete("contents/config.json", methode: "PUT", corps: [
            "message": "Réglages : textes suivis et alertes (depuis l'app)",
            "content": data.base64EncodedString(),
            "sha": sha,
            "branch": branche,
        ])
    }
}
