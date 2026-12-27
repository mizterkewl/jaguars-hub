import SwiftUI

/// The jaguarshq.com store, mirrored: same products, prices, sizes and ordering steps.
/// Families send order requests by email from the website (Coach Steve confirms sizes and total, then they pay
/// with Cash App or Venmo). Requests are tracked here in `orders/<id>` → { list: [ line ] }, where each line is
/// { id, item, price, qty, size, number, player, parent, phone, email, notes, status, created }.
enum Store {
    struct Product: Identifiable {
        let name: String, price: Int, cat: String, tag: String, text: String, photo: String, asset: String, icon: String
        var id: String { name }
    }
    static let site = "https://jaguarshq.com/"
    static let email = "thejaeinc@gmail.com"
    static let cashTag = "$jaguarsbb", cashURL = "https://cash.app/$jaguarsbb"
    static let venmo = "@jaeinc", venmoURL = "https://venmo.com/u/jaeinc"
    static let fanStore = "https://www.prepsportswear.com/team/us/new-york/bronx/the-jaguars-shopzone-basketball?schoolid=3409404"
    static let sizes = ["YS", "YM", "YL", "YXL", "S", "M", "L", "XL", "2XL", "3XL"]
    static let statuses = ["New", "Confirmed", "Paid", "Ordered", "Ready for pickup", "Delivered", "Cancelled"]
    static let catColor: [String: Color] = ["Uniforms": .jagPink, "Shooting shirts": .jagBlue, "Tees": .jagGreen, "Sublimated": .jagGold]

    static let products: [Product] = [
        .init(name: "Reversible Uniform", price: 45, cat: "Uniforms", tag: "Game day",
              text: "Game-day jersey and shorts. Black with pink and blue streaks on one side, pink on the other. One purchase gets both sides.",
              photo: "uniform-black-front.jpg", asset: "", icon: "tshirt.fill"),
        .init(name: "Sublimated Sweat Suit", price: 50, cat: "Sublimated", tag: "Full set",
              text: "Matching sublimated hoodie and joggers in the Jaguars streak design. The full set for travel days and cold gyms.",
              photo: "sweat-suit-front.jpg", asset: "", icon: "figure.walk"),
        .init(name: "Sublimated Hoodie", price: 25, cat: "Sublimated", tag: "Featured",
              text: "The Jaguars hoodie with the pink and blue slash pattern, front and back.",
              photo: "", asset: "", icon: "tshirt.fill"),
        .init(name: "Sublimated Jogger", price: 25, cat: "Sublimated", tag: "",
              text: "Joggers in the Jaguars streak design with a drawstring waist and cuffed ankles.",
              photo: "jogger-front.jpg", asset: "", icon: "figure.run"),
        .init(name: "Sublimated Quarter Zipper", price: 22, cat: "Sublimated", tag: "",
              text: "Quarter zip with the Jaguars chest logo and streak sleeves. Good for warm-ups and travel.",
              photo: "quarter-zip-front.jpg", asset: "", icon: "tshirt"),
        .init(name: "Long Sleeve Shooting Hoodie", price: 20, cat: "Shooting shirts", tag: "Warm-ups",
              text: "Lightweight hooded shooter for warm-ups and practice.", photo: "", asset: "", icon: "tshirt"),
        .init(name: "Short Sleeve Shooting Hoodie", price: 18, cat: "Shooting shirts", tag: "",
              text: "Short sleeve hooded shooter for warm-ups.", photo: "", asset: "", icon: "tshirt"),
        .init(name: "Long Sleeve T Shirt", price: 15, cat: "Tees", tag: "", text: "Jaguars long sleeve tee.", photo: "", asset: "", icon: "tshirt"),
        .init(name: "Short Sleeve T Shirt", price: 14, cat: "Tees", tag: "", text: "Jaguars short sleeve tee.", photo: "", asset: "", icon: "tshirt"),
        .init(name: "Sleeveless T Shirt", price: 13, cat: "Tees", tag: "", text: "Jaguars sleeveless tee for practice.", photo: "", asset: "", icon: "tshirt"),
    ]
    static func product(_ name: String) -> Product? { products.first { $0.name == name } }
    static func money(_ v: Int) -> String { "$\(v)" }
}

