import Foundation
import Combine

// MARK: - 鉴权（登录后从抓包/cURL 里解析，或由 WebView hook 写入）

struct Auth: Codable {
    var token: String = ""
    var cookie: String = ""
    var userAgent: String = Auth.defaultUA

    static let defaultUA = "Mozilla/5.0 (iPhone; CPU iPhone OS 16_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 MicroMessenger/8.0.44(0x18002c2c) NetType/WIFI Language/zh_CN miniProgram/wx70c418a86bc52a9f"

    var isLogged: Bool { !token.isEmpty }
}

// MARK: - 网关常量
enum GW {
    static let host = "https://crld.caiyicloud.com"
    static let merchantId = "6942616f50ef5900011a1d2e"
    static let appId = "wx70c418a86bc52a9f"
    static let siteId = "6a4213e529259500017a12a3"
    static let cityId = "BL1132"
    static let ver = "4.71.9"

    static func common() -> [String: String] {
        ["currency": "CNY", "lang": "zh", "terminalSrc": "WEIXIN_MINI",
         "utcOffset": "480", "ver": ver, "src": "weixin_mini",
         "merchantId": merchantId, "appId": appId,
         "siteId": siteId, "cityId": cityId]
    }
}

// MARK: - 模型
struct ShowItem: Identifiable, Hashable {
    let id: String          // showId
    let name: String
    let status: String
    let price: String
    let date: String
}

struct SessionItem: Identifiable, Hashable {
    let id: String          // bizShowSessionId
    let name: String
    let limit: Int
}

struct SeatPlan: Identifiable, Hashable {
    let id: String          // seatPlanId == skuId
    let name: String
    let price: Double
    let canBuy: Int
    let stopSale: Bool
    let limitation: Int
}

struct Audience: Identifiable, Hashable {
    let id: String
    let name: String
    let age: Int
}

// MARK: - 全局状态
final class AppStore: ObservableObject {
    static let shared = AppStore()

    @Published var auth = Auth()
    @Published var logs: [String] = []
    @Published var show: ShowItem?
    @Published var sessions: [SessionItem] = []
    @Published var session: SessionItem?
    @Published var plans: [SeatPlan] = []
    @Published var audiences: [Audience] = []
    @Published var threshold: Int = 1
    @Published var intervalMs: Int = 1000
    @Published var autoOrder = false
    @Published var running = false
    @Published var lastOrderResult: String = ""

    private init() { load() }

    func log(_ s: String) {
        let line = "[\(Self.hm())] \(s)"
        DispatchQueue.main.async {
            self.logs.append(line)
            if self.logs.count > 300 { self.logs.removeFirst(100) }
        }
    }

    static func hm() -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f.string(from: Date())
    }

    // 持久化
    func save() {
        if let d = try? JSONEncoder().encode(auth) {
            UserDefaults.standard.set(d, forKey: "auth")
        }
    }

    private func load() {
        if let d = UserDefaults.standard.data(forKey: "auth"),
           let a = try? JSONDecoder().decode(Auth.self, from: d) {
            auth = a
        }
    }

    /// 从 cURL / 原始请求里解析 access-token 与 cookie（视频里「HTTP & HAR 工具」同款能力）
    func importCurl(_ text: String) -> Bool {
        var token = ""
        var cookie = ""

        if let r = text.range(of: "access-token:", options: .caseInsensitive) {
            let rest = text[r.upperBound...]
            token = rest.split(whereSeparator: { $0 == "\n" || $0 == "\r" })
                .first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        }
        if token.isEmpty, let r = text.range(of: "access-token=", options: .caseInsensitive) {
            token = String(text[r.upperBound...].prefix(1200))
            token = token.split(separator: "&").first.map(String.init) ?? token
        }
        if let r = text.range(of: "Cookie:", options: .caseInsensitive) {
            let rest = text[r.upperBound...]
            cookie = rest.split(whereSeparator: { $0 == "\n" || $0 == "\r" })
                .first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        }
        if token.isEmpty { return false }
        auth.token = token
        if !cookie.isEmpty { auth.cookie = cookie }
        save()
        log("登录成功，token 已保存（\(token.count) 字符）")
        return true
    }
}
