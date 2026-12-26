import AVFoundation
import AVKit
import SwiftUI

// MARK: - 专辑 / MV 卡片

struct AlbumCard: View {
    let album: Album
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay(KCover(url: album.cover, radius: 12))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text(album.name)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(T.text)
                .lineLimit(2)
            Text(album.singer).font(.system(size: 11)).foregroundColor(T.sub).lineLimit(1)
        }
    }
}

struct MvCard: View {
    let mv: MvItem
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Color.clear
                .aspectRatio(1.6, contentMode: .fit)
                .overlay(KCover(url: mv.cover, radius: 10))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 26))
                        .foregroundColor(.white.opacity(0.92))
                )
            Text(mv.name)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(T.text)
                .lineLimit(2)
            Text(mv.singer).font(.system(size: 11)).foregroundColor(T.sub).lineLimit(1)
        }
    }
}

// MARK: - 歌手页

struct ArtistView: View {
    let artist: Artist

    @EnvironmentObject var player: Player
    @State private var songs: [Song] = []
    @State private var albums: [Album] = []
    @State private var tab = 0
    @State private var loading = true
    /// /artist/detail 返回的资料（粉丝数、简介等）
    @State private var detail: [String: Any] = [:]
    @StateObject private var sel = SelectModel()

    private let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
    private var pickedSongs: [Song] { songs.filter { sel.picked.contains($0.hash) } }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                header
                chips
                if tab == 0 {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(songs.enumerated()), id: \.element.id) { i, s in
                            SongRow(
                                song: s,
                                index: i,
                                songs: songs,
                                source: artist.name,
                                large: true,
                                selecting: sel.selecting,
                                selected: sel.picked.contains(s.hash),
                                onToggleSelect: { sel.toggle(s.hash) }
                            )
                            .padding(.leading, 16)
                            .padding(.trailing, 16)
                        }
                    }
                    if songs.isEmpty { Hint(text: loading ? "加载中…" : "没读到歌曲") }
                } else {
                    LazyVGrid(columns: cols, spacing: 18) {
                        ForEach(albums) { a in
                            NavigationLink(destination: AlbumView(album: a)) {
                                AlbumCard(album: a)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    if albums.isEmpty { Hint(text: loading ? "加载中…" : "没读到专辑") }
                }
            }
            .padding(.bottom, 156)
        }
        .background(T.bg.ignoresSafeArea())
        .navigationTitle(artist.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                if tab == 0 {
                    SelectToolbar(sel: sel, allSongs: songs) {
                        player.play(songs, at: 0, from: artist.name)
                    }
                }
            }
        }
        .overlay(alignment: .bottom) {
            if sel.selecting {
                SelectActionBar(pickedSongs: pickedSongs) { sel.close() }
                    .transition(.move(edge: .bottom))
            }
        }
        .animation(.easeOut(duration: 0.22), value: sel.selecting)
        .onChange(of: sel.selecting) { v in Player.shared.miniBarHidden = v }
        .onDisappear { Player.shared.miniBarHidden = false }
        .onAppear { load() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                KCover(url: artist.avatar, size: 84, radius: 42)
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
                VStack(alignment: .leading, spacing: 6) {
                    Text(artist.name)
                        .font(.system(size: 22, weight: .heavy))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    HStack(spacing: 10) {
                        stat("\(songs.count)", "首")
                        stat("\(albums.count)", "专辑")
                        if !fansText.isEmpty { stat(fansText, "粉丝") }
                    }
                }
                Spacer(minLength: 0)
            }
            if !introText.isEmpty {
                Text(introText)
                    .font(.system(size: 11.5))
                    .foregroundColor(.white.opacity(0.62))
                    .lineLimit(2)
            }
        }
        .padding(16)
        .background(
            ZStack {
                T.brandGradient
                LinearGradient(colors: [Color.black.opacity(0.30), Color.black.opacity(0.05)],
                               startPoint: .bottom, endPoint: .top)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: T.r.card, style: .continuous))
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        HStack(spacing: 3) {
            Text(value).font(.system(size: 12, weight: .semibold)).foregroundColor(.white)
            Text(label).font(.system(size: 11)).foregroundColor(.white.opacity(0.6))
        }
    }

    /// 优先用 /artist/detail 的粉丝数，拿不到就退回搜索接口给的字符串
    private var fansText: String {
        let n = ival(detail, "fanscount")
        return n > 0 ? numText(n) : artist.fans
    }

    private var introText: String {
        sval(detail, "intro", "profile", "short_desc")
    }

    private var chips: some View {
        HStack(spacing: 8) {
            ForEach(Array(["热门歌曲", "专辑"].enumerated()), id: \.offset) { i, name in
                Button {
                    tab = i
                } label: {
                    Text(name)
                        .font(.system(size: 13, weight: tab == i ? .semibold : .regular))
                        .foregroundColor(tab == i ? .white : T.dim)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 7)
                        .background(tab == i ? T.accent : T.fill, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.horizontal, 16)
    }

    private func load() {
        loading = true
        Api.shared.artistSongs(id: artist.id) { list in
            songs = list
            loading = false
        }
        Api.shared.artistAlbums(id: artist.id) { list in
            albums = list
        }
        Api.shared.artistDetail(id: artist.id) { d in
            if let d = d { detail = d }
        }
    }
}

// MARK: - 专辑页

struct AlbumView: View {
    let album: Album

    @EnvironmentObject var player: Player
    @State private var detail: Album?
    @State private var songs: [Song] = []
    @State private var loading = true
    @StateObject private var sel = SelectModel()

    private var info: Album { detail ?? album }
    private var pickedSongs: [Song] { songs.filter { sel.picked.contains($0.hash) } }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                header
                LazyVStack(spacing: 0) {
                    ForEach(Array(songs.enumerated()), id: \.element.id) { i, s in
                        SongRow(
                            song: s,
                            index: i,
                            songs: songs,
                            source: info.name,
                            large: true,
                            selecting: sel.selecting,
                            selected: sel.picked.contains(s.hash),
                            onToggleSelect: { sel.toggle(s.hash) }
                        )
                        .padding(.leading, 16)
                        .padding(.trailing, 16)
                    }
                }
                if songs.isEmpty { Hint(text: loading ? "加载中…" : "没读到歌曲") }
            }
            .padding(.bottom, 156)
        }
        .background(T.bg.ignoresSafeArea())
        .navigationTitle(info.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                SelectToolbar(sel: sel, allSongs: songs) {
                    player.play(songs, at: 0, from: info.name)
                }
            }
        }
        .overlay(alignment: .bottom) {
            if sel.selecting {
                SelectActionBar(pickedSongs: pickedSongs) { sel.close() }
                    .transition(.move(edge: .bottom))
            }
        }
        .animation(.easeOut(duration: 0.22), value: sel.selecting)
        .onChange(of: sel.selecting) { v in Player.shared.miniBarHidden = v }
        .onDisappear { Player.shared.miniBarHidden = false }
        .onAppear { load() }
    }

    private var header: some View {
        VStack(spacing: 14) {
            ZStack {
                LinearGradient(colors: [T.accentSoft, T.accentSoft.opacity(0)],
                               startPoint: .top, endPoint: .bottom)
                VStack(spacing: 14) {
                    KCover(url: info.cover, size: 190, radius: 18)
                        .kShadow()
                    VStack(spacing: 6) {
                        Text(info.name)
                            .font(.system(size: 20, weight: .heavy))
                            .foregroundColor(T.text)
                            .multilineTextAlignment(.center)
                            .lineLimit(3)
                        Text(info.singer)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(T.accentDeep)
                            .lineLimit(1)
                        HStack(spacing: 8) {
                            if !info.date.isEmpty { tagChip(info.date) }
                            if !songs.isEmpty { tagChip("\(songs.count) 首") }
                        }
                        .padding(.top, 2)
                    }
                    .padding(.horizontal, 24)
                    Button {
                        guard !songs.isEmpty else { return }
                        player.play(songs, at: 0, from: info.name)
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "play.fill").font(.system(size: 13, weight: .bold))
                            Text("播放全部").font(.system(size: 14, weight: .bold))
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 30)
                        .frame(height: 44)
                        .background(T.brandGradient, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(songs.isEmpty)
                    .opacity(songs.isEmpty ? 0.45 : 1)
                }
                .padding(.top, 10)
                .padding(.bottom, 16)
            }
            if !info.intro.isEmpty {
                Text(info.intro)
                    .font(.system(size: 12))
                    .foregroundColor(T.dim)
                    .lineSpacing(4)
                    .lineLimit(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(T.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(T.line, lineWidth: 1))
                    .padding(.horizontal, 16)
            }
        }
    }

    private func tagChip(_ s: String) -> some View {
        Text(s)
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(T.dim)
            .padding(.horizontal, 9)
            .padding(.vertical, 3.5)
            .background(T.fill, in: Capsule())
    }

    private func load() {
        loading = true
        Api.shared.albumSongs(id: album.id) { list in
            songs = list
            loading = false
        }
        if album.intro.isEmpty {
            Api.shared.albumInfo(id: album.id) { a in
                if let a = a { detail = a }
            }
        }
    }
}

