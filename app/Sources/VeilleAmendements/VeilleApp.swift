import AppKit
import SwiftUI
import UserNotifications

@main
struct VeilleApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var store = Store.shared

    var body: some Scene {
        WindowGroup("Veille amendements", id: "principale") {
            FenetrePrincipale()
                .environmentObject(store)
                .frame(minWidth: 980, minHeight: 600)
                .background(OngletsFenetre())
                .task { store.demarrer() }
        }
        .defaultSize(width: 1280, height: 800)
        .commands {
            CommandesOnglets()
            CommandGroup(after: .newItem) {
                Divider()
                Button("Actualiser") { Task { await store.actualiser() } }
                    .keyboardShortcut("r", modifiers: .command)
                Button("Lancer une collecte maintenant") {
                    Task {
                        do { try await GitHubAPI.depuisReglages().lancerCollecte() }
                        catch { store.erreur = error.localizedDescription }
                    }
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
            }
        }

        // Onglets Légifrance : chacun s'ouvre sur une recherche ou un article
        WindowGroup("Légifrance", id: "legifrance", for: CibleLegifrance.self) { $cible in
            VueLegifrance(cible: cible ?? CibleLegifrance())
                .frame(minWidth: 900, minHeight: 560)
        }
        .defaultSize(width: 1240, height: 800)

        MenuBarExtra {
            PanneauBarreMenus()
                .environmentObject(store)
                .task { store.demarrer() }
        } label: {
            EtiquetteBarreMenus().environmentObject(store)
        }
        .menuBarExtraStyle(.window)

        Settings {
            Reglages()
                .environmentObject(store)
        }
    }
}

/// Menu Fichier : nouveaux onglets et accès rapide à Légifrance.
struct CommandesOnglets: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Nouvel onglet") { openWindow(id: "principale") }
                .keyboardShortcut("t", modifiers: .command)
            Button("Rechercher dans Légifrance…") { openWindow(id: "legifrance", value: CibleLegifrance()) }
                .keyboardShortcut("l", modifiers: .command)
        }
    }
}

/// Fait s'ouvrir chaque nouvelle fenêtre comme un onglet de la fenêtre existante (comme Safari ou Mail).
struct OngletsFenetre: NSViewRepresentable {
    final class Vue: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let w = window else { return }
            w.tabbingIdentifier = "VeilleAmendements"
            w.tabbingMode = .preferred
        }
    }

    func makeNSView(context: Context) -> NSView { Vue() }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

/// Icône de la barre de menus, avec le nombre de non-lus façon Mail.
struct EtiquetteBarreMenus: View {
    @EnvironmentObject var store: Store
    var body: some View {
        let n = store.compte(.nonLus)
        HStack(spacing: 3) {
            Image(systemName: n > 0 ? "doc.text.fill" : "doc.text")
            if n > 0 { Text("\(n)") }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self
        NSWindow.allowsAutomaticWindowTabbing = true
    }

    // Afficher les notifications même quand l'app est au premier plan
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    // Un clic sur la notification ouvre l'app
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        NSApp.activate(ignoringOtherApps: true)
        completionHandler()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
