import SwiftUI
import WebKit

struct PortalImportSheet: View {
    let mode: PortalImportMode
    let primaryColor: Color
    let onImportCourses: ([CourseItem], Bool) -> Void
    let onSemesterStartDetected: (String) -> Void
    let onImportGrades: ([GpaCourse], Bool) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var selectedMethod = 0 // 0 = WebView, 1 = Text/HTML
    @StateObject private var webController = PortalWebViewController()
    @State private var pasteText = ""
    @State private var statusMessage = "请先登录郑大教务系统，进入「我的课表」或「成绩查询」页面后点击下方提取按钮。"
    @State private var replaceExisting = true

    @State private var previewCourses: [CourseItem] = []
    @State private var previewGrades: [GpaCourse] = []
    @State private var detectedSemesterStart = ""
    @State private var showPreview = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("导入方式", selection: $selectedMethod) {
                    Text("教务网页直抓").tag(0)
                    Text("文本 / HTML 粘贴").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)

                if selectedMethod == 0 {
                    webImportView
                } else {
                    textImportView
                }
            }
            .navigationTitle(mode == .courses ? "导入郑大课表" : "导入郑大成绩")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .sheet(isPresented: $showPreview) {
                previewSheet
            }
            .onAppear {
                webController.load(urlString: ZzuPortalImporter.urlZzuStudent)
            }
        }
    }

    private var webImportView: some View {
        VStack(spacing: 0) {
            // Quick jump portal buttons
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    portalLinkChip("新版教务(推荐)", url: ZzuPortalImporter.urlZzuStudent)
                    portalLinkChip("二级门户", url: ZzuPortalImporter.urlZzuSecondaryPortal)
                    portalLinkChip("网上办事大厅", url: ZzuPortalImporter.urlZzuEhall)
                    portalLinkChip("老版教务", url: ZzuPortalImporter.urlZzuOldJw)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
            }

            if webController.isLoading {
                ProgressView()
                    .progressViewStyle(.linear)
                    .tint(primaryColor)
            }

            PortalWebView(controller: webController)
                .ignoresSafeArea(.container, edges: .bottom)

            // Bottom Action Bar
            VStack(spacing: 8) {
                Text(statusMessage)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 10) {
                    Button {
                        webController.goBack()
                    } label: {
                        Image(systemName: "chevron.left")
                            .frame(width: 34, height: 34)
                            .background(Color.primary.opacity(0.08), in: Circle())
                    }
                    .disabled(!webController.canGoBack)

                    Button {
                        webController.reload()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .frame(width: 34, height: 34)
                            .background(Color.primary.opacity(0.08), in: Circle())
                    }

                    Button {
                        extractFromWebView()
                    } label: {
                        Label(mode == .courses ? "提取当前页课表" : "提取当前页成绩", systemImage: "wand.and.stars")
                            .font(.subheadline.bold())
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(primaryColor, in: Capsule())
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial)
        }
    }

    private var textImportView: some View {
        VStack(spacing: 12) {
            Text(mode == .courses
                 ? "支持粘贴教务课表文本、树维接口 JSON、EAMS 网页源码或「课程 周一 1-2节 教室」单行格式。"
                 : "支持粘贴教务成绩单表格文本或 HTML，自动识别公选/通识选修不计绩点课程。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            TextEditor(text: $pasteText)
                .font(.system(.caption, design: .monospaced))
                .padding(8)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
                .frame(minHeight: 200)

            HStack(spacing: 10) {
                Button("粘贴剪贴板") {
                    if let clip = UIPasteboard.general.string {
                        pasteText = clip
                    }
                }
                .buttonStyle(.bordered)

                Button {
                    parsePastedText()
                } label: {
                    Text("解析并预览")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(primaryColor, in: Capsule())
                }
                .disabled(pasteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            Spacer()
        }
        .padding(16)
    }

    private var previewSheet: some View {
        NavigationStack {
            List {
                Section {
                    Toggle(mode == .courses ? "覆盖现有课表（关闭则合并去重）" : "覆盖现有绩点课程（关闭则追加）", isOn: $replaceExisting)
                    if !detectedSemesterStart.isEmpty {
                        HStack {
                            Text("识别到学期起始日期")
                            Spacer()
                            Text(detectedSemesterStart)
                                .foregroundStyle(primaryColor)
                                .bold()
                        }
                    }
                }

                if mode == .courses {
                    Section("已识别 \(previewCourses.count) 条排课记录") {
                        ForEach(previewCourses) { c in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.name).font(.subheadline.bold())
                                Text("\(ZzuScheduleMeta.dayLabels[min(6, max(0, c.dayOfWeek - 1))]) 第\(c.startPeriod)-\(c.endPeriod)节 · \(c.displayWeeksText) · \(c.location)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } else {
                    Section("已识别 \(previewGrades.count) 门成绩（点击切换是否计入绩点）") {
                        ForEach($previewGrades) { $g in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(g.name).font(.subheadline.bold())
                                    Text("\(GpaCalculator.formatCredit(g.credit)) 学分 · \(g.score) 分")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button(g.countInGpa ? "计入绩点" : "不计绩点") {
                                    AppleHaptics.tick()
                                    g.countInGpa.toggle()
                                }
                                .font(.caption2.bold())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background((g.countInGpa ? Color.green : Color.orange).opacity(0.15), in: Capsule())
                                .foregroundStyle(g.countInGpa ? .green : .orange)
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .navigationTitle("导入预览")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("返回") { showPreview = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("确认导入") {
                        if mode == .courses {
                            onImportCourses(previewCourses, replaceExisting)
                            if !detectedSemesterStart.isEmpty {
                                onSemesterStartDetected(detectedSemesterStart)
                            }
                        } else {
                            onImportGrades(previewGrades, replaceExisting)
                        }
                        AppleHaptics.success()
                        showPreview = false
                        dismiss()
                    }
                }
            }
        }
    }

    private func portalLinkChip(_ title: String, url: String) -> some View {
        Button(title) {
            AppleHaptics.tick()
            webController.load(urlString: url)
        }
        .font(.caption.bold())
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(primaryColor.opacity(0.12), in: Capsule())
        .foregroundStyle(primaryColor)
        .buttonStyle(.plain)
    }

    private func extractFromWebView() {
        let js = mode == .courses ? ZzuPortalScripts.courseExtractJS : ZzuPortalScripts.gradeExtractJS
        statusMessage = "正在解析页面数据..."
        webController.evaluate(js: js) { raw in
            guard let raw, !raw.isEmpty else {
                statusMessage = "未提取到数据，请确认已打开课表或成绩表格页面。"
                AppleHaptics.warning()
                return
            }
            if mode == .courses {
                let res = ZzuPortalImporter.parseExtractedCoursesResult(raw)
                if res.courses.isEmpty {
                    statusMessage = "当前页面未检测到课表数据，请切换到「我的课表」后再试。"
                    AppleHaptics.warning()
                } else {
                    previewCourses = res.courses
                    detectedSemesterStart = res.semesterStartDateIso
                    statusMessage = "成功识别 \(res.courses.count) 条课程（\(res.sourceLabel)）"
                    AppleHaptics.success()
                    showPreview = true
                }
            } else {
                let grades = ZzuPortalImporter.parseExtractedGradesJson(raw)
                if grades.isEmpty {
                    statusMessage = "当前页面未检测到成绩表格，请切换到「我的成绩」后再试。"
                    AppleHaptics.warning()
                } else {
                    previewGrades = grades
                    statusMessage = "成功识别 \(grades.count) 门课程成绩"
                    AppleHaptics.success()
                    showPreview = true
                }
            }
        }
    }

    private func parsePastedText() {
        if mode == .courses {
            let courses = ZzuPortalImporter.parseCoursesFromTextOrHtml(pasteText)
            if courses.isEmpty {
                statusMessage = "未能从粘贴内容中识别出课程，请检查格式。"
                AppleHaptics.warning()
            } else {
                previewCourses = courses
                detectedSemesterStart = ""
                showPreview = true
            }
        } else {
            let grades = ZzuPortalImporter.parseGradesFromTextOrHtml(pasteText)
            if grades.isEmpty {
                statusMessage = "未能从粘贴内容中识别出成绩，请检查格式。"
                AppleHaptics.warning()
            } else {
                previewGrades = grades
                showPreview = true
            }
        }
    }
}

// MARK: - WKWebView Wrapper

final class PortalWebViewController: NSObject, ObservableObject, WKNavigationDelegate {
    @Published var isLoading = false
    @Published var canGoBack = false
    weak var webView: WKWebView?

    func load(urlString: String) {
        guard let url = URL(string: urlString) else { return }
        webView?.load(URLRequest(url: url))
    }

    func goBack() { webView?.goBack() }
    func reload() { webView?.reload() }

    func evaluate(js: String, completion: @escaping (String?) -> Void) {
        webView?.evaluateJavaScript(js) { result, _ in
            DispatchQueue.main.async {
                completion(result as? String)
            }
        }
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        DispatchQueue.main.async {
            self.isLoading = true
            self.canGoBack = webView.canGoBack
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        DispatchQueue.main.async {
            self.isLoading = false
            self.canGoBack = webView.canGoBack
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        DispatchQueue.main.async {
            self.isLoading = false
        }
    }
}

private struct PortalWebView: UIViewRepresentable {
    let controller: PortalWebViewController

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        let userContent = WKUserContentController()
        let sniffer = WKUserScript(
            source: ZzuPortalScripts.networkSnifferJS,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        userContent.addUserScript(sniffer)
        config.userContentController = userContent
        config.websiteDataStore = .default()

        let wv = WKWebView(frame: .zero, configuration: config)
        wv.navigationDelegate = controller
        wv.allowsBackForwardNavigationGestures = true
        controller.webView = wv
        return wv
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
