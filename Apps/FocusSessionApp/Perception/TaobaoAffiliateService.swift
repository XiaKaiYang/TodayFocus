import Foundation
import Combine
import CryptoKit
#if os(macOS)
import AppKit
#endif

/// 淘宝客追踪商品好价与优惠条目模型
public struct TaobaoTrackedDeal: Identifiable, Sendable, Codable, Equatable {
    public let id: String
    public let title: String
    public let shortTitle: String
    public let shopTitle: String
    public let originalPrice: Double
    public let finalPrice: Double
    public let discountDesc: String
    public let couponUrl: String
    public let clickUrl: String
    public let pictUrl: String
    public let commissionRate: String
    public let keyword: String
    public let fetchedAt: Date

    public init(
        id: String,
        title: String,
        shortTitle: String,
        shopTitle: String,
        originalPrice: Double,
        finalPrice: Double,
        discountDesc: String,
        couponUrl: String,
        clickUrl: String,
        pictUrl: String,
        commissionRate: String,
        keyword: String,
        fetchedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.shortTitle = shortTitle
        self.shopTitle = shopTitle
        self.originalPrice = originalPrice
        self.finalPrice = finalPrice
        self.discountDesc = discountDesc
        self.couponUrl = couponUrl
        self.clickUrl = clickUrl
        self.pictUrl = pictUrl
        self.commissionRate = commissionRate
        self.keyword = keyword
        self.fetchedAt = fetchedAt
    }

    /// 获取最佳直达购买/领券链接（自动补全 https 协议头）
    public var bestUrl: String {
        var raw = !couponUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? couponUrl : clickUrl
        raw = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.hasPrefix("//") {
            return "https:" + raw
        } else if !raw.isEmpty && !raw.hasPrefix("http") {
            return "https://" + raw
        }
        return raw
    }

    /// 优惠节省金额
    public var savingAmount: Double {
        return max(0, originalPrice - finalPrice)
    }
}

/// 淘宝客商品物料与好价监控服务（官方 API 直连）
@MainActor
public final class TaobaoAffiliateService: ObservableObject {
    public static let shared = TaobaoAffiliateService()

    // 默认淘宝开放平台推广凭证（需在本地 UserDefaults 或设置中自行配置）
    public static let defaultAppKey = ""
    public static let defaultAppSecret = ""
    public static let defaultAdzoneId = ""
    public static let defaultKeywords: [String] = []

    @Published public private(set) var latestDeals: [TaobaoTrackedDeal] = []
    @Published public private(set) var isFetching: Bool = false
    @Published public private(set) var lastFetchError: String? = nil
    @Published public private(set) var lastFetchedAt: Date? = nil

    private init() {
        loadPersistedDeals()
    }

    public var appKey: String {
        UserDefaults.standard.string(forKey: "TodayFocus.Taobao.AppKey") ?? Self.defaultAppKey
    }

    public var appSecret: String {
        UserDefaults.standard.string(forKey: "TodayFocus.Taobao.AppSecret") ?? Self.defaultAppSecret
    }

    public var adzoneId: String {
        UserDefaults.standard.string(forKey: "TodayFocus.Taobao.AdzoneId") ?? Self.defaultAdzoneId
    }

