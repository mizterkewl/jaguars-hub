import SwiftUI

/// Join & Tryouts: tryout dates, the official registration form, and what happens next.
/// Registration happens on Cognito Forms in the browser, so the app never handles or stores those details.
/// Tryout dates are ordinary `schedule` records with the type "Tryout", so they show on the Schedule and Home too.
enum Join {
    /// The public form. "Registeration" is how the form's address is spelled on Cognito Forms; correcting it here breaks the link.
    static let form = URL(string: "https://www.cognitoforms.com/JaguarsAcademyEliteInc/PlayerRegisteration")!
    static let email = "thejaeinc@gmail.com"
    static let eventType = "Tryout"
    static let disclaimer = "Submitting the registration form does not guarantee a spot on the team."
}

extension HubStore {
    /// Tryouts that haven't passed, soonest first.
    var upcomingTryouts: [Doc] {
        list("schedule").filter { $0["type"].str == Join.eventType && $0["date"].str >= Dates.today }
            .sorted { ($0["date"].str, $0["start"].str) < ($1["date"].str, $1["start"].str) }
    }
}

struct JoinView: View {
    @EnvironmentObject var hub: HubStore
    @Environment(\.isCompact) private var compact
    @State private var adding = false
    @State private var editing: Doc?
    @State private var deleting: Doc?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                hero
                tryouts
                nextSteps
            }
            .pagePadding()
            .fitScreenWidth()
        }
        .jagPage("Join & Tryouts", "Play for the Jaguars")
        .sheet(isPresented: $adding) { EventEditor(doc: nil, type: Join.eventType) }
        .sheet(item: $editing) { EventEditor(doc: $0) }
        .confirmDelete("this tryout", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            if let d = deleting { hub.delete(d.path) }
        }
    }

    // MARK: Registration

    var hero: some View {
        VStack(alignment: .leading, spacing: 12) {
            Kicker(text: "Co-op City, Bronx", color: .jagCyan)
            Text("JOIN THE JAGUARS").font(.jagDisplay(compact ? 26 : 34)).foregroundStyle(.white).neon(.jagPink, radius: 16)
                .fixedSize(horizontal: false, vertical: true)
            Text("A Bronx youth travel basketball program for boys ages 13 to 19, plus a Post-Grad summer team for Jaguars alumni ages 18 to 20. We train hard, play hard, and get every player ready for the classroom, the college court and life.")
                .font(.jagBody(14.5)).foregroundStyle(Color.jagMute).fixedSize(horizontal: false, vertical: true)
            Link(destination: Join.form) { Label("Register a Player", systemImage: "square.and.pencil") }
                .buttonStyle(.jagProminent).padding(.top, 4)
                .accessibilityHint("Opens the official registration form in your browser")
            Text("Opens our official registration form in your browser. If the player is under 18, a parent or guardian should fill it out.")
                .font(.jagBody(12.5)).foregroundStyle(Color.jagMute).fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Color.jagGold)
                Text(Join.disclaimer).font(.jagBody(13.5, weight: .semibold)).foregroundStyle(Color.jagInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.jagGold.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.jagGold.opacity(0.5)))
        }
        .padding(compact ? 18 : 26)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [Color.jagPink.opacity(0.18), Color.jagBlue.opacity(0.12), .clear], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 26))
        .background(Color(hex: 0x11131C), in: RoundedRectangle(cornerRadius: 26))
        .overlay(RoundedRectangle(cornerRadius: 26).stroke(Color.white.opacity(0.12)))
    }

    // MARK: Tryout dates

    var tryouts: some View {
        HomeSection(title: "Tryout Dates", icon: "calendar", color: .jagGold) {
            Button { adding = true } label: { Label("Add Tryout", systemImage: "plus") }
                .buttonStyle(.jag(.jagGold, prominent: false, compact: true)).coachOnly()
        } content: {
            let dates = hub.upcomingTryouts
            if dates.isEmpty {
                Text("No tryout dates are posted right now. Check back here, or register to let us know you're interested.")
                    .font(.jagBody(13.5)).foregroundStyle(Color.jagMute).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(dates) { e in
                VStack(alignment: .leading, spacing: 10) {
                    EventRow(e: e)
                    if hub.role.isCoach {
                        HStack(spacing: 8) {
                            Button("Edit") { editing = e }.buttonStyle(.jag(.jagBlue, prominent: false, compact: true))
                            Button("Delete") { deleting = e }.buttonStyle(.jag(.jagMute, prominent: false, compact: true))
                        }
                    }
                }
                .jagCard(padding: 14, radius: 18)
            }
        }
    }

    // MARK: What happens next

    var nextSteps: some View {
        HomeSection(title: "What Happens Next", icon: "list.number", color: .jagBlue) {
        } content: {
            AdaptiveStack(spacing: 12) {
                step("1", "Register", "Fill out the official registration form.", .jagPink)
                step("2", "Hear from us", "A coach reviews the form and follows up with the next steps.", .jagBlue)
                step("3", "Come to a tryout", "Compete, listen and work. Registering alone doesn't guarantee a spot.", .jagGold)
            }
            Link(destination: URL(string: "mailto:\(Join.email)")!) { Label("Questions? \(Join.email)", systemImage: "envelope") }
                .font(.jagBody(13, weight: .semibold)).foregroundStyle(Color.jagCyan)
        }
    }

    func step(_ n: String, _ title: String, _ detail: String, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(n).font(.jagDisplay(24)).foregroundStyle(c).neon(c, radius: 8)
            Text(title).font(.jagBody(14.5, weight: .semibold))
            Text(detail).font(.jagBody(13)).foregroundStyle(Color.jagMute).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .jagCard(padding: 14, radius: 18, accent: c)
    }
}

/// Home banner that leads to Join & Tryouts.
struct JoinBanner: View {
    @EnvironmentObject var hub: HubStore
    @EnvironmentObject var nav: Navigator

    var body: some View {
        Button { nav.section = .join } label: {
            HStack(spacing: 14) {
                Image(systemName: Section.join.icon).font(.system(size: 22, weight: .bold)).foregroundStyle(Color.jagGold).neon(.jagGold, radius: 8)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Want to play for the Jaguars?").font(.jagBody(15, weight: .bold)).foregroundStyle(Color.jagInk)
                    Text(hub.upcomingTryouts.first.map { "Next tryout: \(Dates.pretty($0["date"].str))" } ?? "Register and see tryout information")
                        .font(.jagBody(12.5)).foregroundStyle(Color.jagMute)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Color.jagMute)
            }
            .jagCard(padding: 16, radius: 20, accent: .jagGold)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
