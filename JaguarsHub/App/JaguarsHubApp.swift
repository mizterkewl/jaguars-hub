import SwiftUI
#if os(iOS)
import UserNotifications
#endif

@main
struct JaguarsHubApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    #else
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
    #endif
    @StateObject private var hub = HubStore()
    @StateObject private var nav = Navigator.shared

    init() { Theme.registerFonts() }

    var body: some Scene {
        WindowGroup("Jaguars Team Hub") {
            RootView()
                .environmentObject(hub)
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
                        Button(s.title) { nav.go(s) }.keyboardShortcut(k)
                    }
                }
                Divider()
                Button("Sign Out") { Task { await hub.signOut() } }
                    .disabled(hub.role == .signedOut)
            }
        }
        #endif
        #if os(macOS)
        Settings {
            SettingsView().environmentObject(hub).frame(width: 440)
        }
        #endif
    }
}

#if os(macOS)
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Dark in every window, sheets and Settings included, even when the Mac is set to light.
    func applicationWillFinishLaunching(_ n: Notification) { NSApp.appearance = NSAppearance(named: .darkAqua) }
    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }
}
#else
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // Earlier versions put the unread message count on the icon; clear one left behind.
        UNUserNotificationCenter.current().setBadgeCount(0)
        return true
    }
}
#endif

@MainActor
final class Navigator: ObservableObject {
    static let shared = Navigator()
    @Published var section: Section? = .home
    /// The news post or announcement to show on the News page (its doc path).
    @Published var newsArticle: String?
    /// The game to show on Games & Box Scores (its doc path).
    @Published var game: String?
    /// The reminder to put on the clock on the Reminders page (its doc path).
    @Published var reminder: String?

    /// Counts the times the page already on show was picked again.
    @Published private(set) var again = 0

    /// Opens a page from the menu. Picking the page on show closes an event or player left open on it.
    func go(_ s: Section) {
        if section == s { again += 1 } else { section = s }
    }
    func openNews(_ path: String) { newsArticle = path; section = .news }
    func openGame(_ path: String) { game = path; section = .games }
    func openReminder(_ path: String) { reminder = path; section = .reminders }
}

enum Section: String, CaseIterable, Identifiable, Hashable {
    case home, join, schedule, reminders, roster, games, stats, hsstats, gallery, news, orders
    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "Home"
        case .join: "Join & Tryouts"
        case .schedule: "Schedule"
        case .reminders: "Reminders"
        case .roster: "Roster"
        case .games: "Games & Box Scores"
        case .stats: "Season Stats"
        case .hsstats: "High School Stats"
        case .gallery: "Gallery"
        case .news: "News"
        case .orders: "Store & Orders"
        }
    }
    var icon: String {
        switch self {
        case .home: "house"
        case .join: "person.badge.plus"
        case .schedule: "calendar"
        case .reminders: "bell"
        case .roster: "person.3"
        case .games: "sportscourt"
        case .stats: "chart.bar.xaxis"
        case .hsstats: "graduationcap"
        case .gallery: "photo.on.rectangle"
        case .news: "newspaper"
        case .orders: "bag"
        }
    }
    var shortcut: KeyEquivalent? {
        switch self {
        case .home: "1"; case .schedule: "2"; case .roster: "3"; case .games: "4"
        case .gallery: "5"
        default: nil
        }
    }
    var group: String {
        switch self {
        case .home, .join: ""
        case .schedule, .reminders: "Calendar"
        case .roster, .games, .stats, .hsstats: "Team"
        case .gallery, .news, .orders: "Family & Media"
        }
    }

    /// Everything anyone can browse without signing in. Orders hold family contact details,
    /// so they are for the coach only.
    static let publicSections: [Section] = [.home, .join, .schedule, .reminders, .roster, .games, .stats, .hsstats,
                                             .gallery, .news]

    static func visible(for role: Role) -> [Section] {
        switch role {
        case .coach: allCases
        default: publicSections
        }
    }
}