struct ProductImage: View {
    let p: Store.Product
    var body: some View {
        ZStack {
            LinearGradient(colors: [(Store.catColor[p.cat] ?? .jagPink).opacity(0.35), Theme.tile], startPoint: .topLeading, endPoint: .bottomTrailing)
            if !p.photo.isEmpty, let u = URL(string: Store.site + p.photo) {
                AsyncImage(url: u) { phase in
                    if let img = phase.image { img.resizable().scaledToFill() } else { Image(systemName: p.icon).font(.system(size: 34)).foregroundStyle(Color.jagTitle.opacity(0.5)) }
                }
            } else if !p.asset.isEmpty {
                MediaImage(id: p.asset)
            } else {
                Image(systemName: p.icon).font(.system(size: 34, weight: .light)).foregroundStyle((Store.catColor[p.cat] ?? .jagPink)).neon(Store.catColor[p.cat] ?? .jagPink, radius: 8)
            }
        }
        .clipped()
    }
}

struct OrdersView: View {
    @Environment(\.isCompact) private var compact
    @EnvironmentObject var hub: HubStore
    @State private var filter = "Open"
    @State private var newRequest: RequestDraft?
    @State private var deleting: Row?

    private struct RequestDraft: Identifiable {
        let id = UUID()
        let product: Store.Product?
    }

    struct Row: Identifiable { let uid: String; let o: JSON; var id: String { uid + "/" + (o["id"]?.str ?? "") } }

