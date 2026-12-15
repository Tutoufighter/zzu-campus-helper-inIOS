import Foundation

private struct RawMapWebShop: Decodable {
    let name: String?
    let address: String?
    let price: Int?
    let tag: String?
}

enum MapShopImporter {
    static func amapSearchUrl(campus: ZzuCampus = .main) -> String {
        let encoded = campus.amapKeyword.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        return "https://ditu.amap.com/search?query=\(encoded)"
    }

    static func baiduSearchUrl(campus: ZzuCampus = .main) -> String {
        let encoded = campus.baiduKeyword.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        return "https://map.baidu.com/mobile/webapp/search/search/qt=s&wd=\(encoded)/"
    }

    /// 方式 A：通过 OpenStreetMap Overpass API 实时拉取郑州大学指定校区及周边真实餐饮 POI（无需 API Key）
    static func fetchRealShopsFromOsm(
        radiusMeters: Int = 2200,
        campus: ZzuCampus = .main
    ) async throws -> [CanteenSpot] {
        let centerLat = campus.lat
        let centerLon = campus.lon
        let query = """
        [out:json][timeout:18];
        (
          node["amenity"~"restaurant|fast_food|cafe|food_court|ice_cream|bubble_tea"](around:\(radiusMeters),\(centerLat),\(centerLon));
          way["amenity"~"restaurant|fast_food|cafe|food_court"](around:\(radiusMeters),\(centerLat),\(centerLon));
          node["shop"~"bakery|beverages|tea|coffee|pastry"](around:\(radiusMeters),\(centerLat),\(centerLon));
        );
        out center tags 60;
        """

        let endpoints = [
            "https://overpass-api.de/api/interpreter",
            "https://overpass.kumi.systems/api/interpreter",
        ]

        var responseData: Data?
        var lastError: Error?
        let encodedQuery = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query

        for endpoint in endpoints {
            guard let url = URL(string: endpoint) else { continue }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 18
            req.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
            req.setValue("ZzuCampusHelper-iOS/2.1", forHTTPHeaderField: "User-Agent")
            req.httpBody = "data=\(encodedQuery)".data(using: .utf8)

            do {
                let (data, resp) = try await URLSession.shared.data(for: req)
                if let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                    responseData = data
                    break
                }
            } catch {
                lastError = error
            }
        }

        guard let data = responseData else {
            throw lastError ?? NSError(domain: "MapShopImporter", code: -1, userInfo: [NSLocalizedDescriptionKey: "地图服务暂时不可用，可尝试「内置地图网页抓店」"])
        }

        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let elements = root["elements"] as? [[String: Any]] else {
            return []
        }

