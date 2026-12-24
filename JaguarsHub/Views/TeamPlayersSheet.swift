import SwiftUI

/// Puts players on a team: tick the ones already in the app, or create a new one.
struct TeamPlayersSheet: View {
    @EnvironmentObject var hub: HubStore
    let team: String
    @State private var picked = Set<String>()
    @State private var search = ""
    @State private var creating = false

    /// Everyone who isn't on this team yet, active players first.
    var others: [Doc] {
        let list = hub.players.filter { HubStore.teamKey($0["team"].str) != HubStore.teamKey(team) }
            .filter { search.isEmpty || $0["name"].str.localizedCaseInsensitiveContains(search) }
        return list.filter { $0["active"].bool } + list.filter { !$0["active"].bool }
    }

    var body: some View {
        EditorSheet(title: "Add to \(team)", saveTitle: picked.isEmpty ? "Add" : "Add \(picked.count)", canSave: !picked.isEmpty, onSave: add) {
            SwiftUI.Section {
                Button { creating = true } label: { Label("New player…", systemImage: "person.badge.plus") }
            }
            SwiftUI.Section {
                TextField("Search", text: $search, prompt: Text("Search players"))
                if others.isEmpty {
                    Text(search.isEmpty ? "Everyone is already on this team." : "No players match.").foregroundStyle(Color.jagMute)
                }
                ForEach(others) { p in row(p) }
            } footer: {
                Text("A player is on one team at a time, so adding them here moves them off their current team.")
                    .font(.jagBody(12)).foregroundStyle(Color.jagMute)
            }
        }
        .sheet(isPresented: $creating) { PlayerEditor(doc: nil, team: team) }
    }

    func row(_ p: Doc) -> some View {
        let on = picked.contains(p.key)
        let now = p["team"].str.isEmpty ? "No team" : "Now on \(p["team"].str)"
        return Button {
            if on { picked.remove(p.key) } else { picked.insert(p.key) }
        } label: {
            HStack(spacing: 12) {
                Avatar(name: p["name"].str, photo: p["photo"].str, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(p["name"].str).font(.jagBody(14.5, weight: .semibold)).foregroundStyle(Color.jagInk)
                    Text(p["active"].bool ? now : now + " · inactive, becomes active when added")
                        .font(.jagBody(12)).foregroundStyle(Color.jagMute)
                }
                Spacer(minLength: 8)
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3)
                    .foregroundStyle(on ? Color.jagGreen : Color.jagMute)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    func add() {
        for pid in picked where hub.doc("players/" + pid) != nil {
            hub.update("players/" + pid) { $0["team"] = .string(team); $0["active"] = true }
        }
    }
}
