import SwiftUI
#if os(iOS)
import EventKit
import EventKitUI
#endif

/// The sections of the Schedule page. Each has one color, used on its cards and on the calendar.
enum EventGroup: String, CaseIterable, Identifiable {
    case games, practices, other
    var id: String { rawValue }

    init(type: String) {
        switch type {
        case "Game", "Tournament", "Scrimmage": self = .games
        case "Practice": self = .practices
        default: self = .other
        }
    }

    var title: String {
        switch self {
        case .games: "Games"
        case .practices: "Practices"
        case .other: "Other Events"
        }
    }
    var icon: String {
        switch self {
        case .games: "basketball.fill"
        case .practices: "figure.basketball"
        case .other: "star.fill"
        }
    }
    var color: Color {
        switch self {
        case .games: .jagPink
        case .practices: .jagCyan
        case .other: .jagGold
        }
    }
    /// The type the coach's "add" button in this section starts with.
    var newType: String {
        switch self {
        case .games: "Game"
        case .practices: "Practice"
        case .other: "Team event"
        }
    }
    /// What belongs here, for an empty section.
    var what: String {
        switch self {
        case .games: "Games, tournaments and scrimmages"
        case .practices: "Practices"
        case .other: "Team events and tryouts"
        }
    }
}

/// Reading a `schedule` record: { type, date "yyyy-MM-dd", start and end "HH:mm", location, team, opp, site, notes }.
extension Doc {
    var eventType: String { self["type"].str.isEmpty ? "Event" : self["type"].str }

    /// "Practice", "Game vs Columbus" or "Game at Columbus". A tournament goes by its name when it has one.
    var eventTitle: String {
        let opp = self["opp"].str, name = self["name"].str.trimmingCharacters(in: .whitespaces)
        let what = self["type"].str == "Tournament" && !name.isEmpty ? name : eventType
        return opp.isEmpty ? what : "\(what) \(self["site"].str == "Away" ? "at" : "vs") \(opp)"
    }
    /// "2:00 PM – 5:00 PM", or as much of it as the coach filled in.
    var eventTimes: String {
        [self["start"].str, self["end"].str].filter { !$0.isEmpty }.map(Dates.time).joined(separator: " – ")
    }

    /// Times on the schedule are New York times, wherever the phone is.
    private static let teamCalendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York") ?? .current
        return c
    }()
    private func moment(_ key: String) -> Date? {
        let d = self["date"].str.prefix(10).split(separator: "-").compactMap { Int($0) }
        let t = self[key].str.split(separator: ":").compactMap { Int($0) }
        guard d.count == 3, t.count >= 2 else { return nil }
        return Self.teamCalendar.date(from: DateComponents(year: d[0], month: d[1], day: d[2], hour: t[0], minute: t[1]))
    }
    var eventStart: Date? { moment("start") }
    /// Nothing when the end is missing or isn't after the start.
    var eventEnd: Date? {
        guard let s = eventStart, let e = moment("end"), e > s else { return nil }
        return e
    }

    func eventIsOn(_ now: Date = Date()) -> Bool {
        guard let s = eventStart, let e = eventEnd else { return false }
        return s <= now && now < e
    }
    /// Over once its end time passes. Without an end time, it stays up until the day is done.
    func eventIsOver(_ now: Date = Date()) -> Bool {
        if let e = eventEnd { return e <= now }
        return self["date"].str < Dates.iso.string(from: now)
    }

    /// "1 hr 30 min"
    var eventLength: String {
        guard let s = eventStart, let e = eventEnd else { return "" }
        let m = Int(e.timeIntervalSince(s) / 60)
        return [m >= 60 ? "\(m / 60) hr" : "", m % 60 > 0 ? "\(m % 60) min" : ""].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// "Today", "Tomorrow", "In 12 days", "Yesterday" or "12 days ago".
    var eventCountdown: String {
        guard let d = Dates.day(self["date"].str), let t = Dates.day(Dates.today),
              let n = Calendar.current.dateComponents([.day], from: t, to: d).day else { return "" }
        switch n {
        case 0: return "Today"
        case 1: return "Tomorrow"
        case -1: return "Yesterday"
        default: return n > 0 ? "In \(n) days" : "\(-n) days ago"
        }
    }

    // MARK: Look

    var eventGroup: EventGroup { EventGroup(type: eventType) }
    var eventColor: Color { eventGroup.color }
    var eventIcon: String {
        switch eventType {
        case "Practice": "figure.basketball"
        case "Game": "basketball.fill"
        case "Tournament": "trophy.fill"
        case "Scrimmage": "sportscourt.fill"
        case Join.eventType: "person.badge.plus"
        default: "person.3.fill"
        }
    }

    // MARK: Sharing

    /// "Jaguars 16U Practice". A reminder keeps its own title.
    var eventFullTitle: String { [collection == "reminders" ? "" : "Jaguars", self["team"].str, eventTitle].filter { !$0.isEmpty }.joined(separator: " ") }

    var eventShareText: String {
        [eventFullTitle, [Dates.pretty(self["date"].str), eventTimes].filter { !$0.isEmpty }.joined(separator: ", "),
         self["location"].str, self["notes"].str].filter { !$0.isEmpty }.joined(separator: "\n")
    }

    /// Searches for the place as the coach typed it, in Apple Maps.
    var eventMap: URL? {
        guard !self["location"].str.isEmpty else { return nil }
        var c = URLComponents(string: "https://maps.apple.com/")
        c?.queryItems = [URLQueryItem(name: "q", value: self["location"].str)]
        return c?.url
    }

    /// The event as a calendar file, for the Mac's Calendar app.
    var eventCalendarFile: String {
        func text(_ s: String) -> String {
            s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: ";", with: "\\;")
                .replacingOccurrences(of: ",", with: "\\,").replacingOccurrences(of: "\r", with: "").replacingOccurrences(of: "\n", with: "\\n")
        }
        func stamp(_ d: Date) -> String {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
            return f.string(from: d)
        }
        var lines = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Jaguars Academy Elite//Jaguars Team Hub//EN", "BEGIN:VEVENT",
                     "UID:\(key)@jaguarshq.com", "DTSTAMP:\(stamp(Date()))", "SUMMARY:\(text(eventFullTitle))"]
        if let s = eventStart {
            lines.append("DTSTART:\(stamp(s))")
            if let e = eventEnd { lines.append("DTEND:\(stamp(e))") }
        } else {
            lines.append("DTSTART;VALUE=DATE:\(self["date"].str.prefix(10).replacingOccurrences(of: "-", with: ""))")
        }
        if !self["location"].str.isEmpty { lines.append("LOCATION:\(text(self["location"].str))") }
        if !self["notes"].str.isEmpty { lines.append("DESCRIPTION:\(text(self["notes"].str))") }
        return (lines + ["END:VEVENT", "END:VCALENDAR", ""]).joined(separator: "\r\n")
    }
}

