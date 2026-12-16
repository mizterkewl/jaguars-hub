import Foundation

/// News bulletins copied from the jaguarshq.com website, posted once by the coach's app.
/// Each is added a single time: if the coach deletes it later it stays deleted.
extension HubStore {
    struct SiteNews {
        let key, date, cat, title, body, link, photoResource, photoID: String
    }

    static let siteNews: [SiteNews] = [
        SiteNews(key: "site_postgrad_20261213", date: "2026-12-13", cat: "Tournament",
                 title: "One Last Summer Together as Jaguars",
                 body: "The new Jaguars Post-Grad team gives our alumni ages 18–20 in a post-grad or gap year one last chance to suit up together in front of college coaches. Starting in June 2027, we plan to compete at college elite camps across the Northeast. Coaches will get to see how our players defend, share the ball and make each other better. Interested in a roster spot? Let us know now.",
                 link: "https://jaguarshq.com/", photoResource: "news-post-grad", photoID: "site_news_postgrad_2026"),
    ]

    func postSiteNews() async {
        guard role.isCoach else { return }
        let defaults = UserDefaults.standard
        for n in Self.siteNews {
            let marker = "siteNews.posted." + n.key, path = "news/" + n.key
            if defaults.bool(forKey: marker) { continue }
            if docs[path] != nil { defaults.set(true, forKey: marker); continue }
            guard let url = Bundle.main.url(forResource: n.photoResource, withExtension: "jpg"),
                  let data = try? Data(contentsOf: url),
                  (try? await MediaStore.shared.put(n.photoID, data, type: "image/jpeg")) != nil else { continue }
            save(path, ["title": .string(n.title), "cat": .string(n.cat), "date": .string(n.date), "body": .string(n.body),
                        "link": .string(n.link), "photo": .string(n.photoID), "pid": "", "pinned": true,
                        "expires": "", "created": .now])
            defaults.set(true, forKey: marker)
        }
    }
}
