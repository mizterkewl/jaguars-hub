import SwiftUI
import UserNotifications

@main
struct JaguarsHubApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    #else
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
    #endif
    @StateObject private var hub = HubStore()
    @StateObject private var inbox = InboxStore()
    @StateObject private var nav = Navigator.shared

    init() { Theme.registerFonts() }

    var body: some Scene {
        WindowGroup("Jaguars Hub") {
            RootView()
                .environmentObject(hub)
                .environmentObject(inbox)
                .environmentObject(nav)
                .macFrame(minWidth: 940, minHeight: 600)
                .tint(.jagPink)
        }
        #if os(macOS)
        .windowToolbarStyle(.unified(showsTitle: false))
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Team") {
                Button("Sync Now") { Task { await hub.sync() } }
                    .keyboardShortcut("r")
                    .disabled(hub.role == .unknown)
                Divider()
                ForEach(Section.visible(for: hub.role)) { s in
                    if let k = s.shortcut {
                        Button(s.title) { nav.section = s }.keyboardShortcut(k)
                    }
                }
                Divider()
                Button("Sign Out") { Task { inbox.stop(); await hub.signOut() } }
                    .disabled(hub.role == .signedOut)
            }
        }
        #endif
        #if os(macOS)
        Settings {
            SettingsView().environmentObject(hub).environmentObject(inbox).frame(width: 440)
        }
        #endif
    }
}

#if os(macOS)
final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching(_ n: Notification) {
        UNUserNotificationCenter.current().delegate = self
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }
    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification,
                                withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .sound])
    }
    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse,
                                withCompletionHandler done: @escaping () -> Void) {
        if let t = r.notification.request.content.userInfo["thread"] as? String {
            Task { @MainActor in Navigator.shared.section = .inbox; Navigator.shared.openThread = t }
        }
        NSApp.activate(ignoringOtherApps: true)
        done()
    }
}
#else
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }
    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification,
                                withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .sound])
    }
    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse,
                                withCompletionHandler done: @escaping () -> Void) {
        if let t = r.notification.request.content.userInfo["thread"] as? String {
            Task { @MainActor in Navigator.shared.section = .inbox; Navigator.shared.openThread = t }
        }
        done()
    }
}
#endif

@MainActor
final class Navigator: ObservableObject {
    static let shared = Navigator()
    @Published var section: Section? = .home
    @Published var openThread: String?
    /// The news post or announcement to show on the News page (its doc path).
    @Published var newsArticle: String?

    func openNews(_ path: String) { newsArticle = path; section = .news }
}

enum Section: String, CaseIterable, Identifiable, Hashable {
    case home, schedule, reminders, roster, games, stats, hsstats, gallery, news, orders, registrations, playbook, inbox, accounts
    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "Home"
        case .schedule: "Schedule"
        case .reminders: "Reminders"
        case .roster: "Roster"
        case .games: "Games & Box Scores"
        case .stats: "Season Stats"
        case .hsstats: "High School Stats"
        case .gallery: "Gallery"
        case .news: "News"
        case .orders: "Store & Orders"
        case .registrations: "Registrations"
        case .playbook: "Playbook"
        case .inbox: "Inbox"
        case .accounts: "Player Accounts"
        }
    }
    var icon: String {
        switch self {
        case .home: "house"
        case .schedule: "calendar"
        case .reminders: "bell"
        case .roster: "person.3"
        case .games: "sportscourt"
        case .stats: "chart.bar.xaxis"
        case .hsstats: "graduationcap"
        case .gallery: "photo.on.rectangle"
        case .news: "newspaper"
        case .orders: "bag"
        case .registrations: "list.clipboard"
        case .playbook: "pencil.and.scribble"
        case .inbox: "bubble.left.and.bubble.right"
        case .accounts: "person.badge.key"
        }
    }
    var shortcut: KeyEquivalent? {
        switch self {
        case .home: "1"; case .schedule: "2"; case .roster: "3"; case .games: "4"
        case .gallery: "5"; case .playbook: "6"; case .inbox: "7"
        default: nil
        }
    }
    var group: String {
        switch self {
        case .home: ""
        case .schedule, .reminders: "Calendar"
        case .roster, .games, .stats, .hsstats: "Team"
        case .gallery, .news, .orders, .registrations: "Family & Media"
        case .playbook, .inbox, .accounts: "Players"
        }
    }

    /// Everything anyone can browse without signing in. Orders and Registrations hold family contact details,
    /// so they are for the coach only, like Player Accounts.
    static let publicSections: [Section] = [.home, .schedule, .reminders, .roster, .games, .stats, .hsstats,
                                             .gallery, .news]

    static func visible(for role: Role) -> [Section] {
        switch role {
        case .coach: allCases
        case .player: publicSections + [.playbook, .inbox]
        default: publicSections
        }
    }
}
