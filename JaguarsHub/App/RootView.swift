import SwiftUI

struct RootView: View {
    @EnvironmentObject var hub: HubStore
    @EnvironmentObject var inbox: InboxStore
    @EnvironmentObject var nav: Navigator

    var body: some View {
        Group {
            switch hub.role {
            case .unknown:
                ZStack {
                    JagBackground()
                    VStack(spacing: 16) {
                        Logo().frame(width: 110, height: 110).neon(.jagPink, radius: 24)
                        Text("JAGUARS HUB").font(.jagDisplay(22)).foregroundStyle(Color.jagInk).neon()
                        ProgressView().controlSize(.small)
                    }
                }
            case .signedOut, .pending, .coach, .player:
                // Everyone can browse the public sections; signing in adds Playbook and Inbox.
                MainView()
                    .overlay { WhenHoliday { SnowLayer(section: nav.section ?? .home).ignoresSafeArea() } }
            }
        }
        .font(.jagBody(14))
        .foregroundStyle(Color.jagInk)
        .preferredColorScheme(.dark)
        .task { await hub.start() }
        .onChange(of: hub.role) { r in
            if r.isMember { inbox.start(me: hub.userID, coach: r.isCoach) } else { inbox.stop() }
            if !Section.visible(for: r).contains(nav.section ?? .home) { nav.section = Section.visible(for: r).first }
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

    #if os(iOS)
    /// On iPhone the split view collapses to one column; picking a section shows it.
    @State private var column: NavigationSplitViewColumn = .sidebar
    #endif

    var body: some View {
        #if os(iOS)
        NavigationSplitView(preferredCompactColumn: $column) {
            sidebar.navigationSplitViewColumnWidth(min: 230, ideal: 270, max: 300)
        } detail: { detailStack }
        #else
        NavigationSplitView { sidebar } detail: { detailStack }
        #endif
    }

    var detailStack: some View {
        NavigationStack {
            detail(nav.section ?? Section.visible(for: hub.role).first ?? .home)
        }
        .compactWhenNarrow()
    }

    var sidebar: some View {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 3) {
                        WhenHoliday { Color.clear.frame(height: 5) }   // headroom for the hat
                        HStack(spacing: 10) {
                            Logo().frame(width: 38, height: 38).neon(.jagPink, radius: 10).santaHat(logo: 38)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("JAGUARS").font(.jagDisplay(15)).foregroundStyle(Color.jagInk).neon(.jagPink, radius: 8)
                                Kicker(text: "Academy Elite", color: .jagPink)
                            }
                        }
                        .padding(.horizontal, 10).padding(.bottom, 14)
                        ForEach(groups, id: \.0) { g in
                            if !g.0.isEmpty {
                                Kicker(text: g.0, color: .jagMute).padding(.horizontal, 12).padding(.top, 14).padding(.bottom, 4)
                            }
                            ForEach(g.1) { row($0) }
                        }
                    }
                    .padding(.horizontal, 10).padding(.top, 6)
                }
                SidebarFooter()
            }
            .background(Theme.side.opacity(0.96))
            .navigationSplitViewColumnWidth(min: 210, ideal: 230)
            #if os(iOS)
            .toolbar(.hidden, for: .navigationBar)
            .onChange(of: nav.section) { _ in column = .detail }
            #endif
            // Signing in (or being approved) opens the main page. A saved sign-in at launch doesn't come through here.
            .onChange(of: hub.role) { r in
                guard r.isMember else { return }
                nav.section = .home
                #if os(iOS)
                column = .detail
                #endif
            }
    }

    func row(_ s: Section) -> some View {
        let on = (nav.section ?? .home) == s
        let unread = s == .inbox ? inbox.totalUnread : 0
        return Button {
            nav.section = s
            #if os(iOS)
            column = .detail
            #endif
        } label: {
            HStack(spacing: 11) {
                // Website menu look: the current item's icon sits in a glowing pink-to-purple pill.
                Image(systemName: s.icon).font(.system(size: 14, weight: on ? .semibold : .medium))
                    .foregroundStyle(on ? Color.white : Color.jagMute)
                    .frame(width: 32, height: 24)
                    .background {
                        if on {
                            Capsule().fill(LinearGradient(colors: [Color.jagPink, Color(hex: 0xB06BFF)], startPoint: .topLeading, endPoint: .bottomTrailing))
                                .shadow(color: Color.jagPink.opacity(0.55), radius: 8)
                        }
                    }
                Text(s.title).font(.jagBody(14, weight: on ? .semibold : .regular))
                    .foregroundStyle(on ? Color.white : Color.jagInk.opacity(0.88))
                    .shadow(color: on ? Color.jagPink.opacity(0.7) : .clear, radius: 6)
                    .lineLimit(1).minimumScaleFactor(0.85)
                Spacer()
                if unread > 0 {
                    Text("\(unread)").font(.jagBody(11, weight: .bold)).padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Color.jagPink, in: Capsule()).neon(.jagPink, radius: 6)
                }
            }
            .padding(.horizontal, 8).frame(height: 40)
            .background {
                if on {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(LinearGradient(colors: [Color.jagPink.opacity(0.26), Color.jagBlue.opacity(0.15)], startPoint: .leading, endPoint: .trailing))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.jagPink.opacity(0.4)))
                        .shadow(color: Color.jagPink.opacity(0.28), radius: 10)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.jagInk)
    }

    @ViewBuilder func detail(_ s: Section) -> some View {
        switch s {
        case .home: HomeView()
        case .schedule: ScheduleView()
        case .reminders: RemindersView()
        case .roster: RosterView()
        case .games: GamesView()
        case .stats: StatsView()
        case .hsstats: HighSchoolStatsView()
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
    @EnvironmentObject var inbox: InboxStore
    @State private var showSettings = false
    @State private var showSignIn = false
    var online: Bool { hub.syncText.isEmpty || hub.syncText == "Syncing…" }
    var body: some View {
        Group {
            if hub.role.isMember {
                statusRow(signIn: false)
            } else {
                // One row where there is room (iPhone); the button gets its own row in the narrow iPad and Mac sidebar.
                ViewThatFits(in: .horizontal) {
                    statusRow(signIn: true).frame(idealWidth: 300, maxWidth: .infinity)
                    VStack(spacing: 10) {
                        statusRow(signIn: false)
                        signInButton(wide: true)
                    }
                }
                .sheet(isPresented: $showSignIn) {
                    SignInView().environmentObject(hub)
                        .overlay(alignment: .topTrailing) {
                            Button { showSignIn = false } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 22)) }
                                .buttonStyle(.plain).foregroundStyle(Color.jagMute).padding(14)
                        }
                        .macFrame(minWidth: 480, minHeight: 560)
                }
                .onChange(of: hub.role) { r in if r.isMember { showSignIn = false } }
            }
        }
        .padding(12)
        .background(Color.white.opacity(0.03), in: RoundedRectangle(cornerRadius: 14))
        .snowCap(radius: 14, color: .jagCyan, icicles: 7, seed: 3)
        .padding(10)
    }

    func signInButton(wide: Bool) -> some View {
        Button { showSignIn = true } label: {
            Text(hub.role == .pending ? "Status" : "Sign In").lineLimit(1).frame(maxWidth: wide ? .infinity : nil)
        }
        .buttonStyle(.jag(.jagPink, compact: true))
        .help("Players and coaches sign in for the Playbook and Inbox")
    }

    func statusRow(signIn: Bool) -> some View {
        HStack(spacing: 10) {
            Circle().fill(online ? Color.jagGreen : Color.jagGold).frame(width: 8, height: 8).neon(online ? .jagGreen : .jagGold, radius: 6)
            VStack(alignment: .leading, spacing: 2) {
                Text(hub.role.isCoach ? "Coach" : hub.role == .player ? "Player" : hub.role == .pending ? "Awaiting approval" : "Visitor")
                    .font(.jagBody(13, weight: .semibold))
                Text(hub.syncText.isEmpty ? (hub.lastSync.map { "Synced \($0.formatted(date: .omitted, time: .shortened))" } ?? "Not synced yet") : hub.syncText)
                    .font(.jagBody(11)).foregroundStyle(Color.jagMute).lineLimit(2)
            }
            Spacer()
            Button { Task { await hub.sync() } } label: { Image(systemName: "arrow.clockwise") }
                .buttonStyle(.plain).foregroundStyle(Color.jagMute).help("Sync now (⌘R)")
            if signIn { signInButton(wide: false).fixedSize() }
            #if os(iOS)
            Menu {
                Button("Settings", systemImage: "gearshape") { showSettings = true }
                if hub.role != .signedOut { Button("Sign Out", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                    Task { inbox.stop(); await hub.signOut() }
                } }
            } label: { Image(systemName: "ellipsis.circle").font(.system(size: 18)) }
                .foregroundStyle(Color.jagMute)
                .sheet(isPresented: $showSettings) {
                    NavigationStack {
                        SettingsView().environmentObject(hub).environmentObject(inbox)
                            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showSettings = false } } }
                    }
                }
            #endif
        }
    }
}