    public var trackedKeywords: [String] {
        get {
            let list = UserDefaults.standard.stringArray(forKey: "TodayFocus.Taobao.TrackedKeywords") ?? Self.defaultKeywords
            return list.isEmpty ? Self.defaultKeywords : list
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "TodayFocus.Taobao.TrackedKeywords")
        }
    }

    private func loadPersistedDeals() {
        if let data = UserDefaults.standard.data(forKey: "TodayFocus.Taobao.LatestDeals"),
           let decoded = try? JSONDecoder().decode([TaobaoTrackedDeal].self, from: data),
           !decoded.isEmpty {
            self.latestDeals = decoded
        } else {
            self.latestDeals = []
        }
        if let timeVal = UserDefaults.standard.object(forKey: "TodayFocus.Taobao.LastFetchedAt") as? Date {
            self.lastFetchedAt = timeVal
        }
    }

    /// 持久化已监控的商品优惠列表
    private func persistDeals(_ deals: [TaobaoTrackedDeal]) {
        self.latestDeals = deals
        self.lastFetchedAt = Date()
        UserDefaults.standard.set(self.lastFetchedAt, forKey: "TodayFocus.Taobao.LastFetchedAt")
        if let data = try? JSONEncoder().encode(deals) {
            UserDefaults.standard.set(data, forKey: "TodayFocus.Taobao.LatestDeals")
        }
    }

    /// 执行淘宝客商品物料检索与优惠监控
    @discardableResult
    public func checkTrackedDeals(force: Bool = false) async -> [TaobaoTrackedDeal] {
        guard !appKey.isEmpty, !appSecret.isEmpty, !adzoneId.isEmpty, !trackedKeywords.isEmpty else {
            return latestDeals
        }
        // 若最近 10 分钟内已检索过且未强制刷新，直接返回缓存
        if !force, let last = lastFetchedAt, Date().timeIntervalSince(last) < 600, !latestDeals.isEmpty {
            return latestDeals
        }

        self.isFetching = true
        self.lastFetchError = nil
        defer { self.isFetching = false }

        var collected: [TaobaoTrackedDeal] = []

        for kw in trackedKeywords {
            let deals = await fetchDealsForKeyword(kw)
            collected.append(contentsOf: deals)
        }

        if !collected.isEmpty {
            // 排序策略：官方旗舰店优先，其次按到手价格从低到高排列
            let sorted = collected.sorted { a, b in
                let aIsOfficial = a.shopTitle.contains("旗舰")
                let bIsOfficial = b.shopTitle.contains("旗舰")
                if aIsOfficial && !bIsOfficial { return true }
                if !aIsOfficial && bIsOfficial { return false }
                return a.finalPrice < b.finalPrice
            }
            persistDeals(sorted)
            return sorted
        } else {
            return latestDeals
        }
    }

    /// 单个关键词调用 27939 升级版物料接口（支持多网关平滑容灾）
    private func fetchDealsForKeyword(_ keyword: String) async -> [TaobaoTrackedDeal] {
        let candidateGateways = [
            "http://gw.api.taobao.com/router/rest",
            "https://eco.taobao.com/router/rest"
        ]

        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        dateFormatter.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? TimeZone.current
        let timestamp = dateFormatter.string(from: Date())

        var params: [String: String] = [
            "method": "taobao.tbk.dg.material.optional.upgrade",
            "app_key": appKey,
            "timestamp": timestamp,
            "format": "json",
            "v": "2.0",
            "sign_method": "md5",
            "adzone_id": adzoneId,
            "q": keyword,
            "page_size": "5",
            "page_no": "1"
        ]

        // 签名计算：MD5(secret + key1val1key2val2... + secret)
        let sortedKeys = params.keys.sorted()
        var signRaw = appSecret
        for k in sortedKeys {
            signRaw += "\(k)\(params[k]!)"
        }
        signRaw += appSecret

        let digest = Insecure.MD5.hash(data: signRaw.data(using: .utf8) ?? Data())
        let signature = digest.map { String(format: "%02X", $0) }.joined()
        params["sign"] = signature

        let bodyString = params.map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? $0.value)" }.joined(separator: "&")
        guard let bodyData = bodyString.data(using: .utf8) else { return [] }

        for gateway in candidateGateways {
            guard let url = URL(string: gateway) else { continue }
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/x-www-form-urlencoded;charset=utf-8", forHTTPHeaderField: "Content-Type")
            request.httpBody = bodyData
            request.timeoutInterval = 8.0

            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
                    continue
                }

                guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let respDict = json["tbk_dg_material_optional_upgrade_response"] as? [String: Any],
                      let resultList = respDict["result_list"] as? [String: Any],
                      let mapData = resultList["map_data"] as? [[String: Any]] else {
                    continue
                }

                var deals: [TaobaoTrackedDeal] = []

                for item in mapData {
                    let itemId = item["item_id"] as? String ?? UUID().uuidString
                    let basic = item["item_basic_info"] as? [String: Any] ?? [:]
                    let title = basic["title"] as? String ?? ""
                    let shortTitle = basic["short_title"] as? String ?? ""
                    let shopTitle = basic["shop_title"] as? String ?? ""
                    let pictUrl = basic["pict_url"] as? String ?? ""

                    let priceInfo = item["price_promotion_info"] as? [String: Any] ?? [:]
                    let finalPriceStr = priceInfo["final_promotion_price"] as? String ?? "0"
                    let reservePriceStr = priceInfo["reserve_price"] as? String ?? finalPriceStr
                    let finalPrice = Double(finalPriceStr) ?? 0.0
                    let originalPrice = Double(reservePriceStr) ?? finalPrice

                    // 提取优惠说明
                    var discountDesc = ""
                    if let pathList = priceInfo["final_promotion_path_list"] as? [String: Any],
                       let pathMap = pathList["final_promotion_path_map_data"] as? [[String: Any]],
                       let firstPromo = pathMap.first {
                        let desc = firstPromo["promotion_desc"] as? String ?? ""
                        let pTitle = firstPromo["promotion_title"] as? String ?? ""
                        discountDesc = !desc.isEmpty ? desc : pTitle
                    }

                    let pubInfo = item["publish_info"] as? [String: Any] ?? [:]
                    let clickUrl = pubInfo["click_url"] as? String ?? ""
                    let couponUrl = pubInfo["coupon_share_url"] as? String ?? ""
                    let incomeInfo = pubInfo["income_info"] as? [String: Any] ?? [:]
                    let commissionRate = incomeInfo["commission_rate"] as? String ?? ""

                    let deal = TaobaoTrackedDeal(
                        id: itemId,
                        title: title,
                        shortTitle: shortTitle,
                        shopTitle: shopTitle,
                        originalPrice: originalPrice,
                        finalPrice: finalPrice,
                        discountDesc: discountDesc,
                        couponUrl: couponUrl,
                        clickUrl: clickUrl,
                        pictUrl: pictUrl,
                        commissionRate: commissionRate,
                        keyword: keyword
                    )
                    deals.append(deal)
                }

                if !deals.isEmpty {
                    return deals
                }
            } catch {
                self.lastFetchError = error.localizedDescription
                continue
            }
        }

        return []
    }

    /// 为参谋晨间/夜间扫描准备结构化上下文简报
    public func briefingContextSummary() -> String {
        guard !latestDeals.isEmpty else {
            return "【好价监控】暂未配置淘宝客 API 凭证或追踪关键词。"
        }

        var lines: [String] = ["【电商好价与囤货监控（淘宝客真实物料接口感知）】"]
        for deal in latestDeals.prefix(3) {
            let title = deal.shortTitle.isEmpty ? deal.title : deal.shortTitle
            var pricePart = "现到手价 ¥\(String(format: "%.2f", deal.finalPrice))"
            if deal.originalPrice > deal.finalPrice {
                pricePart += "（原价 ¥\(String(format: "%.2f", deal.originalPrice))，立省 ¥\(String(format: "%.2f", deal.savingAmount))）"
            }
            let promoPart = deal.discountDesc.isEmpty ? "" : " · 优惠：\(deal.discountDesc)"
            lines.append("- [\(deal.keyword)] \(deal.shopTitle) · \(title): \(pricePart)\(promoPart)")
        }
        lines.append("优惠与领券直达链接已就绪，当用户需要时可通过子卡片一键直达。")
        return lines.joined(separator: "\n")
    }

    /// 确保当监控到降价或优惠活动时，必然以独立子卡片的形式展示在简报面板中
    @discardableResult
    @MainActor
    public func ensureDealCardIfNeeded(in cards: inout [AIBriefingFeedCard]) -> Bool {
        guard let bestDeal = latestDeals.first else {
            return false
        }

        // 检查是否已有好价相关的子卡片
        let alreadyHasDealCard = cards.contains { card in
            card.categoryBadge.localizedCaseInsensitiveContains("好价") ||
            card.categoryBadge.localizedCaseInsensitiveContains("优惠") ||
            card.actionType == "open_taobao_deal"
        }

        if !alreadyHasDealCard {
            let displayTitle = bestDeal.shortTitle.isEmpty ? bestDeal.title : bestDeal.shortTitle
            let originalText = bestDeal.originalPrice > 0 ? "原价 ¥\(String(format: "%.0f", bestDeal.originalPrice))" : ""
            let promoDesc = bestDeal.discountDesc.isEmpty ? "限时优惠" : bestDeal.discountDesc

            let dealCard = AIBriefingFeedCard(
                kind: .checklist,
                categoryBadge: "好价雷达 · \(bestDeal.keyword)",
                categoryIcon: "cart.fill",
                categoryThemeColor: "amber",
                title: "\(displayTitle) · \(promoDesc)",
                actionButtonText: "查看优惠 / 领券购买",
                actionType: "open_taobao_deal",
                cardDescription: "实时监控到「\(bestDeal.shopTitle)」正在进行\(promoDesc)活动，到手价 ¥\(String(format: "%.2f", bestDeal.finalPrice))\(originalText.isEmpty ? "" : "（\(originalText)）")。",
                checklistItems: [
                    AIChecklistItem(
                        title: displayTitle,
                        tag: "到手 ¥\(String(format: "%.2f", bestDeal.finalPrice))",
                        tagColor: "emerald",
                        description: "店铺：\(bestDeal.shopTitle) | \(promoDesc) | 点击卡片下方按钮直达优惠页面"
                    )
                ]
            )

            // 插入在合适位置（若有其他卡片，放在第二位或最后，保证核心主线第一，好价第二）
            let insertIndex = min(1, cards.count)
            cards.insert(dealCard, at: insertIndex)
            return true
        }

        return false
    }

    /// 一键在系统默认浏览器中打开最优惠的商品/优惠券链接
    @MainActor
    public func openBestDeal() {
        guard let deal = latestDeals.first else { return }
        let target = deal.bestUrl
        #if os(macOS)
        if let url = URL(string: target), !target.isEmpty {
            NSWorkspace.shared.open(url)
        }
        #endif
    }
}
