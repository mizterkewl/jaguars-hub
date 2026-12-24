import SwiftUI

struct InboxView: View {
    @EnvironmentObject var inbox: InboxStore
    @EnvironmentObject var nav: Navigator
    @State private var composing: Compose?
    enum Compose: Identifiable { case dm, group, members; var id: Int { hashValue } }

    var body: some View {
        HSplitView {
            List(selection: $inbox.openThread) {
                if inbox.loaded && inbox.threads.isEmpty {
                    Text("No conversations yet. Start one with the compose button.").foregroundStyle(Color.jagMute)
                }
                ForEach(inbox.sortedThreads) { t in
                    let unread = inbox.unread[t.id] ?? 0
                    HStack(spacing: 10) {
                        Avatar(name: inbox.title(t), size: 34)
                            .overlay(alignment: .bottomTrailing) {
                                if t.kind == "group" { Image(systemName: "person.3.fill").font(.system(size: 9)).padding(3).background(Color.jagBlue, in: Circle()).foregroundStyle(.white) }
                            }
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(inbox.title(t)).fontWeight(unread > 0 ? .bold : .medium).lineLimit(1)
                                if inbox.myMembership(t.id)?.muted == true { Image(systemName: "bell.slash").font(.jagBody(12)).foregroundStyle(Color.jagMute) }
                                Spacer()
                                if let m = inbox.latest[t.id] { Text(m.created.formatted(.relative(presentation: .numeric, unitsStyle: .abbreviated))).font(.jagBody(10.5)).foregroundStyle(Color.jagMute) }
                            }
                            HStack {
                                Text(preview(t)).font(.jagBody(12)).foregroundStyle(Color.jagMute).lineLimit(1)
                                Spacer()
                                if unread > 0 { Text("\(unread)").font(.jagBody(10.5, weight: .bold)).padding(.horizontal, 6).padding(.vertical, 1).background(Color.jagPink, in: Capsule()).foregroundStyle(.white) }
                            }
                        }
                    }
                    .padding(.vertical, 3)
                    .tag(t.id as String?)
                }
            }
            .macFrame(minWidth: 250, idealWidth: 290, maxWidth: 380)
            Group {
                if let id = inbox.openThread, let t = inbox.threads.first(where: { $0.id == id }) {
                    ThreadView(thread: t) { composing = .members }
                } else {
                    EmptyState(icon: "bubble.left.and.bubble.right", title: "Team Inbox", message: "Pick a conversation, or start a new one.")
                }
            }
            .macFrame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
        }
        .jagPage("Inbox")
        .toolbar {
            Menu {
                Button("Direct Message…") { composing = .dm }
                if inbox.isCoach { Button("New Group…") { composing = .group } }
            } label: { Label("New Message", systemImage: "square.and.pencil") }
        }
        .sheet(item: $composing) { c in PeoplePicker(mode: c) }
        .onAppear { if let t = nav.openThread { inbox.openThread = t; nav.openThread = nil } }
        .onChange(of: nav.openThread) { t in if let t { inbox.openThread = t; nav.openThread = nil } }
        .alert("Inbox", isPresented: Binding(get: { inbox.errorText != nil }, set: { if !$0 { inbox.errorText = nil } })) {
            Button("OK") { inbox.errorText = nil }
        } message: { Text(inbox.errorText ?? "") }
    }

    func preview(_ t: InboxStore.Thread) -> String {
        guard let m = inbox.latest[t.id] else { return "No messages yet" }
        if m.deleted { return "Message removed" }
        return (m.sender == inbox.me ? "You: " : (t.kind == "group" ? inbox.name(m.sender).split(separator: " ").first.map { "\($0): " } ?? "" : "")) + m.body
    }
}

struct ThreadView: View {
    @EnvironmentObject var inbox: InboxStore
    let thread: InboxStore.Thread
    let editMembers: () -> Void
    @State private var text = ""
    @State private var sending = false
    @State private var reporting: InboxStore.Message?
    @State private var reason = ""
    @State private var confirmDeleteThread = false
    @State private var blocking: InboxStore.Message?