// MARK: - MV 页

struct MvView: View {
    let mv: MvItem

    @State private var player: AVPlayer?
    @State private var failed = false

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Color.black
                if let p = player {
                    VideoPlayer(player: p)
                } else if failed {
                    Text("MV 地址没拿到")
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.85))
                } else {
                    ProgressView().tint(.white)
                }
            }
            .frame(height: UIScreen.main.bounds.width * 9 / 16)

            HStack(spacing: 12) {
                KCover(url: mv.cover, size: 52, radius: 8)
                VStack(alignment: .leading, spacing: 3) {
                    Text(mv.name)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(T.text)
                        .lineLimit(2)
                    Text(mv.singer).font(.system(size: 12)).foregroundColor(T.dim).lineLimit(1)
                    if mv.duration > 0 {
                        Text(mmss(mv.duration)).font(.system(size: 11)).foregroundColor(T.sub)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .kCard(14)
            .padding(16)

            Spacer(minLength: 0)
        }
        .background(T.bg.ignoresSafeArea())
        .navigationTitle(mv.name)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { load() }
        .onDisappear { player?.pause() }
    }

    private func load() {
        guard player == nil, !failed else { return }
        Api.shared.mvUrl(hash: mv.hash) { url in
            guard let u = url, let link = URL(string: u) else {
                failed = true
                return
            }
            let p = AVPlayer(url: link)
            player = p
            p.play()
        }
    }
}
