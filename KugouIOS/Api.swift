import Foundation

// MARK: - 数据模型

struct Song: Identifiable, Equatable {
    var hash: String
    var name: String
    var singer: String
    var album: String
    var duration: Int
    var cover: String
    var albumAudioId: String
    var albumId: String
    var id: String { hash }
}

struct Tile: Identifiable {
    var id: String
    var name: String
    var cover: String
    var sub: String
    var kind: Int // 1 歌单, 2 榜单, 3 歌手
    var extra: String = ""
}

struct TagName: Identifiable {
    var id: String
    var name: String
}

struct PlInfo {
    var name: String = ""
    var cover: String = ""
    var user: String = ""
    var userPic: String = ""
    var intro: String = ""
    var count: Int = 0
    var collects: Int = 0
    var created: String = ""
    var tags: [TagName] = []
}

struct PlPage {
    var info: PlInfo?
    var songs: [Song] = []
    var total: Int = 0
}

struct UserInfo {
    var uid: String = ""
    var name: String = ""
    var pic: String = ""
    var follows: Int = 0
    var fans: Int = 0
}

// MARK: - JSON 取值（对应安卓端 J.*）

typealias JO = [String: Any]

func sval(_ o: JO?, _ keys: String...) -> String {
    guard let o = o else { return "" }
    for k in keys {
        guard let v = o[k], !(v is NSNull) else { continue }
        if let s = v as? String, !s.isEmpty, s != "0" { return s }
        if let n = v as? NSNumber { let s = n.stringValue; if s != "0" { return s } }
    }
    return ""
}

func ival(_ o: JO?, _ keys: String...) -> Int {
    guard let o = o else { return 0 }
    for k in keys {
        guard let v = o[k], !(v is NSNull) else { continue }
        if let n = v as? NSNumber { return n.intValue }
        if let s = v as? String, let n = Int(s) { return n }
    }
    return 0
}

func oval(_ o: JO?, _ key: String) -> JO? {
    guard let v = o?[key], let d = v as? JO else { return nil }
    return d
}

func jarr(_ o: JO?, _ key: String) -> [Any]? {
    return o?[key] as? [Any]
}

func jobjs(_ o: JO?, _ key: String) -> [JO] {
    guard let a = jarr(o, key) else { return [] }
    return a.compactMap { $0 as? JO }
}

func coverURL(_ raw: String, size: String = "480") -> String {
    if raw.isEmpty { return "" }
    var u = raw.replacingOccurrences(of: "{size}", with: size)
    if u.hasPrefix("http://") && !u.contains("192.168.") {
        u = "https://" + u.dropFirst(7)
    }
    return u
}

func cleanName(_ raw: String, _ singer: String) -> String {
    var n = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    let low = n.lowercased()
    for ext in [".mp3", ".flac", ".m4a"] where low.hasSuffix(ext) {
        if let dot = n.lastIndex(of: ".") { n = String(n[n.startIndex..<dot]) }
    }
    if !singer.isEmpty, n.contains("-") {
        let parts = n.components(separatedBy: " - ")
        if parts.count == 2 {
            let norm: (String) -> String = { $0.replacingOccurrences(of: "、", with: "/")
                .replacingOccurrences(of: "，", with: "/")
                .replacingOccurrences(of: ",", with: "/")
                .replacingOccurrences(of: " ", with: "").lowercased() }
            if norm(parts[0]) == norm(singer) { n = parts[1] }
            else if norm(parts[1]) == norm(singer) { n = parts[0] }
        }
    }
    return n
}

func secOf(_ v: Int) -> Int {
    if v <= 0 { return 0 }
    if v >= 10_000 { return Int((Double(v) / 1000.0).rounded()) }
    return v
}

// MARK: - 接口

