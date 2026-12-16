import SwiftUI
#if os(macOS)
import AppKit
typealias PlatformImage = NSImage
#else
import UIKit
typealias PlatformImage = UIImage
#endif
import UserNotifications

/// Small helpers that hide the differences between the Mac and iPhone/iPad builds.
enum Platform {
    static var isMac: Bool {
        #if os(macOS)
        true
        #else
        false
        #endif
    }

    /// True while the app is the one the user is looking at.
    @MainActor static var isActive: Bool {
        #if os(macOS)
        NSApp.isActive
        #else
        UIApplication.shared.applicationState == .active
        #endif
    }

    /// The unread count on the Dock icon (Mac) or home-screen icon (iPhone/iPad). 0 clears it.
    @MainActor static func setBadge(_ n: Int) {
        #if os(macOS)
        NSApp.dockTile.badgeLabel = n > 0 ? String(n) : nil
        #else
        UNUserNotificationCenter.current().setBadgeCount(n)
        #endif
    }

    static func copy(_ text: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #else
        UIPasteboard.general.string = text
        #endif
    }

    static func image(_ data: Data) -> PlatformImage? { PlatformImage(data: data) }
    static func image(named name: String) -> PlatformImage? {
        if let i = PlatformImage(named: name) { return i }
        for ext in ["jpg", "jpeg", "png"] {   // bundled files that are not in the asset catalog
            if let u = Bundle.main.url(forResource: name, withExtension: ext), let d = try? Data(contentsOf: u) { return PlatformImage(data: d) }
        }
        return nil
    }
    static func image(cg: CGImage) -> PlatformImage {
        #if os(macOS)
        NSImage(cgImage: cg, size: .zero)
        #else
        UIImage(cgImage: cg)
        #endif
    }

    @MainActor static func openNotificationSettings() {
        #if os(macOS)
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!)
        #else
        if let u = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(u) }
        #endif
    }
}

extension Image {
    init(platformImage img: PlatformImage) {
        #if os(macOS)
        self.init(nsImage: img)
        #else
        self.init(uiImage: img)
        #endif
    }
}

extension View {
    /// A minimum window/pane size that only applies on the Mac. On iPhone and iPad the screen decides,
    /// but panes that should stretch still do.
    @ViewBuilder func macFrame(minWidth: CGFloat? = nil, idealWidth: CGFloat? = nil, maxWidth: CGFloat? = nil,
                               minHeight: CGFloat? = nil, maxHeight: CGFloat? = nil) -> some View {
        #if os(macOS)
        frame(minWidth: minWidth, idealWidth: idealWidth, maxWidth: maxWidth, minHeight: minHeight, maxHeight: maxHeight)
        #else
        frame(maxWidth: maxWidth == .infinity ? .infinity : nil, maxHeight: maxHeight == .infinity ? .infinity : nil)
        #endif
    }

    /// A checkbox on the Mac, a switch on iPhone and iPad.
    @ViewBuilder func checkboxToggle() -> some View {
        #if os(macOS)
        toggleStyle(.checkbox)
        #else
        toggleStyle(.switch).fixedSize()
        #endif
    }

    @ViewBuilder func borderlessMenu() -> some View {
        #if os(macOS)
        menuStyle(.borderlessButton)
        #else
        self
        #endif
    }
}

#if !os(macOS)
/// iPhone and iPad stand-in for the Mac's side-by-side split view. On an iPad (regular width) the panes sit
/// side by side, with the first pane at a sidebar-like width. On an iPhone they stack, list on top.
struct HSplitView<Content: View>: View {
    @Environment(\.horizontalSizeClass) private var size
    @ViewBuilder var content: Content

    var body: some View {
        Group(subviews: content) { panes in
            if size == .compact {
                VStack(spacing: 0) {
                    if let first = panes.first { first.frame(maxWidth: .infinity).frame(height: 280) }
                    Divider()
                    ForEach(panes.dropFirst()) { $0.frame(maxWidth: .infinity, maxHeight: .infinity) }
                }
            } else {
                HStack(spacing: 0) {
                    if let first = panes.first { first.frame(width: 300) }
                    Divider()
                    ForEach(panes.dropFirst()) { $0.frame(maxWidth: .infinity, maxHeight: .infinity) }
                }
            }
        }
    }
}
#endif

extension Color {
    static var platformTextBackground: Color {
        #if os(macOS)
        Color(nsColor: .textBackgroundColor)
        #else
        Color(uiColor: .systemBackground)
        #endif
    }
    static var platformControlBackground: Color {
        #if os(macOS)
        Color(nsColor: .controlBackgroundColor)
        #else
        Color(uiColor: .secondarySystemBackground)
        #endif
    }
}

