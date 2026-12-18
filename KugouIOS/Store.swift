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