final class Api {
    static let shared = Api()
    private let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 15
        c.httpAdditionalHeaders = ["User-Agent": "kugou-ios/0.1"]
        return URLSession(configuration: c)
    }()

    private var base: String { Store.shared.baseUrl }
    private var cookie: String { Store.shared.cookie }

    func get(_ path: String, _ params: [String: String] = [:], _ cb: @escaping (JO?) -> Void) {
        guard var comp = URLComponents(string: base + path) else {
            cb(nil)
            return
        }
        comp.queryItems = params.filter { !$0.value.isEmpty }.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = comp.url else {
            cb(nil)
            return
        }
        var req = URLRequest(url: url)
        if !cookie.isEmpty { req.setValue(cookie, forHTTPHeaderField: "Authorization") }
        session.dataTask(with: req) { data, resp, _ in
            if let http = resp as? HTTPURLResponse {
                let lines = http.allHeaderFields.compactMap { k, v -> String? in
                    let key = "\(k)".lowercased()
                    guard key == "set-cookie", let s = v as? String else { return nil }
                    return s
                }
                if !lines.isEmpty { self.mergeCookies(lines) }
            }
            var obj: JO?
            if let data = data, let o = try? JSONSerialization.jsonObject(with: data) as? JO {
                obj = o
            }
            DispatchQueue.main.async { cb(obj) }
        }.resume()
    }

    private func mergeCookies(_ lines: [String]) {
        var map: [String: String] = [:]
        var order: [String] = []
        for part in cookie.split(separator: ";") {
            let seg = part.trimmingCharacters(in: .whitespaces)
            guard let i = seg.firstIndex(of: "=") else { continue }
            let k = String(seg[seg.startIndex..<i])
            map[k] = String(seg[seg.index(after: i)...])
            order.append(k)
        }
        for line in lines {
            // 一条 Set-Cookie 里可能塞了多个 cookie，按逗号粗切
            for chunk in line.components(separatedBy: ", ") {
                let first = chunk.split(separator: ";").first.map(String.init) ?? ""
                guard let i = first.firstIndex(of: "=") else { continue }
                let k = String(first[first.startIndex..<i]).trimmingCharacters(in: .whitespaces)
                if k.isEmpty { continue }
                if map[k] == nil { order.append(k) }
                map[k] = String(first[first.index(after: i)...])
            }
        }
        let built = order.compactMap { k in map[k].map { "\(k)=\($0)" } }.joined(separator: ";")
        guard built != cookie, !built.isEmpty else { return }
        Store.shared.cookie = built
    }

    // MARK: 登录

    func login(token: String, userid: String, _ cb: @escaping (Bool, String) -> Void) {
        Store.shared.cookie = ""
        get("/login/token", ["token": token, "userid": userid]) { o in
            guard let o = o, let data = oval(o, "data") else {
                cb(false, "登录失败，检查 token 与 userid")
                return
            }
            let uid = sval(data, "userid")
            Store.shared.userId = uid.isEmpty ? userid : uid
            self.userDetail(uid: Store.shared.userId) { u in
                if let u = u {
                    Store.shared.nickname = u.name
                    Store.shared.avatar = u.pic
                }
                cb(true, "")
            }
        }
    }

    func userDetail(uid: String, _ cb: @escaping (UserInfo?) -> Void) {
        get("/user/detail", ["userid": uid]) { o in
            guard let o = o, let d = oval(o, "data") else {
                cb(nil)
                return
            }
            var info = UserInfo()
            info.uid = sval(d, "userid")
            info.name = sval(d, "nickname", "username")
            info.pic = coverURL(sval(d, "pic", "user_pic"), size: "240")
            info.follows = ival(d, "follow_count", "follows")
            info.fans = ival(d, "fans_count", "fans")
            cb(info)
        }
    }

    // MARK: 歌单 / 榜单

    func playlists(page: Int = 1, _ cb: @escaping ([Tile]) -> Void) {
        get("/top/playlist", ["tagid": "0", "page": "\(page)", "pagesize": "24"]) { o in
            let list = jobjs(oval(o, "data"), "special_list").isEmpty
                ? jobjs(o, "special_list") : jobjs(oval(o, "data"), "special_list")
            cb(list.compactMap { p -> Tile? in
                let id = sval(p, "global_collection_id", "specialid")
                if id.isEmpty { return nil }
                let n = max(ival(p, "percount"), ival(p, "songcount"))
                return Tile(
                    id: id,
                    name: sval(p, "specialname", "special_name"),
                    cover: coverURL(sval(p, "imgurl", "flexible_cover", "pic")),
                    sub: n > 0 ? "\(n) 首" : "精选歌单",
                    kind: 1
                )
            })
        }
    }

    func ranks(_ cb: @escaping ([Tile]) -> Void) {
        get("/rank/list") { o in
            cb(jobjs(oval(o, "data"), "info").compactMap { it in
                let id = sval(it, "rankid")
                if id.isEmpty { return nil }
                let plays = ival(it, "play_times")
                let freq = ival(it, "update_frequency_type")
                var sub = ""
                if plays > 0 { sub = "播放 " + numText(plays) }
                if freq == 1 { sub += sub.isEmpty ? "实时" : " · 实时" }
                if sub.isEmpty { sub = "榜单" }
                return Tile(
                    id: id,
                    name: sval(it, "rankname"),
                    cover: coverURL(sval(it, "album_img_9", "img_9", "imgurl")),
                    sub: sub,
                    kind: 2,
                    extra: sval(it, "rank_cid")
                )
            })
        }
    }

    func rankSongs(rankid: String, cid: String, page: Int = 1, _ cb: @escaping ([Song]) -> Void) {
        get("/rank/audio", ["rankid": rankid, "rank_cid": cid, "page": "\(page)", "pagesize": "100"]) { o in
            cb(self.songList(jobjs(oval(o, "data"), "songlist")) { self.mapRank($0) })
        }
    }

    func playlistPage(id: String, page: Int = 1, size: Int = 60, _ cb: @escaping (PlPage) -> Void) {
        get("/playlist/track/all", ["id": id, "page": "\(page)", "pagesize": "\(size)"]) { o in
            let data = oval(o, "data")
            var out = PlPage()
            if let li = oval(data, "list_info") {
                var info = PlInfo()
                info.name = sval(li, "name", "specialname")
                info.cover = coverURL(sval(li, "pic", "imgurl"))
                info.user = sval(li, "list_create_username", "nickname")
                info.userPic = coverURL(sval(li, "create_user_pic"), size: "120")
                info.intro = sval(li, "intro")
                info.count = ival(li, "count")
                info.collects = ival(li, "collect_total")
                info.created = sval(li, "publish_date")
                if info.created.isEmpty {
                    let ts = ival(li, "create_time")
                    if ts > 0 {
                        let f = DateFormatter()
                        f.dateFormat = "yyyy-MM-dd"
                        info.created = f.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
                    }
                }
                info.tags = jobjs(li, "musiclib_tags").compactMap { t in
                    let tid = sval(t, "tag_id"), tn = sval(t, "tag_name")
                    return (tid.isEmpty || tn.isEmpty) ? nil : TagName(id: tid, name: tn)
                }
                out.info = info
            }
            out.songs = self.songList(jobjs(data, "songs")) { self.mapPlaylist($0) }
            out.total = ival(data, "count")
            cb(out)
        }
    }

    func myPlaylists(_ cb: @escaping ([Tile]) -> Void) {
        get("/user/playlist", ["page": "1", "pagesize": "50"]) { o in
            let list = jobjs(oval(o, "data"), "info")
            cb(list.compactMap { p in
                let id = sval(p, "global_collection_id", "specialid", "listid")
                if id.isEmpty { return nil }
                let n = ival(p, "song_count", "count")
                return Tile(
                    id: id,
                    name: sval(p, "specialname", "name"),
                    cover: coverURL(sval(p, "imgurl", "flexible_cover", "pic")),
                    sub: n > 0 ? "\(n) 首" : "歌单",
                    kind: 1
                )
            })
        }
    }

    // MARK: 搜索

    func searchSongs(_ kw: String, _ cb: @escaping ([Song]) -> Void) {
        get("/search", ["keywords": kw, "type": "song", "page": "1", "pagesize": "40"]) { o in
            cb(self.songList(jobjs(oval(o, "data"), "lists")) { self.mapSearch($0) })
        }
    }

    func searchPlaylists(_ kw: String, _ cb: @escaping ([Tile]) -> Void) {
        get("/search", ["keywords": kw, "type": "special", "page": "1", "pagesize": "20"]) { o in
            cb(jobjs(oval(o, "data"), "lists").compactMap { p in
                let id = sval(p, "gid", "global_collection_id", "specialid")
                if id.isEmpty { return nil }
                let n = ival(p, "song_count")
                return Tile(
                    id: id,
                    name: sval(p, "specialname"),
                    cover: coverURL(sval(p, "img", "imgurl")),
                    sub: n > 0 ? "\(n) 首" : "歌单",
                    kind: 1
                )
            })
        }
    }

    func hotWords(_ cb: @escaping ([String]) -> Void) {
        get("/search/hot") { o in
            let first = jobjs(oval(o, "data"), "list").first
            cb(jobjs(first, "keywords").compactMap { sval($0, "keyword", "name").isEmpty ? nil : sval($0, "keyword", "name") })
        }
    }

    // MARK: 播放地址 / 歌词

    func songUrl(hash: String, _ cb: @escaping (String?) -> Void) {
        let chain = Store.shared.quality == "128" ? ["128"] : ["flac", "320", "128"]
        tryQuality(hash, chain, 0, cb)
    }

    private func tryQuality(_ hash: String, _ chain: [String], _ at: Int, _ cb: @escaping (String?) -> Void) {
        if at >= chain.count {
            cb(nil)
            return
        }
        get("/song/url", ["hash": hash, "quality": chain[at]]) { o in
            let status = ival(o, "status")
            var url = ""
            if let a = jarr(o, "url"), let first = a.first as? String { url = first }
            if status == 1, url.hasPrefix("http") {
                cb(url)
            } else {
                self.tryQuality(hash, chain, at + 1, cb)
            }
        }
    }

    func lyric(hash: String, albumAudioId: String, duration: Int, _ cb: @escaping (String) -> Void) {
        get("/search/lyric", [
            "hash": hash, "album_audio_id": albumAudioId,
            "duration": "\(duration * 1000)", "man": "no", "client": "android",
        ]) { o in
            let cands = jobjs(o, "candidates").isEmpty ? jobjs(oval(o, "data"), "candidates") : jobjs(o, "candidates")
            guard let first = cands.first else {
                cb("")
                return
            }
            let id = sval(first, "id", "lyric_id")
            let key = sval(first, "accesskey", "access_key")
            self.get("/lyric", ["id": id, "accesskey": key, "fmt": "lrc", "decode": "true"]) { b in
                if let l = b?["lrc"] as? String { cb(l) } else { cb("") }
            }
        }
    }

    // MARK: 映射

    private func songList(_ raw: [JO], _ mapper: (JO) -> Song) -> [Song] {
        raw.compactMap { o in
            let s = mapper(o)
            return (s.hash.isEmpty || s.name.isEmpty) ? nil : s
        }
    }

    private func mapSearch(_ o: JO) -> Song {
        let singer = sval(o, "SingerName")
        return Song(
            hash: sval(o, "FileHash"),
            name: cleanName(sval(o, "OriSongName", "FileName", "SongName"), singer),
            singer: singer,
            album: sval(o, "AlbumName"),
            duration: secOf(ival(o, "Duration")),
            cover: coverURL(sval(o, "Image")),
            albumAudioId: sval(o, "MixSongID"),
            albumId: sval(o, "AlbumID")
        )
    }

    private func mapPlaylist(_ o: JO) -> Song {
        let singer = jobjs(o, "singerinfo").map { sval($0, "name") }.filter { !$0.isEmpty }.joined(separator: " / ")
        let cover = sval(o, "cover").isEmpty ? sval(oval(o, "trans_param"), "union_cover") : sval(o, "cover")
        let alb = oval(o, "albuminfo")
        return Song(
            hash: sval(o, "hash", "hash_128", "hash_320"),
            name: cleanName(sval(o, "name", "songname", "filename"), singer),
            singer: singer,
            album: sval(alb, "name"),
            duration: secOf(ival(o, "timelen", "timelength")),
            cover: coverURL(cover),
            albumAudioId: sval(o, "album_audio_id", "mixsongid", "add_mixsongid"),
            albumId: sval(alb, "album_id", "id")
        )
    }

    private func mapRank(_ o: JO) -> Song {
        let info = oval(o, "audio_info")
        let tp = oval(o, "trans_param")
        let alb = oval(o, "album_info")
        return Song(
            hash: sval(info, "hash_128").isEmpty ? sval(o, "hash") : sval(info, "hash_128"),
            name: cleanName(sval(o, "songname", "filename"), sval(o, "author_name")),
            singer: sval(o, "author_name"),
            album: sval(alb, "album_name"),
            duration: secOf(ival(info, "duration_128", "duration")),
            cover: coverURL(sval(tp, "union_cover")),
            albumAudioId: sval(o, "album_audio_id", "mixsongid"),
            albumId: sval(alb, "album_id")
        )
    }
}
