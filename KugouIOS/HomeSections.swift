import SwiftUI
import UIKit
import UniformTypeIdentifiers
import NukeUI

// MARK: - 首页英雄图（轮播）

struct HeroCarousel: View {
    let items: [BannerItem]
    @State private var idx = 0

    private let timer = Timer.publish(every: 4, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $idx) {
                ForEach(Array(items.enumerated()), id: \.offset) { i, b in
                    Group {
                        if b.albumId.isEmpty {
                            HeroCell(item: b)
                                .onTapGesture {
                                    guard let u = URL(string: b.link) else { return }
                                    UIApplication.shared.open(u)
                                }
                        } else {
                            NavigationLink(destination: AlbumView(album: Album(
                                id: b.albumId, name: b.title, cover: b.image,
                                singer: "", date: "", count: 0
                            ))) {
                                HeroCell(item: b)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .tag(i)
                }
            }
            .tabViewStyle(PageTabViewStyle(indexDisplayMode: .never))
            .frame(height: 152)

            if items.count > 1 {
                HStack(spacing: 5) {
                    ForEach(0..<items.count, id: \.self) { i in
                        Capsule()
                            .fill(i == idx ? Color.white : Color.white.opacity(0.45))
                            .frame(width: i == idx ? 14 : 5, height: 4)
                    }
                }
                .padding(.bottom, 10)
            }
        }
        .onReceive(timer) { _ in
            guard items.count > 1 else { return }
            withAnimation(.easeInOut(duration: 0.35)) {
                idx = (idx + 1) % items.count
            }
        }
    }
}

private struct HeroCell: View {
    let item: BannerItem

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            LazyImage(url: URL(string: item.image)) { state in
                if let img = state.image {
                    img.resizable().scaledToFill()
                } else {
                    T.fill
                }
            }
            // 浅色海报上原渐变（center → bottom，0.6）压不住白字，改成从 30% 处起步、底部 0.82
            LinearGradient(
                stops: [
                    .init(color: Color.black.opacity(0.0), location: 0.30),
                    .init(color: Color.black.opacity(0.34), location: 0.66),
                    .init(color: Color.black.opacity(0.82), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
                    .shadow(color: Color.black.opacity(0.3), radius: 4, x: 0, y: 1)
                    .lineLimit(1)
                Text("新专辑 · 点按查看")
                    .font(.system(size: 10))
                    .foregroundColor(.white.opacity(0.88))
                    .shadow(color: Color.black.opacity(0.25), radius: 3, x: 0, y: 1)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 14)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 152)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(Rectangle())
    }
}

// MARK: - 播放历史（对齐飞牛的「播放历史」入口）

struct RecentView: View {
    @EnvironmentObject var player: Player
    @EnvironmentObject var store: Store
    @StateObject private var sel = SelectModel()

    private var list: [Song] { store.recent }
    private var pickedSongs: [Song] { list.filter { sel.picked.contains($0.hash) } }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                if list.isEmpty {
                    Hint(text: "还没有播放记录，随便点一首歌就有了")
                } else {
                    ForEach(Array(list.enumerated()), id: \.element.id) { i, s in
                        SongRow(
                            song: s,
                            index: i,
                            songs: list,
                            large: true,
                            selecting: sel.selecting,
                            selected: sel.picked.contains(s.hash),
                            onToggleSelect: { sel.toggle(s.hash) }
                        )
                        .padding(.leading, 16)
                        .padding(.trailing, 16)
                    }
                }
            }
            .padding(.bottom, 156)
        }
        .background(T.bg.ignoresSafeArea())
        .navigationTitle("播放历史")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                HStack(spacing: 14) {
                    if !list.isEmpty {
                        Button { store.clearRecent() } label: {
                            Image(systemName: "trash").foregroundColor(T.dim)
                        }
                        .buttonStyle(.plain)
                    }
                    SelectToolbar(sel: sel, allSongs: list) {
                        player.play(list, at: 0, from: "播放历史")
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
    }
}

// MARK: - 新歌速递

struct NewSongsView: View {
    @EnvironmentObject var player: Player
    @State private var tab: NewSongArea
    @State private var songs: [Song] = []
    @State private var page = 1
    @State private var loading = false
    @State private var loadingMore = false
    @State private var end = false
    @StateObject private var sel = SelectModel()