extension EnvironmentValues {
    /// True when the page area is narrow (iPhone, iPhone Duo beside the sidebar, iPad split screen):
    /// layouts that sit side by side on the Mac stack instead. Set from the page's measured width.
    @Entry var isCompact = false
}

extension View {
    /// Measures this area's width and marks it compact when it's too narrow for the Mac layout.
    @ViewBuilder func compactWhenNarrow(below limit: CGFloat = 700) -> some View {
        #if os(iOS)
        modifier(CompactWhenNarrow(limit: limit))
        #else
        self
        #endif
    }
}

#if os(iOS)
private struct CompactWhenNarrow: ViewModifier {
    let limit: CGFloat
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var width: CGFloat = 0
    func body(content: Content) -> some View {
        content
            .environment(\.isCompact, sizeClass == .compact || (width > 0 && width < limit))
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}
#endif

/// A row on the Mac and iPad; a column on iPhone.
struct AdaptiveStack<Content: View>: View {
    @Environment(\.isCompact) private var compact
    var spacing: CGFloat = 14
    var rowAlignment: VerticalAlignment = .top
    @ViewBuilder var content: Content
    var body: some View {
        if compact {
            VStack(alignment: .leading, spacing: spacing) { content }
        } else {
            HStack(alignment: rowAlignment, spacing: spacing) { content }
        }
    }
}

/// Equal-width tiles: one row on the Mac and iPad, a grid of `compactColumns` on iPhone.
struct TileRow<Content: View>: View {
    @Environment(\.isCompact) private var compact
    var spacing: CGFloat = 12
    var compactColumns = 2
    @ViewBuilder var content: Content
    var body: some View {
        if compact {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: spacing), count: compactColumns), spacing: spacing) { content }
        } else {
            HStack(spacing: spacing) { content }
        }
    }
}

/// Lays out its children left to right and wraps to a new line when the row is full.
struct FlowRow: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, widest: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > maxW { y += rowH + spacing; x = 0; rowH = 0 }
            x += s.width + spacing; rowH = max(rowH, s.height); widest = max(widest, x - spacing)
        }
        return CGSize(width: min(widest, maxW), height: y + rowH)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = b.minX, y = b.minY, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > b.minX && x + s.width > b.maxX { y += rowH + spacing; x = b.minX; rowH = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing; rowH = max(rowH, s.height)
        }
    }
}

extension View {
    /// Inside a vertical ScrollView on iPhone/iPad: never grow wider than the screen.
    @ViewBuilder func fitScreenWidth() -> some View {
        #if os(iOS)
        ClampToOfferedWidth { self }
        #else
        self
        #endif
    }
}

private struct PagePadding: ViewModifier {
    @Environment(\.isCompact) private var compact
    func body(content: Content) -> some View { content.padding(compact ? 14 : 24) }
}
extension View {
    /// The page's outer margin: roomy on the Mac and iPad, tighter on iPhone.
    func pagePadding() -> some View { modifier(PagePadding()) }
}


/// Makes its child exactly as wide as the space offered (the scroll view's safe width), never wider.
/// Unlike the screen width, this respects side insets such as the iPhone Duo's status strip.
struct ClampToOfferedWidth: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let v = subviews.first else { return .zero }
        let w = proposal.width ?? v.sizeThatFits(.unspecified).width
        return CGSize(width: w, height: v.sizeThatFits(ProposedViewSize(width: w, height: nil)).height)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: b.origin, proposal: ProposedViewSize(width: b.width, height: nil))
    }
}

extension View {
    /// iPhone Duo (open) and iPad: let the page run to the right edge instead of stopping at the
    /// status-bar strip's inset, which only holds the clock in the top corner there. On a narrow
    /// screen (the Duo's closed screen) the strip also holds the Back button, so the inset stays.
    @ViewBuilder func fullWidthBesideStatusStrip() -> some View {
        #if os(iOS)
        modifier(FullWidthBesideStatusStrip())
        #else
        self
        #endif
    }
}

#if os(iOS)
private struct FullWidthBesideStatusStrip: ViewModifier {
    @Environment(\.horizontalSizeClass) private var sizeClass
    func body(content: Content) -> some View {
        if sizeClass == .regular {
            content.ignoresSafeArea(.container, edges: .trailing)
        } else {
            content
        }
    }
}
#endif