    var canPost: Bool { !thread.readonly || inbox.isCoach }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(inbox.title(thread)).font(.jagBody(15, weight: .semibold))
                    Text(thread.kind == "group" ? "\(inbox.memberIDs(thread.id).count) members" + (thread.readonly ? " · announcements" : "") : "Direct message")
                        .font(.jagBody(12)).foregroundStyle(Color.jagMute)
                }
                Spacer()
                Button { Task { await inbox.toggleMute() } } label: {
                    Image(systemName: inbox.myMembership(thread.id)?.muted == true ? "bell.slash.fill" : "bell")
                }.help("Mute notifications").buttonStyle(.borderless)
                if inbox.isCoach {
                    Menu {
                        if thread.kind == "group" { Button("Edit Members…", action: editMembers) }
                        Button("Delete Conversation", role: .destructive) { confirmDeleteThread = true }
                    } label: { Image(systemName: "ellipsis.circle") }.borderlessMenu().fixedSize()
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(inbox.messages.enumerated()), id: \.element.id) { i, m in
                            let showName = thread.kind == "group" && m.sender != inbox.me && (i == 0 || inbox.messages[i - 1].sender != m.sender)
                            bubble(m, showName: showName).id(m.id)
                        }
                    }
                    .padding(16)
                    .fitScreenWidth()
                }
                .onChange(of: inbox.messages.last?.id) { id in if let id { withAnimation { proxy.scrollTo(id, anchor: .bottom) } } }
                .onAppear { if let id = inbox.messages.last?.id { proxy.scrollTo(id, anchor: .bottom) } }
            }
            Divider()
            if canPost {
                HStack(alignment: .bottom) {
                    TextField("Message", text: $text, axis: .vertical)
                        .lineLimit(1...6).textFieldStyle(.plain).padding(8)
                        .background(Color.platformTextBackground, in: RoundedRectangle(cornerRadius: 10))
                        .onSubmit(send)
                    Button(action: send) { Image(systemName: "arrow.up.circle.fill").font(.title) }
                        .buttonStyle(.borderless).foregroundStyle(Color.jagPink)
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || sending)
                        .keyboardShortcut(.return, modifiers: .command)
                }
                .padding(12)
            } else {
                Text("Only coaches post in this announcements group.").font(.jagBody(13)).foregroundStyle(Color.jagMute).padding(12)
            }
        }
        .sheet(item: $reporting) { m in
            EditorSheet(title: "Report Message", saveTitle: "Send Report", onSave: { Task { await inbox.report(m.id, reason: reason) }; reason = "" }) {
                Text(m.body).foregroundStyle(Color.jagMute)
                TextField("What's wrong with it?", text: $reason, axis: .vertical).lineLimit(2...4)
            }
        }
        .confirmationDialog("Block \(blocking.map { inbox.name($0.sender) } ?? "")?", isPresented: Binding(get: { blocking != nil }, set: { if !$0 { blocking = nil } }), titleVisibility: .visible, presenting: blocking) { m in
            Button("Block and Report", role: .destructive) {
                Task { await inbox.report(m.id, reason: "Blocked this person"); inbox.setBlocked(m.sender, true) }
            }
            Button("Block", role: .destructive) { inbox.setBlocked(m.sender, true) }
        } message: { _ in Text("You won't see their messages anymore. You can unblock them in Settings.") }
        .confirmDelete("this conversation for everyone", isPresented: $confirmDeleteThread) { Task { await inbox.deleteThread() } }
    }

    func bubble(_ m: InboxStore.Message, showName: Bool) -> some View {
        let mine = m.sender == inbox.me
        return VStack(alignment: mine ? .trailing : .leading, spacing: 2) {
            if showName { Text(inbox.name(m.sender)).font(.jagBody(11.5, weight: .bold)).foregroundStyle(Color.jagMute) }
            Text(m.deleted ? "Message removed" : m.body)
                .italic(m.deleted)
                .textSelection(.enabled)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(mine ? Color.jagPink : Color.platformControlBackground, in: RoundedRectangle(cornerRadius: 14))
                .foregroundStyle(mine ? .white : .primary)
                .opacity(m.deleted ? 0.5 : 1)
                .contextMenu {
                    if !m.deleted {
                        Button("Copy") { Platform.copy(m.body) }
                        if mine || inbox.isCoach { Button("Delete", role: .destructive) { Task { await inbox.deleteMessage(m.id) } } }
                        if !mine {
                            Button("Report…") { reporting = m }
                            Button("Block \(inbox.name(m.sender))…", role: .destructive) { blocking = m }
                        }
                    }
                }
            Text(m.created.formatted(date: .abbreviated, time: .shortened)).font(.jagBody(10.5)).foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
        .padding(mine ? .leading : .trailing, 80)
    }

    func send() {
        let t = text
        guard !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        text = ""; sending = true
        Task { await inbox.send(t); sending = false }
    }
}

