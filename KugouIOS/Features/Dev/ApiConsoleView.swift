import SwiftUI

// MARK: - API 控制台
// 上游 KuGouMusicApi 的 254 个公开路由全部列在这里，点开就能带参数发请求、看原始返回。
// 目的：接口不是「只写了封装没用上」，而是每一个都能在 App 里当场验证。

struct ApiConsoleView: View {
    @State private var filter = ""
    @State private var picked: ApiEndpoint?
    @State private var expanded: Set<String> = []

    private var groups: [String] {
        let q = filter.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return ApiCatalog.groups }
        return ApiCatalog.groups.filter { g in
            g.contains(q) || ApiCatalog.endpoints(in: g).contains { $0.path.lowercased().contains(q) }
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                summary
                searchField
                ForEach(groups, id: \.self) { g in groupCard(g) }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
        .background(T.bg.ignoresSafeArea())
        .kNav("API 控制台")
        .sheet(item: $picked) { ep in
            ApiRunnerView(endpoint: ep)
        }
    }

    private var summary: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(ApiCatalog.count)")
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                    .foregroundColor(T.text)
                Text("个上游接口已接入")
                    .font(.system(size: 12))
                    .foregroundColor(T.sub)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 3) {
                Text("\(ApiCatalog.groups.count)")
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                    .foregroundColor(T.accent)
                Text("个分组")
                    .font(.system(size: 12))
                    .foregroundColor(T.sub)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kCard(18)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13))
                .foregroundColor(T.sub)
            TextField("搜接口，如 artist / lyric / rank", text: $filter)
                .font(.system(size: 14))
                .foregroundColor(T.text)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if !filter.isEmpty {
                Button { filter = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundColor(T.sub)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 13)
        .frame(height: 44)
        .background(T.fill, in: RoundedRectangle(cornerRadius: T.r.chip, style: .continuous))
    }

    private func groupCard(_ g: String) -> some View {
        let list = ApiCatalog.endpoints(in: g)
        let on = expanded.contains(g) || !filter.isEmpty
        return VStack(spacing: 0) {
            Button {
                if expanded.contains(g) { expanded.remove(g) } else { expanded.insert(g) }
            } label: {
                HStack(spacing: 10) {
                    Text("/\(g)")
                        .font(.system(size: 14, weight: .semibold, design: .monospaced))
                        .foregroundColor(T.text)
                    Text("\(list.count)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(T.accent)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(T.accentSoft, in: Capsule())
                    Spacer(minLength: 0)
                    Image(systemName: on ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(T.sub)
                }
                .padding(.horizontal, 14)
                .frame(height: 46)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if on {
                Divider().background(T.line)
                VStack(spacing: 0) {
                    ForEach(list) { ep in
                        Button { picked = ep } label: {
                            HStack(spacing: 10) {
                                Text(ep.path)
                                    .font(.system(size: 12.5, design: .monospaced))
                                    .foregroundColor(T.dim)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                                Image(systemName: "play.circle")
                                    .font(.system(size: 14))
                                    .foregroundColor(T.accent)
                            }
                            .padding(.horizontal, 14)
                            .frame(height: 38)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .kCard(16)
    }
}

// MARK: - 单个接口的调试面板

struct ApiRunnerView: View {
    let endpoint: ApiEndpoint

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var output = "填好参数后点「发送请求」"
    @State private var running = false
    @State private var status = ""

    var body: some View {
        NavigationView {
            VStack(alignment: .leading, spacing: 12) {
                Text(endpoint.path)
                    .font(.system(size: 15, weight: .semibold, design: .monospaced))
                    .foregroundColor(T.text)
                    .textSelection(.enabled)

                HStack(spacing: 8) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 12))
                        .foregroundColor(T.sub)
                    TextField("参数，如 keywords=周杰伦&page=1", text: $query)
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundColor(T.text)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                }
                .padding(.horizontal, 12)
                .frame(height: 42)
                .background(T.fill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                Button(action: run) {
                    HStack(spacing: 6) {
                        if running { ProgressView().tint(.white) }
                        Text(running ? "请求中…" : "发送请求")
                            .font(.system(size: 14, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(T.accent, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(running)

                if !status.isEmpty {
                    Text(status)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(status.hasPrefix("200") ? T.accent : Color(hex: 0xFF6B6B))
                }

                ScrollView {
                    Text(output)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(T.dim)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                }
                .background(T.cardSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .padding(16)
            .background(T.bg.ignoresSafeArea())
            .kNav("调试")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { dismiss() } label: {
                        Text("关闭")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(T.dim)
                            .padding(.horizontal, 13)
                            .frame(height: 30)
                            .background(T.fill, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func run() {
        running = true
        output = "…"
        var params: [String: String] = [:]
        for pair in query.split(separator: "&") {
            let kv = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard kv.count == 2 else { continue }
            params[String(kv[0])] = String(kv[1])
        }
        Api.shared.get(endpoint.path, params) { o in
            running = false
            guard let o = o else {
                status = "无数据 / 请求失败"
                output = "接口没有返回可解析的 JSON，检查参数或换登录态再试。"
                return
            }
            status = "200 OK · \(o.count) 个顶层字段"
            if let data = try? JSONSerialization.data(withJSONObject: o.mapValues { $0 }, options: [.prettyPrinted, .sortedKeys]),
               let text = String(data: data, encoding: .utf8) {
                output = String(text.prefix(20000))
            } else {
                output = "\(o)"
            }
        }
    }
}