    var allRows: [Row] { hub.list("orders").flatMap { d in d["list"].array.map { Row(uid: d.key, o: $0) } } }
    func isOpen(_ r: Row) -> Bool { !["Delivered", "Cancelled"].contains(r.o["status"]?.str ?? "New") }
    var rows: [Row] {
        allRows.filter { filter == "All" || (filter == "Open" ? isOpen($0) : ($0.o["status"]?.str ?? "New") == filter) }
            .sorted { ($0.o["created"]?.int ?? 0) > ($1.o["created"]?.int ?? 0) }
    }
    func total(_ o: JSON) -> Int { Int(o["price"]?.double ?? 0) * max(1, o["qty"]?.int ?? 1) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                hero
                summary
                requests
                catalog
                howItWorks
            }
            .pagePadding()
            .fitScreenWidth()
        }
        .jagPage("Store & Orders", "Rep the Jaguars")
        .toolbar {
            ToolbarItem { Button { copyOpen() } label: { Label("Copy Open Orders", systemImage: "doc.on.doc") } }
            ToolbarItem { Button { newRequest = RequestDraft(product: nil) } label: { Label("New Request", systemImage: "plus") }.coachOnly() }
        }
        .sheet(item: $newRequest) { draft in OrderRequestEditor(product: draft.product) }
        .confirmationDialog("Delete this order line?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Delete", role: .destructive) { if let r = deleting { remove(r) }; deleting = nil }
        } message: { Text("This can't be undone.") }
    }

    // MARK: Header and totals

    var hero: some View {
        AdaptiveStack(spacing: 22, rowAlignment: .center) {
            HStack(spacing: -26) {
                ForEach(["uniform-black-front.jpg", "sweat-suit-front.jpg", "quarter-zip-front.jpg"], id: \.self) { f in
                    AsyncImage(url: URL(string: Store.site + f)) { $0.image?.resizable().scaledToFill() }
                        .frame(width: 92, height: 116).clipShape(RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.jagPink.opacity(0.5)))
                        .glow(color: .black.opacity(0.5), radius: 8)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Kicker(text: "Official team gear", color: .jagCyan)
                Text("REP THE JAGUARS").font(.jagDisplay(compact ? 24 : 30)).foregroundStyle(Color.jagTitle).neon(.jagPink, radius: 14)
                if !compact {
                    Text("Official Jaguars Academy Elite gear in pink, blue and black. Families send order requests from jaguarshq.com; track and confirm them here.")
                        .font(.jagBody(13.5)).foregroundStyle(Color.jagMute).fixedSize(horizontal: false, vertical: true)
                }
                FlowRow(spacing: 8) {
                    Button { newRequest = RequestDraft(product: nil) } label: { Label("New Request", systemImage: "plus") }.buttonStyle(.jagProminent).coachOnly()
                    Link(destination: URL(string: Store.site)!) { Label("Open Website Store", systemImage: "safari") }
                        .buttonStyle(.jag(.jagBlue, prominent: false))
                    Link(destination: URL(string: Store.fanStore)!) { Label("Fan Store", systemImage: "bag") }
                        .buttonStyle(.jag(.jagGold, prominent: false))
                }
            }
        }
        .pagePadding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [Color.jagPink.opacity(0.16), Color.jagBlue.opacity(0.10), .clear], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 26))
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 26))
        .overlay(RoundedRectangle(cornerRadius: 26).stroke(Theme.wash(0.12)))
    }

    var summary: some View {
        let open = allRows.filter(isOpen)
        let unpaid = open.filter { ["New", "Confirmed"].contains($0.o["status"]?.str ?? "New") }
        let toOrder = open.filter { ($0.o["status"]?.str ?? "New") == "Paid" }
        let pickup = open.filter { ($0.o["status"]?.str ?? "New") == "Ready for pickup" }
        return TileRow(spacing: 12) {
            GlowStat(value: "\(open.count)", label: "Open requests", color: .jagPink).jagCard(padding: 16, radius: 20, accent: .jagPink)
            GlowStat(value: Store.money(open.map { total($0.o) }.reduce(0, +)), label: "Open total", color: .jagGold).jagCard(padding: 16, radius: 20, accent: .jagGold)
            GlowStat(value: "\(unpaid.count)", label: "Waiting on payment", color: .jagBlue).jagCard(padding: 16, radius: 20, accent: .jagBlue)
            GlowStat(value: "\(toOrder.count)", label: "Paid, to order", color: .jagCyan).jagCard(padding: 16, radius: 20, accent: .jagCyan)
            GlowStat(value: "\(pickup.count)", label: "Ready for pickup", color: .jagGreen).jagCard(padding: 16, radius: 20, accent: .jagGreen)
        }
    }

    // MARK: Requests

    var requests: some View {
        let rs = rows
        return HomeSection(title: "Order Requests", icon: "bag.fill", color: .jagPink) {
            Picker("", selection: $filter) { ForEach(["Open", "All"] + Store.statuses, id: \.self) { Text($0) } }
                .labelsHidden().frame(width: 160)
            Button { newRequest = RequestDraft(product: nil) } label: { Label("New Request", systemImage: "plus") }.buttonStyle(.jag(.jagPink, compact: true)).coachOnly()
        } content: {
            if rs.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(filter == "Open" ? "No open order requests." : "No requests match this filter.").font(.jagBody(14, weight: .semibold))
                    Text("Website requests arrive by email at \(Store.email). Add each one with New Request to track sizes, payment and pickup here.")
                        .font(.jagBody(12.5)).foregroundStyle(Color.jagMute)
                }
            } else {
                VStack(spacing: 0) {
                    if !compact { header }
                    ForEach(rs) { r in if compact { compactLine(r) } else { line(r) }; Divider().overlay(Theme.line) }
                }
            }
        }
    }

    var header: some View {
        HStack(spacing: 10) {
            Text("DATE").frame(width: 70, alignment: .leading)
            Text("PLAYER / PARENT").frame(maxWidth: .infinity, alignment: .leading)
            Text("ITEM").frame(maxWidth: .infinity, alignment: .leading)
            Text("TOTAL").frame(width: 56, alignment: .trailing)
            Text("STATUS").frame(width: 160, alignment: .leading)
            Spacer().frame(width: 20)
        }
        .font(.jagKicker(8.5)).tracking(1.2).foregroundStyle(Color.jagMute).padding(.vertical, 8)
    }

    /// iPhone: the same details stacked, because the table's columns don't fit.
    func compactLine(_ r: Row) -> some View {
        let o = r.o
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(o["player"]?.str.isEmpty == false ? o["player"]!.str : "—").font(.jagBody(14.5, weight: .semibold))
                Spacer()
                Text(Store.money(total(o))).font(.jagNumber(17)).foregroundStyle(Color.jagGold)
            }
            Text("\(o["qty"]?.int ?? 1)× \(o["item"]?.str ?? "")").font(.jagBody(13.5))
            if !detail(o).isEmpty { Text(detail(o)).font(.jagBody(12)).foregroundStyle(Color.jagMute) }
            Text([o["parent"]?.str ?? "", o["phone"]?.str ?? "", o["email"]?.str ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.jagBody(12)).foregroundStyle(Color.jagMute).textSelection(.enabled)
            HStack {
                Text(Dates.ms(o["created"]).map { $0.formatted(.dateTime.month(.abbreviated).day()) } ?? "").font(.jagBody(12)).foregroundStyle(Color.jagMute)
                Spacer()
                Picker("Status", selection: Binding(get: { o["status"]?.str ?? "New" }, set: { setStatus(r, $0) })) {
                    ForEach(Store.statuses, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
                Button { deleting = r } label: { Image(systemName: "trash").frame(width: 34, height: 34).contentShape(Rectangle()) }
                    .buttonStyle(.plain).foregroundStyle(Color.jagMute).accessibilityLabel("Delete order").coachOnly()
            }
        }
        .padding(.vertical, 9)
    }

    func line(_ r: Row) -> some View {
        let o = r.o
        return HStack(spacing: 10) {
            Text(Dates.ms(o["created"]).map { $0.formatted(.dateTime.month(.abbreviated).day()) } ?? "").font(.jagBody(12)).foregroundStyle(Color.jagMute)
                .frame(width: 70, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(o["player"]?.str.isEmpty == false ? o["player"]!.str : "—").font(.jagBody(13.5, weight: .semibold))
                Text([o["parent"]?.str ?? "", o["phone"]?.str ?? "", o["email"]?.str ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.jagBody(11.5)).foregroundStyle(Color.jagMute).lineLimit(1).textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(o["qty"]?.int ?? 1)× \(o["item"]?.str ?? "")").font(.jagBody(13.5))
                Text(detail(o)).font(.jagBody(11.5)).foregroundStyle(Color.jagMute).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(Store.money(total(o))).font(.jagNumber(17)).foregroundStyle(Color.jagGold).frame(width: 56, alignment: .trailing)
            Picker("", selection: Binding(get: { o["status"]?.str ?? "New" }, set: { setStatus(r, $0) })) {
                ForEach(Store.statuses, id: \.self) { Text($0).tag($0) }
            }
            .labelsHidden().frame(width: 160)
            Button { deleting = r } label: { Image(systemName: "trash") }.buttonStyle(.plain).foregroundStyle(Color.jagMute).frame(width: 20).coachOnly()
        }
        .padding(.vertical, 9)
    }

    func detail(_ o: JSON) -> String {
        [("Size", o["size"]?.str ?? ""), ("#", o["number"]?.str ?? ""), ("Shoe", o["shoe"]?.str ?? ""), ("Back", o["back"]?.str ?? ""), ("", o["notes"]?.str ?? "")]
            .filter { !$0.1.isEmpty && $0.1 != "Not needed" }.map { $0.0.isEmpty ? $0.1 : "\($0.0) \($0.1)" }.joined(separator: " · ")
    }

    func setStatus(_ r: Row, _ s: String) {
        hub.update("orders/" + r.uid) { d in
            d["list"] = .array((d["list"]?.array ?? []).map { o in
                var o = o; if o["id"]?.str == r.o["id"]?.str { o["status"] = .string(s) }; return o
            })
        }
    }

    func remove(_ r: Row) {
        let rest = (hub.doc("orders/" + r.uid)?["list"].array ?? []).filter { $0["id"]?.str != r.o["id"]?.str }
        if rest.isEmpty { hub.delete("orders/" + r.uid) } else { hub.update("orders/" + r.uid) { $0["list"] = .array(rest) } }
    }

    func copyOpen() {
        let open = allRows.filter(isOpen).map(\.o)
        let text = open.map { o in
            ["\(o["qty"]?.int ?? 1)× \(o["item"]?.str ?? "") (\(Store.money(total(o))))", "Player: \(o["player"]?.str ?? "")",
             "Parent: \(o["parent"]?.str ?? "") \(o["phone"]?.str ?? "") \(o["email"]?.str ?? "")", detail(o), "Status: \(o["status"]?.str ?? "New")"]
                .filter { !$0.isEmpty }.joined(separator: "\n")
        }.joined(separator: "\n\n----\n\n")
        Platform.copy(text.isEmpty ? "No open orders" : text)
    }

    // MARK: Catalog

    var catalog: some View {
        HomeSection(title: "Team Gear", icon: "tshirt.fill", color: .jagGold) {
            Text("\(Store.products.count) items · same lineup and prices as jaguarshq.com").font(.jagBody(12)).foregroundStyle(Color.jagMute)
        } content: {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: (compact ? 150 : 210)), spacing: 14)], spacing: 14) {
                ForEach(Store.products) { p in productCard(p) }
            }
            Text("Model photos are AI-generated previews made from the team's designs, so real gear may look slightly different.")
                .font(.jagBody(11)).foregroundStyle(Color.jagMute)
        }
    }

    func productCard(_ p: Store.Product) -> some View {
        let c = Store.catColor[p.cat] ?? .jagPink
        let requested = allRows.filter { isOpen($0) && $0.o["item"]?.str == p.name }.map { $0.o["qty"]?.int ?? 1 }.reduce(0, +)
        return VStack(alignment: .leading, spacing: 8) {
            ProductImage(p: p).frame(height: 150).frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(alignment: .topLeading) { if !p.tag.isEmpty { Tag(text: p.tag, color: c).padding(8).background(Theme.labelBacking(0.35), in: Capsule()).padding(6) } }
            HStack(alignment: .firstTextBaseline) {
                Text(p.name).font(.jagBody(14, weight: .bold)).lineLimit(2)
                Spacer()
                Text(Store.money(p.price)).font(.jagNumber(22)).foregroundStyle(Color.jagGold)
            }
            Text(p.cat.uppercased()).font(.jagKicker(8.5)).tracking(1.2).foregroundStyle(c)
            Text(p.text).font(.jagBody(12)).foregroundStyle(Color.jagMute).lineLimit(3).fixedSize(horizontal: false, vertical: true)
            if requested > 0 { Tag(text: "\(requested) requested", color: .jagPink) }
            Button {
                newRequest = RequestDraft(product: p)
            } label: {
                Label("Request", systemImage: "cart.badge.plus")
            }
            .buttonStyle(.jag(c, prominent: false, compact: true))
            .accessibilityLabel("Request \(p.name)")
            .coachOnly()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.line).allowsHitTesting(false))
    }

    // MARK: How ordering works

    var howItWorks: some View {
        let steps: [(String, Color)] = [
            ("Families build an order on jaguarshq.com and send it. It opens an email to Coach Steve with everything filled in.", .jagPink),
            ("Coach Steve confirms sizes and the total. Then they pay with Cash App or Venmo.", .jagBlue),
            ("Gear is ordered in team batches, so allow a few weeks.", .jagGreen),
            ("Pick up at practice at Truman High School or Co-op City.", .jagGold),
        ]
        return AdaptiveStack(spacing: 14) {
            HomeSection(title: "How Ordering Works", icon: "list.number", color: .jagBlue) { EmptyView() } content: {
                ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                    HStack(alignment: .top, spacing: 12) {
                        Text("\(i + 1)").font(.jagDisplay(16)).foregroundStyle(s.1).neon(s.1, radius: 6).frame(width: 22)
                        Text(s.0).font(.jagBody(13)).foregroundStyle(Color.jagInk.opacity(0.9)).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            HomeSection(title: "Payment & Contact", icon: "creditcard.fill", color: .jagGreen) { EmptyView() } content: {
                Text("Families pay after Coach Steve confirms sizes and the total, with the player's name and \"gear\" in the note.")
                    .font(.jagBody(12.5)).foregroundStyle(Color.jagMute).fixedSize(horizontal: false, vertical: true)
                payRow("$", "Cash App", Store.cashTag, Store.cashURL, Color(light: 0x0B7A2A, dark: 0x00D632))
                payRow("V", "Venmo", Store.venmo, Store.venmoURL, Color(light: 0x0062BD, dark: 0x008CFF))
                payRow("@", "Order email", Store.email, "mailto:" + Store.email, .jagPink)
                payRow("★", "Fan store", "Prep Sportswear", Store.fanStore, .jagGold)
            }
        }
    }

    func payRow(_ icon: String, _ name: String, _ handle: String, _ url: String, _ c: Color) -> some View {
        HStack(spacing: 12) {
            Text(icon).font(.system(size: 18, weight: .heavy)).foregroundStyle(.white)
                .frame(width: 38, height: 38).background(c, in: RoundedRectangle(cornerRadius: 11)).glow(color: c.opacity(0.6), radius: 8)
            VStack(alignment: .leading, spacing: 1) {
                Text(name.uppercased()).font(.jagKicker(8.5)).tracking(1.2).foregroundStyle(c)
                Text(handle).font(.jagBody(14, weight: .bold)).textSelection(.enabled)
            }
            Spacer()
            if let u = URL(string: url) { Link(destination: u) { Image(systemName: "arrow.up.right.square") }.foregroundStyle(Color.jagMute) }
        }
    }
}

/// New order request: the same fields as the website's "My order request" form, with a cart of items.
struct OrderRequestEditor: View {
    @EnvironmentObject var hub: HubStore
    @Environment(\.dismiss) var dismiss
    struct Item: Identifiable { let id = IDs.record(); var name = "Reversible Uniform"; var size = "M"; var qty = 1; var number = "" }
    @State private var items: [Item]
    @State private var parent = ""
    @State private var player = ""
    @State private var phone = ""
    @State private var email = ""
    @State private var notes = ""
    @State private var status = "New"

    init(product: Store.Product? = nil) {
        var item = Item()
        if let product { item.name = product.name }
        _items = State(initialValue: [item])
    }

    var total: Int { items.map { (Store.product($0.name)?.price ?? 0) * $0.qty }.reduce(0, +) }
    var canSave: Bool { !items.isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            Text("NEW ORDER REQUEST").font(.jagDisplay(18)).neon(.jagPink, radius: 8).padding(.top, 20)
            Form {
                Group {
                    SwiftUI.Section("Items") {
                        ForEach($items) { $item in
                            #if os(iOS)
                            VStack(alignment: .leading, spacing: 8) {
                                productPicker($item.name)
                                HStack { itemOptions($item) }
                            }
                            #else
                            HStack {
                                productPicker($item.name)
                                itemOptions($item)
                            }
                            #endif
                        }
                        HStack {
                            Button { items.append(Item()) } label: { Label("Add Item", systemImage: "plus") }.buttonStyle(.jag(.jagBlue, prominent: false, compact: true))
                            Spacer()
                            Text("Total \(Store.money(total))").font(.jagNumber(20)).foregroundStyle(Color.jagGold)
                        }
                    }
                    SwiftUI.Section("Family") {
                        TextField("Parent name (optional)", text: $parent)
                        Picker("Player", selection: $player) {
                            Text("Choose…").tag("")
                            ForEach(hub.players.filter { $0["active"].bool }) { Text($0["name"].str).tag($0["name"].str) }
                        }
                        TextField("Phone (optional)", text: $phone)
                        TextField("Email (optional)", text: $email)
                        TextField("Notes (name on the back, shoe size, pickup)", text: $notes, axis: .vertical).lineLimit(2...4)
                        Picker("Status", selection: $status) { ForEach(Store.statuses, id: \.self) { Text($0) } }
                    }
                }
                .jagFormRows()
            }
            .formStyle(.grouped).scrollContentBackground(.hidden).font(.jagBody(13.5))
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(.jag)
                Button("Save Request") { save(); dismiss() }.keyboardShortcut(.defaultAction).buttonStyle(.jagProminent)
                    .disabled(!canSave).opacity(canSave ? 1 : 0.45)
            }
            .padding(16)
        }
        #if os(macOS)
        .frame(width: 640, height: 600)
        #endif
        .background(JagBackground())
    }

    private func productPicker(_ product: Binding<String>) -> some View {
        Picker("Product", selection: product) {
            ForEach(Store.products) { item in
                Text("\(item.name) · $\(item.price)").tag(item.name)
            }
        }
        .labelsHidden()
    }

    @ViewBuilder
    private func itemOptions(_ item: Binding<Item>) -> some View {
        Picker("Size", selection: item.size) {
            ForEach(Store.sizes, id: \.self) { Text($0).tag($0) }
        }
        .labelsHidden().frame(width: 72)
        Stepper("×\(item.wrappedValue.qty)", value: item.qty, in: 1...20).frame(width: 82)
        if item.wrappedValue.name == "Reversible Uniform" {
            TextField("#", text: item.number).frame(width: 40)
        }
        let id = item.wrappedValue.id
        Button { items.removeAll { $0.id == id } } label: {
            Image(systemName: "minus.circle")
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.jagMute)
        .accessibilityLabel("Remove item")
        .disabled(items.count == 1)
    }

    func save() {
        let now = Int(Date().timeIntervalSince1970 * 1000)
        let list: [JSON] = items.map { it in
            .object(["id": .string(it.id), "item": .string(it.name), "price": .n(Store.product(it.name)?.price ?? 0), "qty": .n(it.qty),
                     "size": .string(it.size), "number": .string(it.number), "player": .string(player), "parent": .string(parent),
                     "phone": .string(phone), "email": .string(email), "notes": .string(notes), "status": .string(status), "created": .n(now)])
        }
        _ = hub.add("orders", ["list": .array(list)])
    }
}
