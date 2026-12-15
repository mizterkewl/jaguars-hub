import SwiftUI

extension Color {
    static let jagPink = Color(red: 1, green: 0.18, blue: 0.58)
    static let jagBlue = Color(red: 0.12, green: 0.71, blue: 1)
    static let jagGold = Color(red: 1, green: 0.70, blue: 0.13)
}

struct RootView: View {
    @EnvironmentObject var hub: HubStore
    @EnvironmentObject var inbox: InboxStore
    @EnvironmentObject var nav: Navigator

    var body: some View {
        Group {
            switch hub.role {
            case .unknown:
                ProgressView("Opening Jaguars Hub…").frame(maxWidth: .infinity, maxHeight: .infinity)
            case .signedOut, .pending:
                SignInView()
            case .coach, .player:
                MainView()
            }
        }
        .task { await hub.start() }
        .onChange(of: hub.role) { r in
            if r.isMember {
                inbox.start(me: hub.userID, coach: r.isCoach)
                if !Section.visible(for: r).contains(nav.section ?? .home) { nav.section = Section.visible(for: r).first }
            } else { inbox.stop() }
        }
        .alert("Something went wrong", isPresented: Binding(get: { hub.errorText != nil }, set: { if !$0 { hub.errorText = nil } })) {
            Button("OK") { hub.errorText = nil }
        } message: { Text(hub.errorText ?? "") }
    }
}

struct MainView: View {
    @EnvironmentObject var hub: HubStore
    @EnvironmentObject var inbox: InboxStore
    @EnvironmentObject var nav: Navigator

    private var groups: [(String, [Section])] {
        var out: [(String, [Section])] = []
        for s in Section.visible(for: hub.role) {
            if let i = out.firstIndex(where: { $0.0 == s.group }) { out[i].1.append(s) } else { out.append((s.group, [s])) }
        }
        return out
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $nav.section) {
                ForEach(groups, id: \.0) { g in
                    if g.0.isEmpty {
                        ForEach(g.1) { row($0) }
                    } else {
                        SwiftUI.Section(g.0) { ForEach(g.1) { row($0) } }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220)
            .safeAreaInset(edge: .bottom) { SidebarFooter() }
        } detail: {
            NavigationStack {
                detail(nav.section ?? Section.visible(for: hub.role).first ?? .playbook)
            }
        }
    }

    @ViewBuilder func row(_ s: Section) -> some View {
        Label(s.title, systemImage: s.icon)
            .badge(s == .inbox ? inbox.totalUnread : 0)
            .tag(s)
    }

    @ViewBuilder func detail(_ s: Section) -> some View {
        switch s {
        case .home: HomeView()
        case .schedule: ScheduleView()
        case .reminders: RemindersView()
        case .roster: RosterView()
        case .games: GamesView()
        case .stats: StatsView()
        case .gallery: GalleryView()
        case .news: NewsView()
        case .orders: OrdersView()
        case .registrations: RegistrationsView()
        case .playbook: PlaybookView()
        case .inbox: InboxView()
        case .accounts: AccountsView()
        }
    }
}

struct SidebarFooter: View {
    @EnvironmentObject var hub: HubStore
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Divider()
            HStack(spacing: 8) {
                Image(systemName: hub.role.isCoach ? "whistle" : "figure.basketball")
                    .foregroundStyle(Color.jagPink)
                VStack(alignment: .leading, spacing: 1) {
                    Text(hub.role.isCoach ? "Coach" : "Player").font(.caption.weight(.semibold))
                    Text(hub.syncText.isEmpty ? (hub.lastSync.map { "Synced \($0.formatted(date: .omitted, time: .shortened))" } ?? "Not synced yet") : hub.syncText)
                        .font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer()
                Button { Task { await hub.sync() } } label: { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(.borderless).help("Sync now (⌘R)")
            }
            .padding(.horizontal, 12).padding(.bottom, 10).padding(.top, 4)
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var hub: HubStore
    var body: some View {
        Form {
            LabeledContent("Signed in as", value: hub.email.isEmpty ? "Not signed in" : hub.email)
            LabeledContent("Role", value: hub.role.rawValue.capitalized)
            LabeledContent("Data folder") {
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([AppPaths.dir]) }
            }
            LabeledContent("Notifications") {
                Button("Open Settings") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!)
                }
            }
        }
        .padding(20)
    }
}
