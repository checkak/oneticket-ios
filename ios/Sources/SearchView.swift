import SwiftUI

// MARK: - 首页：搜索演出 → 场次 → 票档（含库存）
struct SearchView: View {
    @EnvironmentObject var store: AppStore
    @State private var keyword = "音乐会"
    @State private var results: [ShowItem] = []
    @State private var loading = false

    var body: some View {
        NavigationView {
            List {
                if !store.auth.isLogged {
                    Section {
                        Text("还没登录，先去「登录」页导入 token").foregroundColor(.orange)
                    }
                }
                Section {
                    HStack {
                        TextField("搜索演出/艺人", text: $keyword)
                        Button("搜索") { Task { await doSearch() } }
                    }
                }
                Section(header: Text("搜索结果")) {
                    ForEach(results) { r in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(r.name).font(.subheadline).bold()
                            HStack {
                                Text(r.status).font(.caption)
                                    .foregroundColor(r.status == "ONSALE" ? .green : .gray)
                                Text("¥\(r.price)").font(.caption)
                                Text(r.date).font(.caption).foregroundColor(.secondary)
                            }
                        }
                        .onTapGesture { Task { await load(r) } }
                    }
                }
                if let s = store.show {
                    Section(header: Text("场次")) {
                        ForEach(store.sessions) { se in
                            HStack {
                                Text(se.name)
                                Spacer()
                                Text("限购\(se.limit)").font(.caption).foregroundColor(.secondary)
                            }
                            .contentShape(Rectangle())
                            .onTapGesture { Task { await loadPlans(se) } }
                        }
                    }
                    Section(header: Text("票档 / 可购数量")) {
                        ForEach(store.plans) { p in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(p.name).font(.subheadline)
                                    Text(p.id).font(.system(size: 9, design: .monospaced))
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                Text("可购\(p.canBuy)")
                                    .foregroundColor(p.canBuy > 0 ? .green : .red)
                            }
                        }
                    }
                }
            }
            .navigationTitle("壹票达助手")
            .overlay(loading ? ProgressView() : nil)
        }
    }

    func doSearch() async {
        loading = true
        defer { loading = false }
        do {
            results = try await API.shared.search(keyword)
            store.log("搜索「\(keyword)」得到 \(results.count) 条")
        } catch { store.log("搜索失败 \(error.localizedDescription)") }
    }

    func load(_ show: ShowItem) async {
        store.show = show
        store.plans = []
        do {
            store.sessions = try await API.shared.sessions(show.id)
            store.audiences = (try? await API.shared.audiences()) ?? []
            store.log("加载 \(show.name.prefix(20)) 场次 \(store.sessions.count) 个")
            if let first = store.sessions.first { await loadPlans(first) }
        } catch { store.log("加载场次失败 \(error.localizedDescription)") }
    }

    func loadPlans(_ s: SessionItem) async {
        store.session = s
        guard let show = store.show else { return }
        do {
            store.plans = try await API.shared.seatPlans(show.id, s.id)
            store.log("\(s.name) 票档 \(store.plans.count) 个")
        } catch { store.log("票档失败 \(error.localizedDescription)") }
    }
}
