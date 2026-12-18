import Foundation

/// 本地状态：接口地址、登录态、收藏、听歌偏好。都落 UserDefaults。
final class Store: ObservableObject {
    static let shared = Store()

    private let d = UserDefaults.standard

    @Published var baseUrl: String {
        didSet { d.set(baseUrl, forKey: "baseUrl") }
    }
    @Published var cookie: String {
        didSet { d.set(cookie, forKey: "cookie") }
    }
    @Published var userId: String {
        didSet { d.set(userId, forKey: "userId") }
    }
    @Published var nickname: String {
        didSet { d.set(nickname, forKey: "nickname") }
    }
    @Published var avatar: String {
        didSet { d.set(avatar, forKey: "avatar") }
    }
    @Published var quality: String {
        didSet { d.set(quality, forKey: "quality") }
    }
    @Published var favHashes: [String] {
        didSet { d.set(favHashes, forKey: "favHashes") }
    }
    @Published var searchHistory: [String] {
        didSet { d.set(searchHistory, forKey: "searchHistory") }
    }

    @Published var recent: [Song] {
        didSet { d.set(Store.encodeSongs(recent), forKey: "recentSongs") }
    }

    /// 已下载的歌（本地音乐），文件在沙盒 Documents/Downloads
    @Published var downloads: [Song] {
        didSet { d.set(Store.encodeSongs(downloads), forKey: "downloadSongs") }
    }

    var loggedIn: Bool { !cookie.isEmpty && !userId.isEmpty }

    private init() {
        baseUrl = d.string(forKey: "baseUrl") ?? "https://kgg.cunc.top"
        cookie = d.string(forKey: "cookie") ?? ""
        userId = d.string(forKey: "userId") ?? ""
        nickname = d.string(forKey: "nickname") ?? ""
        avatar = d.string(forKey: "avatar") ?? ""
        quality = d.string(forKey: "quality") ?? "auto"
        favHashes = d.stringArray(forKey: "favHashes") ?? []
        searchHistory = d.stringArray(forKey: "searchHistory") ?? []
        recent = Store.decodeSongs(d.string(forKey: "recentSongs") ?? "")
        downloads = Store.decodeSongs(d.string(forKey: "downloadSongs") ?? "")
            .filter { s in
                guard let f = s.localFile else { return false }
                return FileManager.default.fileExists(atPath: f)
            }
    }

    private static func encodeSongs(_ list: [Song]) -> String {
        guard let data = try? JSONEncoder().encode(list) else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }

    private static func decodeSongs(_ s: String) -> [Song] {
        guard let data = s.data(using: .utf8),
              let list = try? JSONDecoder().decode([Song].self, from: data) else { return [] }
        return list
    }

    /// 播放时记一笔，最多留 50 首
    func addRecent(_ s: Song) {
        var list = recent.filter { $0.hash != s.hash }
        list.insert(s, at: 0)
        recent = Array(list.prefix(50))
    }

    func clearRecent() { recent = [] }

    func addDownload(_ s: Song) {
        var list = downloads.filter { $0.hash != s.hash }
        list.insert(s, at: 0)
        downloads = list
    }

    func removeDownload(_ hash: String) {
        if let f = downloads.first(where: { $0.hash == hash })?.localFile {
            try? FileManager.default.removeItem(atPath: f)
        }
        downloads = downloads.filter { $0.hash != hash }
    }

    func isFav(_ hash: String) -> Bool { favHashes.contains(hash) }

    func toggleFav(_ hash: String) {
        if let i = favHashes.firstIndex(of: hash) {
            favHashes.remove(at: i)
        } else {
            favHashes.append(hash)
        }
    }

    func logout() {
        cookie = ""
        userId = ""
        nickname = ""
        avatar = ""
    }

    func pushHistory(_ kw: String) {
        let q = kw.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        var list = searchHistory.filter { $0 != q }
        list.insert(q, at: 0)
        searchHistory = Array(list.prefix(12))
    }

    func clearHistory() { searchHistory = [] }
}
