import SwiftUI

/// Chooses one of the teams, or adds a new one without leaving the form.
struct TeamPicker: View {
    @EnvironmentObject var hub: HubStore
    @Binding var team: String
    @State private var naming = false
    private static let new = "\u{1}new"

    var body: some View {
        let current = hub.teamName(team)
        let all = hub.teams(of: hub.players)
        Picker("Team", selection: Binding(get: { current }, set: { if $0 == Self.new { naming = true } else { team = $0 } })) {
            Text("No team").tag("")
            ForEach(all, id: \.self) { Text($0).tag($0) }
            // A name typed before there was a team list stays as it is until it's changed.
            if !current.isEmpty && !all.contains(current) { Text(current).tag(current) }
            Divider()
            Text("New team…").tag(Self.new)
        }
        .newTeamAlert(isPresented: $naming) { team = $0 }
    }
}

private struct NewTeamAlert: ViewModifier {
    @EnvironmentObject var hub: HubStore
    @Binding var isPresented: Bool
    let added: (String) -> Void
    @State private var name = ""

    func body(content: Content) -> some View {
        content.alert("New Team", isPresented: $isPresented) {
            TextField("Team name, e.g. 17U", text: $name)
            Button("Cancel", role: .cancel) { name = "" }
            Button("Add") {
                if let t = hub.addTeam(name) { added(t) }
                name = ""
            }
        } message: { Text("You can put players, games and events on it right away.") }
    }
}

extension View {
    /// Asks the coach for a team name, adds the team and hands back its name.
    func newTeamAlert(isPresented: Binding<Bool>, added: @escaping (String) -> Void) -> some View {
        modifier(NewTeamAlert(isPresented: isPresented, added: added))
    }
}