/// The label of an event page button. Icons differ in height, so each gets the same room and the words line up.
struct EventAction: View {
    let title: String, icon: String
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).frame(height: 14)
            Text(title).lineLimit(1)
        }
    }
}

/// Puts one event in the person's own calendar. They check it and save it themselves, so the app never
/// reads their calendar and never asks for access to it.
struct AddToCalendarButton: View {
    @EnvironmentObject var hub: HubStore
    let event: Doc
    var prominent = true
    #if os(iOS)
    @State private var showing = false
    #endif

    var body: some View {
        Button(action: add) { EventAction(title: "Add to Calendar", icon: "calendar.badge.plus") }
            .buttonStyle(JagButtonStyle(prominent: prominent))
            #if os(iOS)
            .sheet(isPresented: $showing) { NewCalendarEvent(event: event).ignoresSafeArea() }
            #endif
    }

    private func add() {
        #if os(iOS)
        showing = true
        #else
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("Jaguars event.ics")
        do {
            try event.eventCalendarFile.write(to: file, atomically: true, encoding: .utf8)
            if !NSWorkspace.shared.open(file) { hub.errorText = "The Calendar app didn't open." }
        } catch { hub.errorText = "The event couldn't be handed to Calendar. Try again." }
        #endif
    }
}

#if os(iOS)
/// Apple's own "New Event" form, filled in. It runs outside the app, which is why it needs no calendar permission.
private struct NewCalendarEvent: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let event: Doc

    func makeCoordinator() -> Done { Done { dismiss() } }

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let store = EKEventStore(), e = EKEvent(eventStore: store)
        e.title = event.eventFullTitle
        e.location = event["location"].str.isEmpty ? nil : event["location"].str
        e.notes = event["notes"].str.isEmpty ? nil : event["notes"].str
        if let s = event.eventStart {
            e.startDate = s
            e.endDate = event.eventEnd ?? s.addingTimeInterval(3600)
        } else {
            let day = Dates.day(event["date"].str) ?? Date()
            e.isAllDay = true; e.startDate = day; e.endDate = day
        }
        let c = EKEventEditViewController()
        c.eventStore = store
        c.event = e
        c.editViewDelegate = context.coordinator
        return c
    }
    func updateUIViewController(_ c: EKEventEditViewController, context: Context) {}

    final class Done: NSObject, EKEventEditViewDelegate {
        let close: () -> Void
        init(_ close: @escaping () -> Void) { self.close = close }
        func eventEditViewController(_ c: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) { close() }
    }
}
#endif