/// Pages and contacts shown in Settings and at sign-up.
enum Legal {
    static let privacy = URL(string: "https://jaguarshq.com/privacy/")!
    static let contact = URL(string: "mailto:thejaeinc@gmail.com")!
}

struct SettingsView: View {
    @EnvironmentObject var hub: HubStore
    @EnvironmentObject var inbox: InboxStore
    @State private var confirmDelete = false
    @State private var deleting = false
    @State private var deleteError: String?
    @AppStorage(Holiday.settingKey) private var holiday = true
    var body: some View {
        Form {
            LabeledContent("Signed in as", value: hub.email.isEmpty ? "Not signed in" : hub.email)
            LabeledContent("Role", value: hub.role.rawValue.capitalized)
            LabeledContent("Data folder") {
                #if os(macOS)
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([AppPaths.dir]) }
                #else
                Text(AppPaths.dir.lastPathComponent).foregroundStyle(Color.jagMute)
                #endif
            }
            LabeledContent("Notifications") {
                Button("Open Settings") {
                    Platform.openNotificationSettings()
                }
            }
            if Holiday.inSeason() { Toggle("Christmas lights and snow", isOn: $holiday) }
            Link("Privacy Policy and Chat Rules", destination: Legal.privacy)
            Link("Contact thejaeinc@gmail.com", destination: Legal.contact)
            if !inbox.blocked.isEmpty {
                SwiftUI.Section("Blocked people") {
                    ForEach(inbox.blocked.sorted(), id: \.self) { id in
                        LabeledContent(inbox.name(id)) { Button("Unblock") { inbox.setBlocked(id, false) } }
                    }
                }
            }
            if hub.role == .player || hub.role == .pending {
                SwiftUI.Section {
                    Button("Delete Account…", role: .destructive) { confirmDelete = true }.disabled(deleting)
                    if deleting { ProgressView().controlSize(.small) }
                    if let deleteError { Text(deleteError).foregroundStyle(Color.jagGold) }
                }
            }
        }
        .font(.jagBody(13))
        .padding(20)
        .preferredColorScheme(.dark)
        .confirmationDialog("Delete your account?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Account", role: .destructive) {
                deleting = true; deleteError = nil
                Task {
                    do { try await hub.deleteAccount() } catch { deleteError = error.localizedDescription }
                    deleting = false
                }
            }
        } message: { Text("This permanently deletes your sign-in, your name and every message you sent. It can't be undone.") }
    }
}
