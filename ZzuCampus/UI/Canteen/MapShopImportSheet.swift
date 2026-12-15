import SwiftUI
import WebKit

struct MapShopImportSheet: View {
    let initialCampus: ZzuCampus
    let primaryColor: Color
    let onImportSpots: ([CanteenSpot]) -> Void
    let onCampusSelected: (ZzuCampus) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var campus: ZzuCampus
    @State private var selectedTab = 0 // 0 = OSM/Amap API, 1 = Map WebView, 2 = Share Text
    @State private var amapKey = ""
    @State private var amapKeyword = "美食"
    @State private var shareText = ""
    @State private var isLoading = false
    @State private var statusMessage = ""
    @State private var fetchedSpots: [CanteenSpot] = []
    @StateObject private var webController = MapWebViewController()

    init(
        initialCampus: ZzuCampus,
        primaryColor: Color,
        onImportSpots: @escaping ([CanteenSpot]) -> Void,
        onCampusSelected: @escaping (ZzuCampus) -> Void
    ) {
        self.initialCampus = initialCampus
        self.primaryColor = primaryColor
        self.onImportSpots = onImportSpots
        self.onCampusSelected = onCampusSelected
        _campus = State(initialValue: initialCampus)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("目标校区", selection: $campus) {
                    ForEach(ZzuCampus.allCases) { c in
                        Text(c.label).tag(c)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .onChange(of: campus) { newCampus in
                    onCampusSelected(newCampus)
                    if selectedTab == 1 {
                        webController.load(urlString: MapShopImporter.amapSearchUrl(campus: newCampus))
                    }
                }

                Picker("导入方式", selection: $selectedTab) {
                    Text("实时搜店").tag(0)
                    Text("地图网页抓店").tag(1)
                    Text("分享文案").tag(2)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)

                if selectedTab == 0 {
                    apiFetchView
                } else if selectedTab == 1 {
                    mapWebView
                } else {
                    shareTextView
                }
            }
            .navigationTitle("导入周边真实店铺")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                if !fetchedSpots.isEmpty {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("导入(\(fetchedSpots.count))") {
                            onImportSpots(fetchedSpots)
                            AppleHaptics.success()
                            dismiss()
                        }
                    }
                }
            }
        }
    }

    private var apiFetchView: some View {
        List {
            Section("方式 A：免费开放地图（无需 Key）") {
                Button {
                    Task { await fetchOsm() }
                } label: {
                    HStack {
                        Label("搜索\(campus.label)周边 2.2km 餐饮", systemImage: "location.magnifyingglass")
                            .foregroundStyle(primaryColor)
                        Spacer()
                        if isLoading { ProgressView() }
                    }
                }
                .disabled(isLoading)
            }

            Section("方式 B：个人高德 Web 服务 Key（可选）") {
                TextField("高德 Web 服务 Key", text: $amapKey)
                TextField("关键词（如 美食、奶茶、烧烤）", text: $amapKeyword)
                Button("使用高德 API 拉取") {
                    Task { await fetchAmap() }
                }
                .disabled(isLoading || amapKey.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            if !statusMessage.isEmpty {
                Section {
                    Text(statusMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if !fetchedSpots.isEmpty {
                Section("搜索结果（共 \(fetchedSpots.count) 家）") {
                    ForEach(fetchedSpots) { spot in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(spot.name).font(.subheadline.bold())
                                Spacer()
                                Text("¥\(spot.avgPrice)").font(.caption.bold()).foregroundStyle(primaryColor)
                            }
                            Text("\(spot.area.label) · \(spot.locationHint)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private var mapWebView: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button("高德地图") {
                    webController.load(urlString: MapShopImporter.amapSearchUrl(campus: campus))
                }
                .buttonStyle(.bordered)
                Button("百度地图") {
                    webController.load(urlString: MapShopImporter.baiduSearchUrl(campus: campus))
                }
                .buttonStyle(.bordered)
                Spacer()
                Button("抓取当前页店铺") {
                    webController.evaluate(js: MapShopImporter.mapShopExtractJS) { raw in
                        guard let raw else { return }
                        let list = MapShopImporter.parseExtractedWebShopsJson(raw, campus: campus)
                        if list.isEmpty {
                            statusMessage = "未抓取到店铺，请等待搜索列表加载后再试。"
                            AppleHaptics.warning()
                        } else {
                            fetchedSpots = list
                            statusMessage = "已抓取 \(list.count) 家店铺，点击右上角导入。"
                            AppleHaptics.success()
                        }
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(primaryColor)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)

            if !statusMessage.isEmpty {
                Text(statusMessage)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 4)
            }

            MapWebView(controller: webController)
                .onAppear {
                    webController.load(urlString: MapShopImporter.amapSearchUrl(campus: campus))
                }
        }
    }

    private var shareTextView: some View {
        VStack(spacing: 12) {
            Text("粘贴高德地图、美团、大众点评或小红书分享的店铺文案，或按行输入「店名 位置 人均」，系统会自动识别校区并归类。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            TextEditor(text: $shareText)
                .font(.caption)
                .padding(8)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
                .frame(minHeight: 160)

            HStack {
                Button("粘贴剪贴板") {
                    if let s = UIPasteboard.general.string { shareText = s }
                }
                .buttonStyle(.bordered)

                Button("解析并导入") {
                    let parsed = MapShopImporter.parseSharedShopsFromText(shareText, defaultCampus: campus)
                    if parsed.isEmpty {
                        statusMessage = "未识别到有效店铺信息。"
                        AppleHaptics.warning()
                    } else {
                        onImportSpots(parsed)
                        AppleHaptics.success()
                        dismiss()
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(primaryColor)
                .disabled(shareText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if !statusMessage.isEmpty {
                Text(statusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(16)
    }

    private func fetchOsm() async {
        isLoading = true
        statusMessage = "正在从 OpenStreetMap 拉取\(campus.label)周边餐饮..."
        do {
            let spots = try await MapShopImporter.fetchRealShopsFromOsm(campus: campus)
            fetchedSpots = spots
            statusMessage = spots.isEmpty ? "未找到周边餐饮 POI。" : "成功获取 \(spots.count) 家店铺，点击右上角导入。"
            AppleHaptics.success()
        } catch {
            statusMessage = error.localizedDescription
            AppleHaptics.warning()
        }
        isLoading = false
    }

    private func fetchAmap() async {
        isLoading = true
        statusMessage = "正在通过高德接口拉取..."
        do {
            let spots = try await MapShopImporter.fetchRealShopsFromAmapKey(
                amapWebKey: amapKey,
                keyword: amapKeyword,
                campus: campus
            )
            fetchedSpots = spots
            statusMessage = spots.isEmpty ? "高德未返回匹配店铺。" : "成功获取 \(spots.count) 家店铺，点击右上角导入。"
            AppleHaptics.success()
        } catch {
            statusMessage = error.localizedDescription
            AppleHaptics.warning()
        }
        isLoading = false
    }
}

final class MapWebViewController: NSObject, ObservableObject {
    weak var webView: WKWebView?

    func load(urlString: String) {
        guard let url = URL(string: urlString) else { return }
        webView?.load(URLRequest(url: url))
    }

    func evaluate(js: String, completion: @escaping (String?) -> Void) {
        webView?.evaluateJavaScript(js) { result, _ in
            DispatchQueue.main.async {
                completion(result as? String)
            }
        }
    }
}

private struct MapWebView: UIViewRepresentable {
    let controller: MapWebViewController

    func makeUIView(context: Context) -> WKWebView {
        let wv = WKWebView(frame: .zero)
        wv.allowsBackForwardNavigationGestures = true
        controller.webView = wv
        return wv
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
