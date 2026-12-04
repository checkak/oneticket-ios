import SwiftUI

// MARK: - 监控中心：轮询票档库存，达标自动下单
struct MonitorView: View {
    @EnvironmentObject var store: AppStore
    @State private var timer: Timer?

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("当前任务")) {
                    Text(store.show?.name ?? "未选择演出（先去首页双击）")
                        .font(.subheadline)
                    Text(store.session?.name ?? "未选择场次").font(.caption)
                        .foregroundColor(.secondary)
                }

                Section(header: Text("参数")) {
                    Stepper("库存阈值：\(store.threshold)", value: $store.threshold, in: 1...10)
                    HStack {
                        Text("间隔(ms)")
                        TextField("1000", value: $store.intervalMs, format: .number)
                            .keyboardType(.numberPad)
                    }
                    Toggle("自动下单", isOn: $store.autoOrder)
                }

                Section {
                    Button(store.running ? "■ 停止监控" : "▶ 启动监控") { toggle() }
                        .foregroundColor(store.running ? .red : .green)
                    if !store.lastOrderResult.isEmpty {
                        Text(store.lastOrderResult).font(.footnote)
                    }
                }

                Section(header: Text("实时日志")) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(store.logs.suffix(80), id: \.self) { l in
                                Text(l).font(.system(size: 10, design: .monospaced))
                            }
                        }
                    }.frame(height: 240)
                }
            }
            .navigationTitle("监控中心")
        }
    }

    func toggle() {
        if store.running {
            store.running = false
            timer?.invalidate(); timer = nil
            store.log("监控已停止")
            return
        }
        guard let show = store.show, let s = store.session else {
            store.log("先选演出和场次")
            return
        }
        store.running = true
        store.log("监控已启动（间隔 \(store.intervalMs)ms 阈值 \(store.threshold)）")
        let iv = max(Double(store.intervalMs) / 1000.0, 0.5)
        timer = Timer.scheduledTimer(withTimeInterval: iv, repeats: true) { _ in
            Task { await poll(show.id, s.id) }
        }
    }

    func poll(_ showId: String, _ sessionId: String) async {
        guard store.running else { return }
        do {
            let plans = try await API.shared.seatPlans(showId, sessionId)
            store.plans = plans
            for p in plans where p.canBuy >= store.threshold && !p.stopSale {
                store.log("\(p.name) 可购 \(p.canBuy) 张，提交订单...")
                if store.autoOrder {
                    let (code, body) = try await API.shared.createOrder(
                        showId: showId, sessionId: sessionId, skuId: p.id,
                        price: p.price, qty: store.threshold)
                    if code == 200 {
                        store.lastOrderResult = "✅ 下单成功，去小程序付款"
                        store.log("✅ 下单成功 \(body.prefix(60))")
                        store.running = false
                        timer?.invalidate(); timer = nil
                    } else {
                        store.lastOrderResult = "⚠️ 风控 \(code) \(body.prefix(20))"
                        store.log("⚠️ 提交被拦 \(code) \(body.prefix(20))，回库存监控")
                    }
                }
                return
            }
        } catch {
            store.log("轮询失败 \(error.localizedDescription)")
        }
    }
}