    init(initialTab: NewSongArea = .chinese) {
        _tab = State(initialValue: initialTab)
    }

    private let areas = NewSongArea.homeOrder
    private var pickedSongs: [Song] { songs.filter { sel.picked.contains($0.hash) } }

    var body: some View {
        VStack(spacing: 0) {
            // 顶部地区 Tab 固定，不随内容滚动
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(areas) { a in
                        Button { switchTab(a) } label: {
                            Text(a.title)
                                .font(.system(size: 13, weight: tab == a ? .semibold : .regular))
                                .foregroundColor(tab == a ? .white : T.dim)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 7)
                                .background(tab == a ? T.accent : T.fill, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }

            ScrollView {
                LazyVStack(spacing: 0) {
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
                        .onAppear { if i == songs.count - 1 { loadMore() } }
                    }
                }

                if !songs.isEmpty, !end {
                    Button { loadMore() } label: {
                        Text(loading || loadingMore ? "加载中…" : "加载更多")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(T.accent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                    .buttonStyle(.plain)
                    .disabled(loadingMore)
                }
                if songs.isEmpty { Hint(text: loading ? "加载中…" : "没拉到新歌") }
            }
        }
        .background(T.bg.ignoresSafeArea())
        .navigationTitle("新歌速递")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                SelectToolbar(sel: sel, allSongs: songs) {
                    player.play(songs, at: 0, from: "新歌速递")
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
        .onChange(of: sel.selecting) { v in
            Player.shared.miniBarHidden = v
        }
        .onDisappear { Player.shared.miniBarHidden = false }
        .onAppear { if songs.isEmpty { load() } }
    }

    private func switchTab(_ a: NewSongArea) {
        guard a != tab else { return }
        tab = a
        songs = []
        page = 1
        end = false
        loadingMore = false
        sel.close()
        load()
    }

    private func load() {
        guard !loading else { return }
        loading = true
        Api.shared.newSongs(area: tab, page: page, size: 30) { list in
            loading = false
            if list.isEmpty { end = true }
            var seen = Set(songs.map { $0.hash })
            for s in list where !seen.contains(s.hash) {
                songs.append(s)
                seen.insert(s.hash)
            }
        }
    }

    private func loadMore() {
        guard !loading, !loadingMore, !end else { return }
        loadingMore = true
        let next = page + 1
        Api.shared.newSongs(area: tab, page: next, size: 30) { list in
            loadingMore = false
            if list.isEmpty { end = true } else { page = next }
            var seen = Set(songs.map { $0.hash })
            for s in list where !seen.contains(s.hash) {
                songs.append(s)
                seen.insert(s.hash)
            }
        }
    }
}

// MARK: - 歌手列表

struct SingerListView: View {
    @State private var artists: [Artist] = []
    @State private var page = 1
    @State private var loading = false
    @State private var end = false

    private let cols = [GridItem(.flexible(), spacing: 12),
                        GridItem(.flexible(), spacing: 12),
                        GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: cols, spacing: 16) {
                ForEach(artists) { a in
                    NavigationLink(destination: ArtistView(artist: a)) {
                        VStack(spacing: 7) {
                            KCover(url: a.avatar, size: 88, radius: 44)
                            Text(a.name)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(T.text)
                                .lineLimit(1)
                            if !a.fans.isEmpty {
                                Text(a.fans + " 粉丝")
                                    .font(.system(size: 10))
                                    .foregroundColor(T.sub)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)

            if artists.isEmpty {
                Hint(text: loading ? "加载中…" : "没拉到歌手")
            } else if !end {
                Button { page += 1; load() } label: {
                    Text(loading ? "加载中…" : "加载更多")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(T.accent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
            }
        }
        .background(T.bg.ignoresSafeArea())
        .navigationTitle("歌手")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if artists.isEmpty { load() } }
    }

    private func load() {
        guard !loading else { return }
        loading = true
        Api.shared.singers(page: page, size: 30) { list in
            loading = false
            if list.isEmpty { end = true }
            var seen = Set(artists.map { $0.id })
            for a in list where !seen.contains(a.id) {
                artists.append(a)
                seen.insert(a.id)
            }
        }
    }
}

// MARK: - 歌单广场（原「分类」页已合并进来：顶部固定 tab + 最右分层菜单）

/// 顶部可固定的分类 tab
struct PlazaTab: Codable, Identifiable, Hashable {
    var id: String
    var name: String
}

struct AllPlaylistsView: View {
    @State private var tiles: [Tile] = []
    @State private var groups: [TagGroup] = []
    @State private var cat = "0"
    @State private var curName = "推荐"
    @State private var loading = false
    @State private var loadingMore = false
    @State private var noMore = false
    @State private var page = 1
    @State private var loadedOnce = false
    @State private var showMenu = false
    @State private var pins: [PlazaTab] = []
    @AppStorage("plazaPins") private var pinsRaw = ""

    private let defPins = [PlazaTab(id: "0", name: "推荐"),
                           PlazaTab(id: "11292", name: "Hi-Res"),
                           PlazaTab(id: "587", name: "学习"),
                           PlazaTab(id: "670", name: "下午茶"),
                           PlazaTab(id: "583", name: "睡前"),
                           PlazaTab(id: "69", name: "运动")]

    private let cols = [GridItem(.flexible(), spacing: 10),
                        GridItem(.flexible(), spacing: 10),
                        GridItem(.flexible(), spacing: 10)]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                tabBar
                LazyVGrid(columns: cols, spacing: 16) {
                    ForEach(tiles) { t in
                        NavigationLink(destination: PlaylistView(id: t.id, title: t.name)) {
                            PlazaCard(tile: t)
                        }
                        .buttonStyle(.plain)
                        .onAppear { if t.id == tiles.last?.id { loadMore() } }
                    }
                }
                .padding(.horizontal, 16)

                if tiles.isEmpty {
                    Hint(text: loading ? "加载中…" : "没拉到歌单")
                } else if loadingMore {
                    Hint(text: "加载中…")
                } else if noMore {
                    Text("已经到底啦").font(.system(size: 11)).foregroundColor(T.sub)
                        .frame(maxWidth: .infinity).padding(.top, 6)
                }
            }
            .padding(.top, 4)
            .padding(.bottom, 156)
        }
        .background(T.bg.ignoresSafeArea())
        .navigationTitle("歌单广场")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showMenu) {
            PlazaMenuSheet(groups: groups, pins: $pins, current: cat,
                           onPick: pick, onChange: savePins)
        }
        .onAppear {
            guard !loadedOnce else { return }
            loadedOnce = true
            loadPins()
            Api.shared.playlistTags { g in groups = g }
            load()
        }
    }

    // MARK: 顶部 tab 行（「我的分类」在这里，最右是「所有分类」入口）

    private var shownTabs: [PlazaTab] {
        if pins.contains(where: { $0.id == cat }) { return pins }
        // 从「所有分类」里临时选了一个没收藏的分类：只在顶部临时高亮，不进「我的分类」
        return pins + [PlazaTab(id: cat, name: curName)]
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 18) {
                    ForEach(shownTabs) { t in
                        Button { pick(t) } label: {
                            Text(t.name)
                                .font(.system(size: 16, weight: cat == t.id ? .semibold : .regular))
                                .foregroundColor(cat == t.id ? T.text : T.sub)
                                .padding(.vertical, 2)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }

            Divider().frame(height: 18)

            Button { showMenu = true } label: {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(T.text)
                    .frame(width: 46, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func pick(_ t: PlazaTab) {
        curName = t.name
        guard cat != t.id else { return }
        cat = t.id
        tiles = []
        page = 1
        noMore = false
        load()
    }

    // MARK: 固定 tab 的持久化

    private func loadPins() {
        if let d = pinsRaw.data(using: .utf8),
           let v = try? JSONDecoder().decode([PlazaTab].self, from: d),
           !v.isEmpty {
            pins = v
        } else {
            pins = defPins
        }
        if !pins.contains(where: { $0.id == "0" }) {
            pins.insert(PlazaTab(id: "0", name: "推荐"), at: 0)
        }
    }

    private func savePins() {
        if let d = try? JSONEncoder().encode(pins) {
            pinsRaw = String(data: d, encoding: .utf8) ?? ""
        }
    }

    // MARK: 数据（和飞牛一样走 top_playlist）

    private func load() {
        guard !loading else { return }
        loading = true
        let c = cat
        Api.shared.playlists(categoryId: c, page: 1, size: 30) { list in
            loading = false
            guard c == cat else { return }
            tiles = list
            noMore = list.count < 12
        }
    }

    private func loadMore() {
        guard !loading, !loadingMore, !noMore, !tiles.isEmpty else { return }
        loadingMore = true
        let c = cat
        let next = page + 1
        Api.shared.playlists(categoryId: c, page: next, size: 30) { list in
            loadingMore = false
            guard c == cat else { return }
            let fresh = list.filter { !tiles.map(\.id).contains($0.id) }
            tiles += fresh
            page = next
            noMore = list.isEmpty || fresh.isEmpty
        }
    }
}

// MARK: - 所有分类（「我的分类」可增删排序 + 大分类下的全部子分类）

struct PlazaMenuSheet: View {
    var groups: [TagGroup]
    @Binding var pins: [PlazaTab]
    var current: String
    var onPick: (PlazaTab) -> Void
    var onChange: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var groupIdx = 0
    @State private var dragging: PlazaTab?

    private let cols3 = [GridItem(.flexible(), spacing: 10),
                         GridItem(.flexible(), spacing: 10),
                         GridItem(.flexible(), spacing: 10)]

    var body: some View {
        NavigationView {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    myPins

                    groupTabs
                    kids
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
            .background(T.bg.ignoresSafeArea())
            .navigationTitle("所有分类")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(T.text)
                    }
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    // MARK: 标题行：我的分类 + 编辑/完成

    private var header: some View {
        HStack(spacing: 8) {
            Text("我的分类")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(T.text)
            Text(editing ? "长按拖动排序" : "点击进入，长按编辑")
                .font(.system(size: 12))
                .foregroundColor(T.sub)
            Spacer(minLength: 0)
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { editing.toggle() }
            } label: {
                if editing {
                    Text("完成")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(T.accent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 5)
                        .overlay(Capsule().stroke(T.accent, lineWidth: 1))
                } else {
                    HStack(spacing: 4) {
                        Image(systemName: "square.and.pencil").font(.system(size: 12))
                        Text("编辑").font(.system(size: 13, weight: .medium))
                    }
                    .foregroundColor(T.text)
                }
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: 我的分类（= 歌单广场顶部 tab，可拖动排序 / 减号移除）

    private var myPins: some View {
        LazyVGrid(columns: cols3, spacing: 12) {
            ForEach(pins) { t in
                pinCell(t)
            }
        }
    }

    @ViewBuilder
    private func pinCell(_ t: PlazaTab) -> some View {
        let content = HStack(spacing: 5) {
            Text(t.name)
                .font(.system(size: 15))
                .foregroundColor(editing ? T.sub : T.text)
                .lineLimit(1)
            if editing && t.id != "0" {
                Button { removePin(t) } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(T.sub)
                        .frame(width: 26, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 48)
        .background(T.fill, in: Capsule())
        .contentShape(Capsule())

        if editing {
            content
                .onDrag {
                    dragging = t
                    return NSItemProvider(object: t.id as NSString)
                }
                .onDrop(of: [UTType.text],
                        delegate: PinDropDelegate(item: t, pins: $pins,
                                                  dragging: $dragging, onEnd: onChange))
                .opacity(dragging?.id == t.id ? 0.45 : 1)
        } else {
            Button {
                onPick(t)
                dismiss()
            } label: {
                content
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: 大分类 tab

    private var groupTabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 22) {
                ForEach(Array(groups.enumerated()), id: \.element.id) { i, g in
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) { groupIdx = i }
                    } label: {
                        VStack(spacing: 3) {
                            Text(g.name)
                                .font(.system(size: 16, weight: groupIdx == i ? .semibold : .regular))
                                .foregroundColor(groupIdx == i ? T.text : T.sub)
                            Circle()
                                .fill(groupIdx == i ? T.accent : Color.clear)
                                .frame(width: 5, height: 5)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 4)
        }
    }

    // MARK: 当前大分类下的子分类

    private var kids: some View {
        let kids = groupIdx < groups.count ? groups[groupIdx].children : []
        return Group {
            if kids.isEmpty {
                Hint(text: "这个分类下面还没有小分类")
            } else {
                LazyVGrid(columns: cols3, spacing: 12) {
                    ForEach(kids) { t in
                        kidCell(t)
                    }
                }
            }
        }
    }

    private func kidCell(_ t: TagName) -> some View {
        let tab = PlazaTab(id: t.id, name: t.name)
        let pinned = pins.contains(where: { $0.id == tab.id })
        return Button {
            if editing {
                togglePin(tab)
            } else {
                onPick(tab)
                dismiss()
            }
        } label: {
            HStack(spacing: 5) {
                Text(t.name)
                    .font(.system(size: 15))
                    .foregroundColor(T.text)
                    .lineLimit(1)
                if editing {
                    Image(systemName: pinned ? "minus" : "plus")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(T.sub)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(T.fill, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: 增删

    private func togglePin(_ tab: PlazaTab) {
        if pins.contains(where: { $0.id == tab.id }) {
            removePin(tab)
        } else {
            withAnimation { pins.append(tab) }
            onChange()
        }
    }

    private func removePin(_ tab: PlazaTab) {
        guard tab.id != "0", let i = pins.firstIndex(where: { $0.id == tab.id }) else { return }
        withAnimation { pins.remove(at: i) }
        onChange()
    }
}

/// 「我的分类」长按拖动排序
struct PinDropDelegate: DropDelegate {
    let item: PlazaTab
    @Binding var pins: [PlazaTab]
    @Binding var dragging: PlazaTab?
    var onEnd: () -> Void

    func dropEntered(info: DropInfo) {
        guard let drag = dragging, drag.id != item.id,
              let from = pins.firstIndex(where: { $0.id == drag.id }),
              let to = pins.firstIndex(where: { $0.id == item.id }) else { return }
        withAnimation {
            pins.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        onEnd()
        return true
    }
}

// MARK: - 分类（大分类 → 小分类）

struct TagView: View {
    @State private var groups: [TagGroup] = []
    @State private var sel = 0
    @State private var loading = true

    private let cols = [GridItem(.flexible(), spacing: 10),
                        GridItem(.flexible(), spacing: 10),
                        GridItem(.flexible(), spacing: 10)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if groups.isEmpty {
                    Hint(text: loading ? "加载中…" : "没拉到分类")
                } else {
                    // 一级：大分类
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Array(groups.enumerated()), id: \.element.id) { i, g in
                                Button { sel = i } label: {
                                    Text(g.name)
                                        .font(.system(size: 13, weight: sel == i ? .semibold : .regular))
                                        .foregroundColor(sel == i ? .white : T.dim)
                                        .padding(.horizontal, 15)
                                        .padding(.vertical, 7)
                                        .background(sel == i ? T.accent : T.fill, in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    // 二级：该大分类下的小分类
                    let kids = groups[sel].children
                    HStack(alignment: .firstTextBaseline) {
                        Text(groups[sel].name)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(T.text)
                        Text("\(kids.count) 个分类")
                            .font(.system(size: 11))
                            .foregroundColor(T.sub)
                    }
                    .padding(.horizontal, 16)

                    LazyVGrid(columns: cols, spacing: 10) {
                        ForEach(kids) { t in
                            NavigationLink(destination: TagPlaylistsView(tag: t)) {
                                Text(t.name)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(T.text)
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .kCard(12)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)

                    if kids.isEmpty { Hint(text: "这个分类下面还没有小分类") }
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 156)
        }
        .background(T.bg.ignoresSafeArea())
        .navigationTitle("分类")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if groups.isEmpty {
                Api.shared.playlistTags { list in
                    loading = false
                    groups = list
                }
            }
        }
    }
}

struct TagPlaylistsView: View {
    let tag: TagName
    @State private var tiles: [Tile] = []
    @State private var page = 1
    @State private var loading = false
    @State private var end = false

    private let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: cols, spacing: 18) {
                ForEach(tiles) { t in
                    NavigationLink(destination: PlaylistView(id: t.id, title: t.name)) {
                        TileCard(tile: t)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)

            if tiles.isEmpty {
                Hint(text: loading ? "加载中…" : "这个分类没拉到歌单")
            } else if !end {
                Button { page += 1; load() } label: {
                    Text(loading ? "加载中…" : "加载更多")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(T.accent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
            }
        }
        .background(T.bg.ignoresSafeArea())
        .navigationTitle(tag.name)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if tiles.isEmpty { load() } }
    }

    private func load() {
        guard !loading else { return }
        loading = true
        Api.shared.playlistsByTag(tag.id, page: page, size: 16) { list in
            loading = false
            if list.isEmpty { end = true }
            var seen = Set(tiles.map { $0.id })
            for t in list where !seen.contains(t.id) {
                tiles.append(t)
                seen.insert(t.id)
            }
        }
    }
}
