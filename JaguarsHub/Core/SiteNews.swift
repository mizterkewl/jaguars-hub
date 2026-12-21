import Foundation

/// News from the jaguarshq.com website and the team Instagram (@thejaeinc), posted once by the coach's app,
/// plus one-time stat updates. Each is applied a single time: if the coach deletes a post later it stays deleted.
extension HubStore {
    struct SiteNews {
        let key, date, cat, title, body, link: String
        let photos: [String]     // bundled .jpg resource names; uploaded as "site_<name>"
        var pinned = false
        var collection = "news"   // or "announcements"
    }

    static let siteNews: [SiteNews] = [
        SiteNews(key: "site_postgrad_20261213", date: "2026-12-13", cat: "Tournament",
                 title: "One Last Summer Together as Jaguars",
                 body: "The new Jaguars Post-Grad team gives our alumni ages 18–20 in a post-grad or gap year one last chance to suit up together in front of college coaches. Starting in June 2027, we plan to compete at college elite camps across the Northeast. Coaches will get to see how our players defend, share the ball and make each other better. Interested in a roster spot? Let us know now.",
                 link: "https://jaguarshq.com/", photos: ["news-post-grad"], pinned: true),
        SiteNews(key: "ig_sponsors_20261215", date: "2026-12-15", cat: "Shout-out",
                 title: "Two new Jaguars sponsored athletes",
                 body: "Mickael Akomea and Nathanael Asefa are our newest sponsored athletes. Each picked up a new pair of Jordans just in time for Christmas.",
                 link: "https://www.instagram.com/p/Dg_aFfQoqdk/", photos: ["news-sponsor-akomea", "news-sponsor-asefa"]),
        SiteNews(key: "ig_goodsports_20261206", date: "2026-12-06", cat: "Jaguars",
                 title: "Five years of Jaguars and GoodSports",
                 body: "For more than five years, our partnership with GoodSports has helped New York City student athletes and their families with the cost of sneakers and gear. The job is far from over, and we'll keep helping the student athletes of the future.",
                 link: "https://www.instagram.com/p/DgnoXhAIbAC/", photos: ["news-goodsports"]),
        SiteNews(key: "ig_quartson_20261201", date: "2026-12-01", cat: "Shout-out",
                 title: "Mark Quartson, sponsored athlete",
                 body: "Another day, another shoe giveaway to a long-time Jaguar. Mark Quartson picked up a new pair of New Balance as a Jaguars sponsored athlete.",
                 link: "https://www.instagram.com/p/DgbgIDnIyiw/", photos: ["news-quartson"]),
        SiteNews(key: "ig_castillo_20261130", date: "2026-11-30", cat: "Shout-out",
                 title: "Yasses Castillo earns a 3.9 GPA",
                 body: "Our sponsored athlete Yasses Castillo of Truman High School finished the marking period with a 3.9 GPA and earned a new pair of Lukas. Keep up the great work.",
                 link: "https://www.instagram.com/p/DgYkRg3IvVS/", photos: ["news-castillo"]),
        SiteNews(key: "ig_reportcards_20261127", date: "2026-11-27", cat: "Jaguars",
                 title: "First marking period: 84.85 team average",
                 body: "At the close of the first marking period our players average 84.85. For their hard work in school, student athletes were gifted Tatums and Lukas courtesy of our sponsor GoodSports. We have more work ahead to get above the standard.",
                 link: "https://www.instagram.com/p/DgRQe8ioLQ4/", photos: ["news-marking-period", "news-goodsports-gifts"]),
        SiteNews(key: "csee_manuel_20261214", date: "2026-12-14", cat: "Shout-out",
                 title: "Manuel Akomea leads CSEE past FASNY",
                 body: "Manuel Akomea led the CSEE Owls in scoring with 12 points as they beat FASNY 52–36 at home on Dec 14 to open league play. He added 3 assists, a steal and a block. The win improves the Owls to 5–1 on the season. Photos: CSEE Owls Athletics (@csee_owls_athletics).",
                 link: "https://www.instagram.com/p/Dg8mkgfKkuy/", photos: ["news-csee-fasny-game", "news-csee-fasny-gameday"],
                 collection: "announcements"),
    ]

    func postSiteNews() async {
        guard role.isCoach else { return }
        let defaults = UserDefaults.standard
        for n in Self.siteNews {
            let marker = "siteNews.posted." + n.key, path = n.collection + "/" + n.key
            if defaults.bool(forKey: marker) { continue }
            if docs[path] != nil { defaults.set(true, forKey: marker); continue }
            var ids: [JSON] = []
            for name in n.photos {
                guard let url = Bundle.main.url(forResource: name, withExtension: "jpg"),
                      let data = try? Data(contentsOf: url),
                      let id = try? await MediaStore.shared.put("site_" + name.replacingOccurrences(of: "-", with: "_"), data, type: "image/jpeg")
                else { break }
                ids.append(.string(id))
            }
            guard ids.count == n.photos.count else { continue }   // try again next sync
            if n.collection == "announcements" {
                save(path, ["title": .string(n.title), "body": .string(n.body), "priority": "normal", "pinned": .bool(n.pinned),
                            "date": .string(n.date), "expires": "", "link": .string(n.link), "pid": "manuel-akomea",
                            "photo": ids.first ?? "", "photos": .array(ids), "created": .now])
                defaults.set(true, forKey: marker)
                continue
            }
            save(path, ["title": .string(n.title), "cat": .string(n.cat), "date": .string(n.date), "body": .string(n.body),
                        "link": .string(n.link), "photo": ids.first ?? "", "photos": .array(ids), "pid": "",
                        "pinned": .bool(n.pinned), "expires": "", "created": .now])
            defaults.set(true, forKey: marker)
        }
        applyStatUpdates()
        fixKwasiLeagueNote()
        addSponsorGallery()
    }

