import Foundation

// MARK: - 网关客户端（与电脑端 yipiaoda.py 完全一致的接口）
final class API {
    static let shared = API()
    private let store = AppStore.shared

    private func request(_ path: String, method: String = "GET",
                         params: [String: String] = [:],
                         body: [String: Any]? = nil) async throws -> Any {
        var comps = URLComponents(string: GW.host + path)!
        var q = GW.common()
        params.forEach { q[$0.key] = $0.value }
        comps.queryItems = q.map { URLQueryItem(name: $0.key, value: $0.value) }

        var req = URLRequest(url: comps.url!)
        req.httpMethod = method
        req.timeoutInterval = 12
        req.setValue(store.auth.userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue(store.auth.token, forHTTPHeaderField: "access-token")
        if !store.auth.cookie.isEmpty {
            req.setValue(store.auth.cookie, forHTTPHeaderField: "Cookie")
        }
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.setValue("https://servicewechat.com/wx70c418a86bc52a9f/39/page-frame.html",
                     forHTTPHeaderField: "referer")
        if let body = body {
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }

        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode != 200 {
            throw NSError(domain: "API", code: http.statusCode,
                          userInfo: [NSLocalizedDescriptionKey:
                                     "HTTP \(http.statusCode) \(String(data: data, encoding: .utf8)?.prefix(80) ?? "")"])
        }
        return try JSONSerialization.jsonObject(with: data)
    }

    // 搜索
    func search(_ kw: String) async throws -> [ShowItem] {
        let j = try await request("/cyy_gatewayapi/home/pub/v3/show_list/search",
                                  params: ["keyword": kw, "length": "20", "offset": "0",
                                           "pageType": "SEARCH_PAGE",
                                           "backendCategoryCode": "ALL"]) as? [String: Any]
        let arr = ((j?["data"] as? [String: Any])?["searchData"] as? [[String: Any]]) ?? []
        return arr.map {
            ShowItem(id: $0["showId"] as? String ?? "",
                     name: $0["showName"] as? String ?? "",
                     status: $0["showStatus"] as? String ?? "",
                     price: ((($0["minOriginalPriceVO"] as? [String: Any])?["yuanNum"]) as? String) ?? "",
                     date: $0["showDate"] as? String ?? "")
        }
    }

    // 场次
    func sessions(_ showId: String) async throws -> [SessionItem] {
        let j = try await request("/cyy_gatewayapi/show/pub/v5/show/\(showId)/sessions",
                                  params: ["source": "FROM_QUICK_ORDER"]) as? [String: Any]
        let arr = (j?["data"] as? [[String: Any]]) ?? []
        return arr.map {
            SessionItem(id: $0["bizShowSessionId"] as? String ?? "",
                        name: $0["sessionName"] as? String ?? "",
                        limit: $0["limitation"] as? Int ?? 0)
        }
    }

    // 票档（含库存 canBuyCount）
    func seatPlans(_ showId: String, _ sessionId: String) async throws -> [SeatPlan] {
        let j = try await request("/cyy_gatewayapi/show/pub/v5/show/\(showId)/session/\(sessionId)/seat_plans",
                                  params: ["source": "FROM_QUICK_ORDER"]) as? [String: Any]
        let arr = ((j?["data"] as? [String: Any])?["seatPlans"] as? [[String: Any]]) ?? []
        return arr.map {
            SeatPlan(id: $0["seatPlanId"] as? String ?? "",
                     name: $0["seatPlanName"] as? String ?? "",
                     price: $0["originalPrice"] as? Double ?? 0,
                     canBuy: $0["canBuyCount"] as? Int ?? 0,
                     stopSale: $0["isStopSale"] as? Bool ?? false,
                     limitation: $0["limitation"] as? Int ?? 0)
        }
    }

    // 观演人
    func audiences() async throws -> [Audience] {
        let j = try await request("/cyy_gatewayapi/user/buyer/v3/user_audiences",
                                  params: ["length": "20", "offset": "0"]) as? [String: Any]
        let arr = (j?["data"] as? [[String: Any]]) ?? []
        return arr.map {
            Audience(id: $0["id"] as? String ?? "",
                     name: $0["name"] as? String ?? "",
                     age: $0["age"] as? Int ?? 0)
        }
    }

    // 提交订单（469/DWTL = 风控）
    func createOrder(showId: String, sessionId: String, skuId: String,
                     price: Double, qty: Int, audienceId: String = "") async throws -> (Int, String) {
        let p = String(format: "%.2f", price)
        let body: [String: Any] = [
            "src": "weixin_mini", "merchantId": GW.merchantId, "ver": GW.ver,
            "appId": GW.appId, "addressParam": [:],
            "locationParam": ["locationCityId": GW.cityId, "bsCityId": GW.cityId],
            "paymentParam": ["totalAmount": p, "payAmount": p],
            "priceItemParams": [[
                "applyTickets": [], "priceItemName": "票款总额", "priceItemVal": p,
                "priceItemType": "TICKET_FEE", "priceItemSpecies": "SEAT_PLAN",
                "direction": "INCREASE", "priceDisplay": "¥\(Int(price))"]],
            "orders": [[
                "items": [[
                    "sku": ["skuId": skuId, "skuType": "SINGLE", "ticketPrice": p,
                            "qty": qty,
                            "ticketItems": [["id": "", "groupId": "default",
                                             "audienceId": audienceId]]],
                    "spu": ["showId": showId, "sessionId": sessionId,
                            "promotionVersionHash": "EMPTY_PROMOTION_HASH",
                            "addPromoVersionHash": "EMPTY_PROMOTION_HASH"],
                    "deliverMethod": "E_TICKET"]],
                "priorityId": "", "sourceOrderId": "", "addPurchasePromotionId": "",
                "scene": "NORMAL", "exchangeRate": 1, "clientCurrency": "CNY",
                "many2OneAudience": [:], "orderSource": "COMMON", "groupId": "default"]],
            "scene": "NORMAL", "clientCurrency": "CNY", "orderFrom": "DEFAULT"] as [String: Any]

        var comps = URLComponents(string: GW.host + "/cyy_gatewayapi/trade/buyer/order/cart/v1/create_order")!
        comps.queryItems = GW.common().map { URLQueryItem(name: $0.key, value: $0.value) }
        var req = URLRequest(url: comps.url!)
        req.httpMethod = "POST"
        req.timeoutInterval = 12
        req.setValue(store.auth.userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue(store.auth.token, forHTTPHeaderField: "access-token")
        req.setValue(store.auth.cookie, forHTTPHeaderField: "Cookie")
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        return (code, String(data: data, encoding: .utf8) ?? "")
    }
}
