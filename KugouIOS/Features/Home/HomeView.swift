import SwiftUI

/// 首页（对齐飞牛「乐库」）：搜索入口 + 三个快捷 + 九宫格 + 新歌速递 + 每日推荐 + 推荐歌单
struct HomeView: View {
    /// 点「排行榜」「搜索」时切到对应 Tab
    var onTab: (Int) -> Void = { _ in }

    @EnvironmentObject var player: Player
    @EnvironmentObject var store: Store

    @State private var tiles: [Tile] = []
    @State private var daily: [Song] = []
    @State private var newsAreas = NewSongArea.homeOrder
    @State private var newsByArea: [String: [Song]] = [:]
    @State private var newsPage = 0
    @State private var banners: [BannerItem] = []
    @State private var rankTiles: [Tile] = []
    @State private var newAlbums: [Album] = []
    @State private var styleTitle = ""
    @State private var styleSongs: [Song] = []
    @State private var fmList: [FmChannel] = []
    @State private var chan = 0
    @State private var hotWord = ""
    @State private var recTitle = ""
    @State private var recSongs: [Song] = []
    @State private var showBrush = false
    @State private var page = 1
    @State private var loading = false
    @State private var end = false

    private let cols3 = [GridItem(.flexible(), spacing: 10),
                         GridItem(.flexible(), spacing: 10),
                         GridItem(.flexible(), spacing: 10)]