        var spots: [CanteenSpot] = []
        var seenNames = Set<String>()
        for obj in elements {
            guard let tags = obj["tags"] as? [String: Any] else { continue }
            let rawName = (tags["name:zh"] as? String) ?? (tags["name"] as? String) ?? ""
            let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, !seenNames.contains(name) else { continue }
            seenNames.insert(name)

            let centerObj = obj["center"] as? [String: Any]
            let lat = (obj["lat"] as? Double) ?? (centerObj?["lat"] as? Double) ?? centerLat
            let lon = (obj["lon"] as? Double) ?? (centerObj?["lon"] as? Double) ?? centerLon

            let distanceM = haversineMeters(lat1: centerLat, lon1: centerLon, lat2: lat, lon2: lon)
            let amenity = (tags["amenity"] as? String) ?? ""
            let shop = (tags["shop"] as? String) ?? ""
            let cuisine = (tags["cuisine"] as? String) ?? ""
            let address = (tags["addr:street"] as? String) ?? (tags["addr:full"] as? String) ?? ""

            let area = inferZzuArea(campus: campus, name: name, address: address, distanceMeters: distanceM)
            let (dishHint, estPrice) = inferCategoryAndPrice(amenity: amenity, shop: shop, cuisine: cuisine, name: name)
            let distText = distanceM < 1000
                ? "距\(campus.label)中心约 \(distanceM)m"
                : String(format: "距%@中心约 %.1fkm", campus.label, Double(distanceM) / 1000.0)
            let locParts = [address.isEmpty ? nil : address, distText, "来自实时地图"].compactMap { $0 }

            spots.append(CanteenSpot(
                id: "osm_\(UUID().uuidString)",
                name: name,
                area: area,
                signatureDishes: dishHint,
                avgPrice: estPrice,
                locationHint: locParts.joined(separator: " · "),
                isCustom: true,
                campus: area.campus
            ))
        }
        return spots
    }

    /// 方式 B：通过用户个人高德 Web 服务 API Key 拉取周边真实餐饮 POI
    static func fetchRealShopsFromAmapKey(
        amapWebKey: String,
        keyword: String = "美食",
        radiusMeters: Int = 2000,
        campus: ZzuCampus = .main
    ) async throws -> [CanteenSpot] {
        let key = amapWebKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            throw NSError(domain: "MapShopImporter", code: -2, userInfo: [NSLocalizedDescriptionKey: "请先填写高德 Web 服务 API Key"])
        }
        let kw = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        let encodedKw = (kw.isEmpty ? "美食" : kw).addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "美食"
        let urlStr = "https://restapi.amap.com/v3/place/around?key=\(key)&location=\(campus.lon),\(campus.lat)&keywords=\(encodedKw)&types=050000&radius=\(radiusMeters)&offset=25&page=1&extensions=all"
        guard let url = URL(string: urlStr) else { return [] }

        let (data, _) = try await URLSession.shared.data(from: url)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        let status = root["status"] as? String
        if status != "1" {
            let info = (root["info"] as? String) ?? "请求失败"
            throw NSError(domain: "MapShopImporter", code: -3, userInfo: [NSLocalizedDescriptionKey: "高德接口返回错误：\(info)"])
        }
        guard let pois = root["pois"] as? [[String: Any]] else { return [] }

        var spots: [CanteenSpot] = []
        var seen = Set<String>()
        for p in pois {
            let name = ((p["name"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, !seen.contains(name) else { continue }
            seen.insert(name)

            let address = (p["address"] as? String) ?? ""
            let typeStr = ((p["type"] as? String) ?? "").split(separator: ";").last.map(String.init) ?? ""
            let distM = Int((p["distance"] as? String) ?? "") ?? 800
            let bizExt = p["biz_ext"] as? [String: Any]
            let costStr = bizExt?["cost"] as? String
            let costInt = costStr.flatMap(Double.init).map { Int($0.rounded()) }
            let price = (costInt != nil && (5...300).contains(costInt!))
                ? costInt!
                : inferCategoryAndPrice(amenity: "", shop: "", cuisine: typeStr, name: name).1
            let area = inferZzuArea(campus: campus, name: name, address: address, distanceMeters: distM)
            let locParts = [address.isEmpty ? nil : address, "距\(campus.label)约 \(distM)m", "高德地图"].compactMap { $0 }

            spots.append(CanteenSpot(
                id: "amap_\(UUID().uuidString)",
                name: name,
                area: area,
                signatureDishes: typeStr.isEmpty ? "高德真实餐饮店铺" : typeStr,
                avgPrice: price,
                locationHint: locParts.joined(separator: " · "),
                isCustom: true,
                campus: area.campus
            ))
        }
        return spots
    }

    /// 方式 C：注入到内置高德/百度地图 H5 页面，一键抓取当前搜索结果列表里的真实店铺
    static let mapShopExtractJS: String = #"""
    (function() {
      var results = [];
      var seen = {};
      function addShop(name, address, price, tag) {
        if (!name) return;
        name = name.replace(/\s+/g, ' ').trim();
        if (name.length < 2 || name.length > 32) return;
        if (/^(搜索|路线|导航|到这去|查看详情|更多|筛选|排序|综合|距离|好评|地图|登录|下载)/.test(name)) return;
        if (seen[name]) return;
        seen[name] = true;
        results.push({
          name: name,
          address: (address || '').replace(/\s+/g, ' ').trim().slice(0, 48),
          price: price || 18,
          tag: (tag || '').replace(/\s+/g, ' ').trim().slice(0, 24)
        });
      }

      var selectors = [
        '.poibox', '.poi-item', '.list-item', '[class*="poi-item"]', '[class*="search-item"]',
        '[class*="list_item"]', '[class*="PlaceItem"]', 'li[data-index]', 'article'
      ];
      var nodes = document.querySelectorAll(selectors.join(','));
      for (var i = 0; i < nodes.length; i++) {
        var txt = (nodes[i].innerText || '').trim();
        if (txt.length < 4 || txt.length > 350) continue;
        var lines = txt.split(/\n+/).map(function(s){ return s.trim(); }).filter(Boolean);
        if (lines.length === 0) continue;
        var rawName = lines[0].replace(/^\d+[\.、\s]+/, '').trim();
        var priceM = txt.match(/(?:人均|¥|￥)\s*(\d{1,3})/);
        var price = priceM ? parseInt(priceM[1], 10) : 18;
        var addr = lines.find(function(l, idx){
          return idx > 0 && (l.indexOf('路') !== -1 || l.indexOf('街') !== -1 || l.indexOf('园') !== -1 || l.indexOf('郑大') !== -1 || l.indexOf('科学大道') !== -1 || l.indexOf('m') !== -1 || l.indexOf('米') !== -1);
        }) || (lines[1] || '');
        var tag = lines.find(function(l, idx){
          return idx > 0 && l !== addr && l.length <= 16 && !/^\d/.test(l);
        }) || '地图真实店铺';
        addShop(rawName, addr, price, tag);
      }

      if (results.length === 0) {
        var titles = document.querySelectorAll('h2, h3, h4, [class*="poi-name"], [class*="title"], [class*="name"]');
        for (var j = 0; j < titles.length; j++) {
          var t = (titles[j].innerText || '').trim();
          if (t.length >= 2 && t.length <= 28 && /[\u4e00-\u9fa5]/.test(t)) {
            addShop(t, '高德/百度地图搜索结果', 18, '商业街/周边美食');
          }
          if (results.length >= 25) break;
        }
      }
      return JSON.stringify(results.slice(0, 30));
    })();
    """#

    static func parseExtractedWebShopsJson(_ rawResult: String, campus: ZzuCampus = .main) -> [CanteenSpot] {
        let trimmed = rawResult.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != "null", let data = trimmed.data(using: .utf8),
              let rawList = try? JSONDecoder().decode([RawMapWebShop].self, from: data) else {
            return []
        }
        return rawList.compactMap { item -> CanteenSpot? in
            let name = (item.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return nil }
            let address = (item.address ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let tag = (item.tag ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let detectedCampus = detectCampusFromText("\(name) \(address)", fallback: campus)
            let area = inferZzuArea(campus: detectedCampus, name: name, address: address, distanceMeters: 600)
            return CanteenSpot(
                id: "mapweb_\(UUID().uuidString)",
                name: name,
                area: area,
                signatureDishes: tag.isEmpty ? "地图导入真实店铺" : tag,
                avgPrice: min(300, max(5, item.price ?? 18)),
                locationHint: address.isEmpty ? "通过内置地图网页导入" : address,
                isCustom: true,
                campus: area.campus
            )
        }
    }

    /// 方式 D：粘贴高德地图 / 美团 / 大众点评 / 小红书分享的店铺文本
    static func parseSharedShopsFromText(_ text: String, defaultCampus: ZzuCampus = .main) -> [CanteenSpot] {
        let priceRegex = try? NSRegularExpression(pattern: #"(?:人均|约|¥|￥)\s*(\d{1,3})"#)
        let bracketRegex = try? NSRegularExpression(pattern: #"[【\[]([^】\]]{2,26})[】\]]"#)

        let blocks = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .split(separator: "\n")
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= 2 && !$0.hasPrefix("http://") && !$0.hasPrefix("https://") }

        guard !blocks.isEmpty else { return [] }

        let hasUrlInOriginal = text.contains("http://") || text.contains("https://")
            || text.contains("高德地图") || text.contains("美团") || text.contains("大众点评")

        if hasUrlInOriginal && blocks.count <= 6 {
            let joined = blocks.joined(separator: " ")
            let name = firstGroup(bracketRegex, in: joined)
                ?? blocks[0].replacingOccurrences(of: #"^(我分享了|推荐|发现好店|地点[:：]?)"#, with: "", options: .regularExpression)
                    .trimmingCharacters(in: .whitespaces)
            let price = firstGroup(priceRegex, in: joined).flatMap(Int.init)
                ?? inferCategoryAndPrice(amenity: "", shop: "", cuisine: "", name: name).1
            let addr = blocks.dropFirst().first { !$0.hasPrefix("http") } ?? "地图/平台分享导入"
            let detectedCampus = detectCampusFromText("\(name) \(joined)", fallback: defaultCampus)
            let area = inferZzuArea(campus: detectedCampus, name: name, address: joined, distanceMeters: 700)
            return [
                CanteenSpot(
                    id: "share_\(UUID().uuidString)",
                    name: String(name.prefix(28)),
                    area: area,
                    signatureDishes: inferCategoryAndPrice(amenity: "", shop: "", cuisine: "", name: name).0,
                    avgPrice: min(300, max(5, price)),
                    locationHint: String(addr.prefix(48)),
                    isCustom: true,
                    campus: area.campus
                ),
            ]
        }

        var results: [CanteenSpot] = []
        var seen = Set<String>()
        for line in blocks {
            let parts = line
                .replacingOccurrences(of: #"[\t,，|]+|\s{2,}"#, with: "\t", options: .regularExpression)
                .split(separator: "\t")
                .map { String($0).trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            let rawName = firstGroup(bracketRegex, in: line)
                ?? parts.first?.replacingOccurrences(of: #"^\d+[.、\s]+"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
                ?? ""
            guard rawName.count >= 2, !seen.contains(rawName) else { continue }
            seen.insert(rawName)

            let price = firstGroup(priceRegex, in: line).flatMap(Int.init)
                ?? parts.last.flatMap { Int($0.replacingOccurrences(of: "元", with: "")) }
                ?? inferCategoryAndPrice(amenity: "", shop: "", cuisine: "", name: rawName).1
            let addr = parts.count > 1 ? parts[1] : "\(defaultCampus.label)周边"
            let detectedCampus = detectCampusFromText("\(rawName) \(line)", fallback: defaultCampus)
            let area = inferZzuArea(campus: detectedCampus, name: rawName, address: line, distanceMeters: 600)

            results.append(CanteenSpot(
                id: "paste_\(UUID().uuidString)",
                name: String(rawName.prefix(28)),
                area: area,
                signatureDishes: inferCategoryAndPrice(amenity: "", shop: "", cuisine: "", name: rawName).0,
                avgPrice: min(300, max(5, price)),
                locationHint: String(addr.prefix(48)),
                isCustom: true,
                campus: area.campus
            ))
        }
        return results
    }

    private static func firstGroup(_ regex: NSRegularExpression?, in text: String) -> String? {
        guard let regex else { return nil }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges > 1 else { return nil }
        return ns.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespaces)
    }

    private static func detectCampusFromText(_ all: String, fallback: ZzuCampus) -> ZzuCampus {
        if ["南校区", "东苑", "园中苑", "学苑餐厅", "大学北路75", "桃源路", "康宁街"].contains(where: { all.contains($0) }) {
            return .south
        }
        if ["北校区", "文化路97", "学一食堂", "学二食堂", "学三食堂", "北区美食广场", "文化路", "正弘城", "农科路"].contains(where: { all.contains($0) }) {
            return .north
        }
        if ["东校区", "医学院", "大学北路40", "康复前街", "一附院", "三楼美食广场"].contains(where: { all.contains($0) }) {
            return .east
        }
        if ["主校区", "科学大道", "荷园", "柳园", "菊园", "松园", "聚英园", "风华园", "秋穗园", "竞舸园", "正弘汇", "聚贤街"].contains(where: { all.contains($0) }) {
            return .main
        }
        return fallback
    }

    private static func inferZzuArea(campus: ZzuCampus, name: String, address: String, distanceMeters: Int) -> CampusArea {
        let all = "\(name) \(address)"
        switch campus {
        case .main:
            if ["商业街", "蜜雪", "瑞幸", "肯德基", "塔斯汀", "华莱士", "奶茶", "烧烤", "汉堡", "炸鸡"].contains(where: { all.contains($0) }) {
                return .commercialStreet
            }
            if all.contains("荷园") || all.contains("匆匆那年") { return .heyuan }
            if all.contains("柳园") || all.contains("聚英园") || all.contains("风华园") { return .liuyuan }
            if all.contains("菊园") || all.contains("秋穗园") { return .juyuan }
            if all.contains("松园") || all.contains("竞舸园") { return .songyuan }
            return distanceMeters <= 1100 ? .commercialStreet : .offCampus
        case .south:
            if all.contains("东苑") { return .southDongyuan }
            if all.contains("园中苑") { return .southYuanzhongyuan }
            if all.contains("学苑") || all.contains("清真") { return .southXueyuan }
            return .southOffCampus
        case .north:
            if all.contains("学一") { return .northXueyi }
            if all.contains("学二") { return .northXueer }
            if all.contains("学三") || all.contains("清真") { return .northXuesanHalal }
            if all.contains("美食广场") || all.contains("校内") { return .northFoodPlaza }
            return .northOffCampus
        case .east:
            if all.contains("一楼") || all.contains("教工") { return .eastFloor1 }
            if all.contains("二楼") || all.contains("学生餐厅") || all.contains("清真") { return .eastFloor2 }
            if all.contains("三楼") || all.contains("美食广场") { return .eastPlaza3 }
            return .eastOffCampus
        }
    }

    private static func inferCategoryAndPrice(amenity: String, shop: String, cuisine: String, name: String) -> (String, Int) {
        let lower = "\(amenity) \(shop) \(cuisine) \(name)".lowercased()
        if ["coffee", "cafe", "咖啡", "瑞幸", "库迪"].contains(where: { lower.contains($0) }) {
            return ("咖啡饮品 / 提神特调", 15)
        }
        if ["tea", "奶茶", "蜜雪", "茶", "古茗", "沪上"].contains(where: { lower.contains($0) }) {
            return ("现制茶饮 / 果茶奶茶", 13)
        }
        if ["bakery", "面包", "蛋糕", "烘焙"].contains(where: { lower.contains($0) }) {
            return ("烘焙面包 / 甜品小食", 16)
        }
        if ["fast_food", "burger", "汉堡", "炸鸡", "肯德基", "麦当劳", "塔斯汀"].contains(where: { lower.contains($0) }) {
            return ("汉堡炸鸡 / 快捷套餐", 22)
        }
        if ["火锅", "烤肉", "烧烤"].contains(where: { lower.contains($0) }) {
            return ("火锅烧烤 / 聚餐夜宵", 42)
        }
        if ["面", "粉", "粥", "饺"].contains(where: { lower.contains($0) }) {
            return ("面食米粉 / 家常简餐", 15)
        }
        return ("特色餐饮 / 主食小吃", 20)
    }

    private static func haversineMeters(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Int {
        let r = 6371000.0
        let dLat = (lat2 - lat1) * .pi / 180.0
        let dLon = (lon2 - lon1) * .pi / 180.0
        let a = sin(dLat / 2) * sin(dLat / 2)
            + cos(lat1 * .pi / 180.0) * cos(lat2 * .pi / 180.0) * sin(dLon / 2) * sin(dLon / 2)
        let c = 2 * atan2(sqrt(a), sqrt(1 - a))
        return Int((r * c).rounded())
    }
}