struct PeoplePicker: View {
    @EnvironmentObject var inbox: InboxStore
    @Environment(\.dismiss) var dismiss
    let mode: InboxView.Compose
    @State private var selected = Set<String>()
    @State private var title = ""
    @State private var readonly = false
    @State private var search = ""

    var people: [InboxStore.Person] {
        inbox.people.values.filter { $0.id != inbox.me && !(mode == .dm && inbox.blocked.contains($0.id)) && (search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)) }
            .sorted { ($0.role == "coach" ? 0 : 1, $0.name) < ($1.role == "coach" ? 0 : 1, $1.name) }
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(mode == .dm ? "New Direct Message" : mode == .group ? "New Group" : "Edit Members").font(.jagBody(15, weight: .semibold)).padding(.top, 16)
            if mode == .group {
                Form {
                    TextField("Group name", text: $title)
                    Toggle("Announcements only (only coaches can post)", isOn: $readonly)
                }.formStyle(.grouped).frame(height: 130)
            }
            TextField("Search people", text: $search).textFieldStyle(.roundedBorder).padding(.horizontal, 16).padding(.top, 8)
            List(people) { p in
                Button {
                    if mode == .dm { Task { await inbox.startDM(with: p.id) }; dismiss() }
                    else if selected.contains(p.id) { selected.remove(p.id) } else { selected.insert(p.id) }
                } label: {
                    HStack {
                        Avatar(name: p.name, size: 28)
                        Text(p.name)
                        if p.role == "coach" { Tag(text: "Coach", color: .jagPink) }
                        Spacer()
                        if mode != .dm { Image(systemName: selected.contains(p.id) ? "checkmark.circle.fill" : "circle").foregroundStyle(Color.jagPink) }
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            .frame(minHeight: 260)
            HStack {
                if mode != .dm { Button(selected.count == people.count ? "Select None" : "Select Everyone") {
                    selected = selected.count == people.count ? [] : Set(people.map(\.id))
                } }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                if mode == .group {
                    Button("Create Group") { Task { await inbox.createGroup(title: title.trimmingCharacters(in: .whitespaces), members: Array(selected), readonly: readonly) }; dismiss() }
                        .keyboardShortcut(.defaultAction).disabled(title.trimmingCharacters(in: .whitespaces).isEmpty || selected.isEmpty)
                } else if mode == .members {
                    Button("Save") { Task { await inbox.setMembers(Array(selected)) }; dismiss() }.keyboardShortcut(.defaultAction)
                }
            }
            .padding(16)
        }
        .frame(width: 460, height: mode == .group ? 560 : 460)
        .onAppear {
            if mode == .members, let t = inbox.openThread { selected = Set(inbox.memberIDs(t).filter { $0 != inbox.me }) }
        }
    }
}