    var body: some View {
        NavigationView {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    topBar
                    content
                }
                .padding(.top, 8)
                .padding(.bottom, 156)
            }
            .background(T.bg.ignoresSafeArea())
            .navigationBarHidden(true)
            .onAppear { loadAll() }
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .fullScreenCover(isPresented: $showBrush) { BrushView() }
    }

    @ViewBuilder
    private var content: some View {
        switch chan {
        case 0: mainFeed
        case 1: brushTeaser
        case 2: dailyFeed
        case 3: rankSection
        case 4: radioFeed
        default: newFeed
        }
    }

    private var mainFeed: some View {
        VStack(alignment: .leading, spacing: 18) {
            bentoRow
            if !daily.isEmpty { forYouSection }
            if !rankTiles.isEmpty { rankSection }
            if !newAlbums.isEmpty { albumSection }
            if !styleSongs.isEmpty { styleSection }
            if !fmList.isEmpty { fmSection }
            if !newsByArea.isEmpty { newsSection }
            if !daily.isEmpty { dailySection }
            playlistSection
        }
    }

    private var dailyFeed: some View {
        VStack(alignment: .leading, spacing: 18) {
            if !daily.isEmpty { forYouSection }
            if !daily.isEmpty { dailySection }
        }
    }

    private var radioFeed: some View {
        VStack(alignment: .leading, spacing: 18) {
            if !fmList.isEmpty { fmSection }
            if !styleSongs.isEmpty { styleSection }
        }
    }

    private var newFeed: some View {
        VStack(alignment: .leading, spacing: 18) {
            if !newAlbums.isEmpty { albumSection }
            if !newsByArea.isEmpty { newsSection }
        }
    }

    // MARK: 顶部

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(greeting)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(T.sub)
                    Text("乐库")
                        .font(.system(size: 30, weight: .heavy))
                        .foregroundColor(T.text)
                }
                Spacer(minLength: 0)
                Button {
                    store.theme = (store.theme == "dark" ? "light" : "dark")
                } label: {
                    Image(systemName: store.theme == "dark" ? "sun.max.fill" : "moon.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(T.dim)
                        .frame(width: 38, height: 38)
                        .background(T.fill, in: Circle())
                }
                .buttonStyle(.plain)
            }

            // 搜索胶囊：比一个图标按钮更好按，也更像正经音乐 App
            Button { onTab(2) } label: {
                HStack(spacing: 9) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14, weight: .semibold))
                    Text("搜索歌曲、歌手、歌单")
                        .font(.system(size: 14))
                    Spacer(minLength: 0)
                    Image(systemName: "waveform")
                        .font(.system(size: 13, weight: .semibold))
                        .opacity(0.7)
                }
                .foregroundColor(T.sub)
                .padding(.horizontal, 14)
                .frame(height: 42)
                .background(T.fill, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
    }

    /// 按时间给一句问候，首屏不至于只有干巴巴一个标题
    private var greeting: String {
        let h = Calendar.current.component(.hour, from: Date())
        switch h {
        case 5..<11: return "早上好"
        case 11..<14: return "中午好"
        case 14..<18: return "下午好"
        case 18..<23: return "晚上好"
        default: return "夜深了"
        }
    }

    // MARK: 三个快捷

    private var quickRow: some View {
        HStack(spacing: 10) {
            NavigationLink(destination: DailyView()) {
                QuickEntry(icon: "wand.and.stars", title: "每日推荐",
                           sub: daily.isEmpty ? "登录后每天更新" : "\(daily.count) 首",
                           tint: Color(red: 0.20, green: 0.72, blue: 0.62))
            }
            .buttonStyle(.plain)

            NavigationLink(destination: RadioView()) {
                QuickEntry(icon: "dot.radiowaves.left.and.right", title: "私人 FM",
                           sub: "按口味连着放",
                           tint: Color(red: 0.36, green: 0.55, blue: 0.94))
            }
            .buttonStyle(.plain)

            NavigationLink(destination: RecentView()) {
                QuickEntry(icon: "clock.arrow.circlepath", title: "播放历史",
                           sub: store.recent.isEmpty ? "还没有记录" : "\(store.recent.count) 首",
                           tint: Color(red: 0.96, green: 0.60, blue: 0.34))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
    }

    // MARK: 九宫格

    /// 一行三格的格子宽度（与 16pt 外边距、10pt 格间距一致）
    private var cellW: CGFloat {
        (UIScreen.main.bounds.width - 32 - 20) / 3
    }

    private var entryGrid: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button { onTab(1) } label: {
                    GridEntry(icon: "chart.bar.fill", title: "排行榜")
                }
                .buttonStyle(.plain)
                .frame(width: cellW)

                NavigationLink(destination: SingerListView()) {
                    GridEntry(icon: "person.2.fill", title: "歌手")
                }
                .buttonStyle(.plain)
                .frame(width: cellW)

                NavigationLink(destination: AllPlaylistsView()) {
                    GridEntry(icon: "music.note.list", title: "歌单广场")
                }
                .buttonStyle(.plain)
                .frame(width: cellW)
            }

            // 第二行只有两个，整体居中，不再靠左空一格
            HStack(spacing: 10) {
                NavigationLink(destination: NewSongsView()) {
                    GridEntry(icon: "sparkles", title: "新歌")
                }
                .buttonStyle(.plain)
                .frame(width: cellW)

                NavigationLink(destination: DownloadsView()) {
                    GridEntry(icon: "arrow.down.circle.fill",
                              title: store.downloads.isEmpty ? "本地音乐" : "本地 \(store.downloads.count)")
                }
                .buttonStyle(.plain)
                .frame(width: cellW)
            }
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(T.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(.horizontal, 16)
    }

    // MARK: 新歌速递（横向翻页卡片：一屏一个地区，每卡 4 首）

    private var newsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHead(title: "新歌速递") {
                NavigationLink(destination: NewSongsView()) {
                    Text("更多").font(.system(size: 12)).foregroundColor(T.dim)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)

            let cardW = UIScreen.main.bounds.width - 32
            TabView(selection: $newsPage) {
                ForEach(Array(newsAreas.enumerated()), id: \.element.id) { idx, area in
                    newsCard(area: area, list: newsByArea[area.rawValue] ?? [])
                        .frame(width: cardW)
                        .tag(idx)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: 300)

            HStack(spacing: 6) {
                ForEach(newsAreas.indices, id: \.self) { i in
                    Circle()
                        .fill(i == newsPage ? T.accent : T.sub.opacity(0.35))
                        .frame(width: i == newsPage ? 7 : 5, height: i == newsPage ? 7 : 5)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func newsCard(area: NewSongArea, list: [Song]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(area.title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(T.text)
                Spacer()
                NavigationLink(destination: NewSongsView(initialTab: area)) {
                    HStack(spacing: 2) {
                        Text("更多").font(.system(size: 12))
                        Image(systemName: "chevron.right").font(.system(size: 10))
                    }
                    .foregroundColor(T.dim)
                }
                .buttonStyle(.plain)
            }

            if list.isEmpty {
                Hint(text: "加载中…")
                Spacer(minLength: 0)
            } else {
                ForEach(Array(list.prefix(4).enumerated()), id: \.element.id) { i, s in
                    Button {
                        player.play(list, at: i, from: "新歌速递")
                    } label: {
                        HStack(spacing: 12) {
                            KCover(url: s.cover, size: 44, radius: 8)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(s.name)
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(T.text)
                                    .lineLimit(1)
                                Text(s.singer)
                                    .font(.system(size: 11))
                                    .foregroundColor(T.sub)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "play.fill")
                                .font(.system(size: 11))
                                .foregroundColor(T.sub)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .background(T.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: 每日推荐

    private var dailySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHead(title: "每日推荐") {
                HStack(spacing: 12) {
                    NavigationLink(destination: DailyView()) {
                        Text("全部").font(.system(size: 12)).foregroundColor(T.dim)
                    }
                    .buttonStyle(.plain)
                    Button { player.play(daily, at: 0, from: "每日推荐") } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "play.fill").font(.system(size: 10))
                            Text("播放全部").font(.system(size: 12))
                        }
                        .foregroundColor(T.accent)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)

            // 横滑大封面卡：比一列歌单行更抓眼，也更像正经音乐 App 的首页
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(Array(daily.prefix(12).enumerated()), id: \.element.id) { i, s in
                        Button {
                            player.play(daily, at: i, from: "每日推荐")
                        } label: {
                            VStack(alignment: .leading, spacing: 7) {
                                KCover(url: s.cover, size: 134, radius: 14)
                                    .overlay(alignment: .bottomTrailing) {
                                        Image(systemName: "play.circle.fill")
                                            .symbolRenderingMode(.palette)
                                            .foregroundStyle(.white, T.accent)
                                            .font(.system(size: 23))
                                            .padding(7)
                                            .shadow(color: .black.opacity(0.28), radius: 4, y: 1)
                                    }
                                Text(s.name)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(T.text)
                                    .lineLimit(1)
                                Text(s.singer)
                                    .font(.system(size: 11))
                                    .foregroundColor(T.sub)
                                    .lineLimit(1)
                            }
                            .frame(width: 134, alignment: .leading)
                        }
                        .buttonStyle(KPressStyle())
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 2)
            }
        }
    }

    // MARK: 推荐歌单

    private var playlistSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHead(title: "编辑精选") {
                NavigationLink(destination: AllPlaylistsView()) {
                    HStack(spacing: 2) {
                        Text("更多").font(.system(size: 12)).foregroundColor(T.dim)
                        Image(systemName: "chevron.right").font(.system(size: 10)).foregroundColor(T.sub)
                    }
                }
                .buttonStyle(.plain)
            }

            LazyVGrid(columns: cols3, spacing: 16) {
                ForEach(tiles) { t in
                    NavigationLink(destination: PlaylistView(id: t.id, title: t.name)) {
                        PlazaCard(tile: t, showPlayCount: false, showSub: true)
                    }
                    .buttonStyle(.plain)
                }
            }

            if tiles.isEmpty {
                Hint(text: loading ? "加载中…" : "没拉到歌单，下拉重试")
            } else if !end {
                Button { loadMorePlaylists() } label: {
                    Text(loading ? "加载中…" : "加载更多")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(T.accent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(T.card, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(loading)
            }
        }
        .padding(.horizontal, 16)
    }

    // MARK: 顶部频道 + 搜索胶囊（对齐酷狗首页：频道横排 + 带热搜词的搜索条）

    private let channels = ["推荐", "刷歌", "每日", "排行", "电台", "新碟"]

    private var topBar: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 22) {
                    ForEach(Array(channels.enumerated()), id: \.offset) { i, name in
                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) { chan = i }
                        } label: {
                            VStack(spacing: 5) {
                                Text(name)
                                    .font(.system(size: chan == i ? 19 : 16, weight: chan == i ? .heavy : .medium))
                                    .foregroundColor(chan == i ? T.text : T.dim)
                                Capsule()
                                    .fill(chan == i ? T.accent : Color.clear)
                                    .frame(width: 18, height: 3)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
            }
            searchPill
        }
    }

    private var searchPill: some View {
        Button { onTab(2) } label: {
            HStack(spacing: 9) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(T.accent)
                Text(hotWord.isEmpty ? "搜索歌曲、歌手、歌单" : hotWord)
                    .font(.system(size: 13.5))
                    .foregroundColor(T.dim)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "mic.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(T.sub)
            }
            .padding(.horizontal, 14)
            .frame(height: 42)
            .background(T.fill, in: RoundedRectangle(cornerRadius: 21, style: .continuous))
            .padding(.horizontal, 16)
        }
        .buttonStyle(.plain)
    }

    // MARK: 混合卡片区 + 大列表

    private var bentoRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                NavigationLink(destination: StyleView(title: recTitle.isEmpty ? "猜你喜欢" : recTitle,
                                                      songs: recSongs)) {
                    bentoBig(title: "猜你喜欢",
                             sub: recSongs.first.map { "\($0.name) · \($0.singer)" }
                                  ?? (recTitle.isEmpty ? "按口味推荐" : recTitle),
                             cover: recSongs.first?.cover ?? "",
                             tint: T.accentDeep, icon: "hand.thumbsup.fill")
                }
                .buttonStyle(.plain)
                NavigationLink(destination: DailyView()) {
                    bentoBig(title: "每日推荐",
                             sub: daily.isEmpty ? "每天更新" : "\(daily.count) 首",
                             cover: daily.dropFirst().first?.cover ?? "",
                             tint: T.violet, icon: "calendar")
                }
                .buttonStyle(.plain)
                VStack(spacing: 10) {
                    NavigationLink(destination: RankView()) {
                        bentoSmall(title: "排行榜", icon: "trophy.fill", tint: Color(hex: 0xF59E0B))
                    }
                    .buttonStyle(.plain)
                    NavigationLink(destination: AllPlaylistsView()) {
                        bentoSmall(title: "歌单广场", icon: "square.grid.2x2.fill", tint: T.accent)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func bentoBig(title: String, sub: String, cover: String, tint: Color, icon: String) -> some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [tint.opacity(0.95), tint.opacity(0.55)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            KCover(url: cover, size: 98, radius: 16)
                .rotationEffect(.degrees(9))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .offset(x: 10, y: 16)
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white.opacity(0.9))
                Spacer(minLength: 0)
                Text(title)
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundColor(.white)
                Text(sub)
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.86))
                    .lineLimit(1)
            }
            .padding(12)
        }
        .frame(width: 178, height: 134)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func bentoSmall(title: String, icon: String, tint: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(tint)
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(T.text)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .frame(width: 132, height: 62)
        .background(T.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(T.line, lineWidth: 1))
    }

    private var forYouSection: some View {
        let picks = Array(daily.prefix(5))
        return VStack(alignment: .leading, spacing: 10) {
            SectionHead(title: "那些陪你很久的歌") {
                NavigationLink(destination: DailyView()) {
                    HStack(spacing: 2) {
                        Text("更多").font(.system(size: 12)).foregroundColor(T.dim)
                        Image(systemName: "chevron.right").font(.system(size: 10)).foregroundColor(T.sub)
                    }
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            VStack(spacing: 0) {
                ForEach(Array(picks.enumerated()), id: \.element.id) { i, s in
                    SongRow(song: s, index: i, songs: picks, source: "每日推荐", large: true)
                        .padding(.horizontal, 16)
                }
            }
        }
    }

    private var brushTeaser: some View {
        Button { showBrush = true } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                    Text("刷歌")
                        .font(.system(size: 22, weight: .heavy))
                        .foregroundColor(.white)
                    Spacer(minLength: 0)
                }
                Text("一屏一首，上滑换歌。按你的口味随机挑，喜欢的直接收藏。")
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.88))
                    .lineSpacing(3)
                    .multilineTextAlignment(.leading)
                HStack(spacing: 7) {
                    Image(systemName: "play.fill").font(.system(size: 12, weight: .bold))
                    Text("开始刷歌").font(.system(size: 14, weight: .bold))
                }
                .foregroundColor(T.accentDeep)
                .padding(.horizontal, 18)
                .frame(height: 40)
                .background(Color.white, in: Capsule())
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(T.brandGradient, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(.horizontal, 16)
        }
        .buttonStyle(.plain)
    }

    // MARK: 排行榜 / 新碟

    private var rankSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHead(title: "排行榜") { EmptyView() }
                .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(Array(rankTiles.prefix(8))) { t in
                        NavigationLink(destination: RankDetailView(rankid: t.id, cid: t.extra, title: t.name)) {
                            VStack(alignment: .leading, spacing: 7) {
                                KCover(url: t.cover, size: 112, radius: 14)
                                Text(t.name)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(T.text)
                                    .lineLimit(1)
                                Text(t.sub)
                                    .font(.system(size: 10))
                                    .foregroundColor(T.sub)
                                    .lineLimit(1)
                            }
                            .frame(width: 112, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private var albumSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHead(title: "新碟上架") { EmptyView() }
                .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(Array(newAlbums.prefix(10))) { a in
                        NavigationLink(destination: AlbumView(album: a)) {
                            VStack(alignment: .leading, spacing: 7) {
                                KCover(url: a.cover, size: 112, radius: 14)
                                Text(a.name)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(T.text)
                                    .lineLimit(1)
                                Text(a.singer)
                                    .font(.system(size: 10))
                                    .foregroundColor(T.sub)
                                    .lineLimit(1)
                            }
                            .frame(width: 112, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: 数据

    private var styleSection: some View {
        NavigationLink(destination: StyleView(title: styleTitle, songs: styleSongs)) {
            HStack(spacing: 13) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.brandGradient)
                    Image(systemName: "sparkles")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(.white)
                }
                .frame(width: 62, height: 62)
                VStack(alignment: .leading, spacing: 4) {
                    Text("风格推荐")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(T.accentDeep)
                    Text(styleTitle.isEmpty ? "为你挑的风格" : styleTitle)
                        .font(.system(size: 17, weight: .heavy))
                        .foregroundColor(T.text)
                        .lineLimit(1)
                    Text("\(styleSongs.count) 首 · 按语种与心情挑的")
                        .font(.system(size: 11))
                        .foregroundColor(T.sub)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(T.sub)
            }
            .padding(14)
            .background(T.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(T.line, lineWidth: 1))
            .padding(.horizontal, 16)
        }
        .buttonStyle(.plain)
    }

    private var fmSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHead(title: "电台") { EmptyView() }
                .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(Array(fmList.prefix(12))) { ch in
                        Button {
                            playFm(ch)
                        } label: {
                            VStack(alignment: .leading, spacing: 7) {
                                KCover(url: ch.cover, size: 100, radius: 50)
                                Text(ch.name)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(T.text)
                                    .lineLimit(1)
                                Text("\(ch.songs.count) 首")
                                    .font(.system(size: 10))
                                    .foregroundColor(T.sub)
                                    .lineLimit(1)
                            }
                            .frame(width: 100, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    /// 电台频道开播：先按 fmid 拉一批 20 首，放到尾再续一批
    private func playFm(_ ch: FmChannel) {
        var offset = 0
        Api.shared.fmSongs(fmid: ch.id, offset: 0, size: 20) { list in
            let songs = list.isEmpty ? ch.songs : list
            guard !songs.isEmpty else { return }
            player.play(songs, at: 0, from: ch.name)
            player.refill = { done in
                offset += 20
                Api.shared.fmSongs(fmid: ch.id, offset: offset, size: 20, done)
            }
        }
    }

    private func loadAll() {
        if banners.isEmpty {
            Api.shared.heroBanners { banners = $0 }
        }
        if hotWord.isEmpty {
            Api.shared.hotWords { w in hotWord = w.first ?? "" }
        }
        if tiles.isEmpty { loadPlaylists() }
        if rankTiles.isEmpty {
            Api.shared.ranks { rankTiles = $0 }
        }
        if newAlbums.isEmpty {
            Api.shared.newAlbums { newAlbums = $0 }
        }
        if styleSongs.isEmpty {
            Api.shared.styleRecommend { title, list in
                styleTitle = title
                styleSongs = list
            }
        }
        if recSongs.isEmpty {
            // 猜你喜欢改走红心电台：/ai/free/radio/song
            Api.shared.aiFreeRadio { list in
                recTitle = "红心电台"
                recSongs = list
            }
        }
        if fmList.isEmpty {
            Api.shared.fmChannels { fmList = $0 }
        }
        if daily.isEmpty {
            Api.shared.everyday { daily = $0 }
        }
            if newsByArea.isEmpty {
                for area in newsAreas {
                    Api.shared.newSongs(area: area, page: 1, size: 4) { list in
                        newsByArea[area.rawValue] = list
                    }
                }
            }
    }

    private func loadPlaylists() {
        guard !loading else { return }
        loading = true
        page = 1
        Api.shared.playlists(categoryId: "0", page: 1, size: 12) { list in
            loading = false
            tiles = list
            end = list.count < 12
        }
    }

    private func loadMorePlaylists() {
        guard !loading, !end else { return }
        loading = true
        let next = page + 1
        Api.shared.playlists(categoryId: "0", page: next, size: 12) { list in
            loading = false
            page = next
            end = list.count < 12
            var seen = Set(tiles.map { $0.id })
            for t in list where !seen.contains(t.id) {
                tiles.append(t)
                seen.insert(t.id)
            }
        }
    }
}

// MARK: - 首页小部件

struct SectionHead<Accessory: View>: View {
    let title: String
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(T.text)
            Spacer(minLength: 0)
            accessory()
        }
    }
}

struct QuickEntry: View {
    let icon: String
    let title: String
    let sub: String
    var tint: Color = T.accent

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                Circle().fill(Color.white.opacity(0.22))
                    .frame(width: 30, height: 30)
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
            }
            Spacer(minLength: 0)
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)
            Text(sub)
                .font(.system(size: 10))
                .foregroundColor(Color.white.opacity(0.82))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .frame(height: 104)
        .background(
            LinearGradient(
                colors: [tint, tint.opacity(0.74)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
    }
}

struct GridEntry: View {
    let icon: String
    let title: String

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle().fill(T.accent.opacity(0.12))
                    .frame(width: 40, height: 40)
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(T.accent)
            }
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(T.text)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}

// MARK: - 每日推荐完整列表

struct DailyView: View {
    @EnvironmentObject var player: Player
    @State private var songs: [Song] = []
    @State private var loading = true
    @StateObject private var sel = SelectModel()

    private var pickedSongs: [Song] { songs.filter { sel.picked.contains($0.hash) } }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                hero
                ForEach(Array(songs.enumerated()), id: \.element.id) { i, s in
                    SongRow(
                        song: s,
                        index: i,
                        songs: songs,
                        large: true,
                        selecting: sel.selecting,
                        selected: sel.picked.contains(s.hash),
                        onToggleSelect: { sel.toggle(s.hash) }
                    )
                    .padding(.leading, 16)
                    .padding(.trailing, 16)
                }
            }
            if songs.isEmpty {
                Hint(text: loading ? "加载中…" : "没拉到每日推荐，登录后再试")
            }
        }
        .background(T.bg.ignoresSafeArea())
        .kNav("每日推荐")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                SelectToolbar(sel: sel, allSongs: songs) {
                    player.play(songs, at: 0, from: "每日推荐")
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
        .onAppear {
            if songs.isEmpty {
                Api.shared.everyday { list in
                    songs = list
                    loading = false
                }
            }
        }
    }

    private var dayLine: String {
        let f = DateFormatter()
        f.dateFormat = "M 月 d 日"
        let d = f.string(from: Date())
        return songs.isEmpty ? d : "\(d) · \(songs.count) 首 · 按你的口味"
    }

    private var hero: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("每日推荐")
                    .font(.system(size: 22, weight: .heavy))
                    .foregroundColor(T.text)
                Text(dayLine)
                    .font(.system(size: 12))
                    .foregroundColor(T.dim)
            }
            Spacer(minLength: 0)
            Button {
                guard !songs.isEmpty else { return }
                player.play(songs, at: 0, from: "每日推荐")
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "play.fill").font(.system(size: 12, weight: .bold))
                    Text("播放全部").font(.system(size: 13, weight: .bold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 16)
                .frame(height: 38)
                .background(T.brandGradient, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(songs.isEmpty)
            .opacity(songs.isEmpty ? 0.45 : 1)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.accentSoft)
                LinearGradient(colors: [T.accent.opacity(0.16), Color.clear],
                               startPoint: .topTrailing, endPoint: .bottomLeading)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 14)
    }
}