    /// Kwasi's stats note named the wrong league (CSSA). Vertex plays in the CPSAL. Applied once, and only if the old note is still there.
    private func fixKwasiLeagueNote() {
        let marker = "noteFix.applied.kwasi_cpsal_20261219"
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: marker) { return }
        guard let kwasi = players.first(where: { $0["name"].str.localizedCaseInsensitiveContains("Kwasi") }) else { return }
        let path = "hsstats/" + kwasi.key
        guard let rec = docs[path] else { defaults.set(true, forKey: marker); return }
        let msg = rec["msg"]?.str ?? ""
        if msg.contains("CSSA"), !msg.contains("CPSAL") {   // the corrected note names both leagues
            update(path) { d in
                d["msg"] = .string("No stats found. Vertex plays in the CPSAL, not the CSSA or PSAL. School phone 718-831-7877.")
            }
        }
        defaults.set(true, forKey: marker)
    }

    /// Sponsored-athlete photos (already uploaded with the news posts) added to the Gallery, once.
    private func addSponsorGallery() {
        let photos: [(key: String, asset: String, pid: String, date: String, caption: String)] = [
            ("sponsor_akomea_20261215", "site_news_sponsor_akomea", "mickael-akomea", "2026-12-15", "Sponsored athlete Mickael Akomea with his new Jordans"),
            ("sponsor_asefa_20261215", "site_news_sponsor_asefa", "nathanael-asefa", "2026-12-15", "Sponsored athlete Nathanael Asefa with his new Jordans"),
            ("sponsor_quartson_20261201", "site_news_quartson", "", "2026-12-01", "Sponsored athlete Mark Quartson with his new New Balance"),
            ("sponsor_castillo_20261130", "site_news_castillo", "", "2026-11-30", "Sponsored athlete Yasses Castillo, 3.9 GPA, with his new Lukas"),
        ]
        let defaults = UserDefaults.standard
        for ph in photos {
            let marker = "sponsorGallery.added." + ph.key, path = "gallery/" + ph.key
            if defaults.bool(forKey: marker) { continue }
            if docs[path] == nil {
                save(path, ["kind": "image", "asset": .string(ph.asset), "caption": .string(ph.caption), "ctx": "Jaguars",
                            "pid": .string(ph.pid), "date": .string(ph.date), "sponsored": true, "created": .now])
            }
            defaults.set(true, forKey: marker)
        }
    }

    /// High school games reported to the coach, added once to the player's season line and game log.
    private func applyStatUpdates() {
        struct Game { let key, pid, season, team, date, opp: String; let line: [String: Int] }
        let games = [
            Game(key: "manuel_20261214", pid: "manuel-akomea", season: "2026-27", team: "CSEE Varsity",
                 date: "2026-12-14", opp: "FASNY", line: ["pts": 12, "ast": 3, "stl": 1, "blk": 1]),
        ]
        let defaults = UserDefaults.standard
        for g in games {
            let marker = "statUpdate.applied." + g.key, path = "hsstats/" + g.pid
            if defaults.bool(forKey: marker) { continue }
            update(path) { d in
                var seasons = d["seasons"]?.object ?? [:]
                var s = seasons[g.season]?.object ?? [:]
                var log = s["games"]?.array ?? []
                if !log.contains(where: { $0["date"]?.str == g.date }) {
                    var entry: [String: JSON] = ["date": .string(g.date), "opp": .string(g.opp), "src": "coach"]
                    for (k, v) in g.line { entry[k] = .n(v); s[k] = .n((s[k]?.int ?? 0) + v) }
                    log.append(.object(entry))
                    s["gp"] = .n((s["gp"]?.int ?? 0) + 1)
                    if (s["team"]?.str ?? "").isEmpty { s["team"] = .string(g.team) }
                    if (s["src"]?.str ?? "").isEmpty { s["src"] = "coach" }
                    s["games"] = .array(log)
                    s["updated"] = .n(Int(Date().timeIntervalSince1970 * 1000))
                    seasons[g.season] = .object(s)
                    d["seasons"] = .object(seasons)
                    d["msg"] = .string("Season line counts only games with reported stats. CSEE has no public box scores.")
                }
            }
            defaults.set(true, forKey: marker)
        }
    }
}
