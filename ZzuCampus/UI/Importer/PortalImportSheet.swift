import Security
import SwiftUI
import WebKit

struct PortalImportSheet: View {
    let mode: PortalImportMode
    let primaryColor: Color
    let onImportCourses: ([CourseItem], Bool) -> Void
    let onSemesterStartDetected: (String) -> Void
    let onImportGrades: ([GpaCourse], Bool) -> Void
    let onImportExams: ([DdlItem], Bool) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var selectedMethod = 0 // 0 = WebView, 1 = Text/HTML
    @StateObject private var webController = PortalWebViewController(
        initialUrl: ZzuPortalImporter.urlZzuSecondaryPortal
    )
    @State private var urlInput = ZzuPortalImporter.urlZzuSecondaryPortal
    @State private var pasteText = ""
    @State private var statusMessage = ""
    @State private var isErrorStatus = false
    @State private var replaceExisting = true

    @State private var previewCourses: [CourseItem] = []
    @State private var previewGrades: [GpaCourse] = []
    @State private var previewExams: [DdlItem] = []
    @State private var detectedSemesterStart = ""
    @State private var showPreview = false

    private var navTitle: String {
        switch mode {
        case .courses: return "导入郑大课表"
        case .grades: return "导入郑大成绩"
        case .exams: return "导入郑大考试"
        }
    }

    private var defaultStatusHint: String {
        switch mode {
        case .courses:
            return "请先登录郑大教务系统，进入「我的课表」页面后点击下方提取按钮。"
        case .grades:
            return "请先登录郑大教务系统，进入「我的成绩」或「成绩查询」页面后点击下方提取按钮。"
        case .exams:
            return "请先登录郑大教务系统，进入「我的考试」或「考试安排」页面后点击下方提取按钮。"
        }
    }

    private var extractButtonTitle: String {
        switch mode {
        case .courses: return "提取当前页课表"
        case .grades: return "提取当前页成绩"
        case .exams: return "提取当前页考试"
        }
    }

    private var pasteHintText: String {
        switch mode {
        case .courses:
            return "支持粘贴教务课表文本、树维接口 JSON、EAMS 网页源码或「课程 周一 1-2节 教室」单行格式。"
        case .grades:
            return "支持粘贴教务成绩单表格文本或 HTML，自动识别公选/通识选修不计绩点课程。"
        case .exams:
            return "支持粘贴教务考试安排表格文本、HTML 源码、接口 JSON，或「课程名称 2026-06-22 08:30-10:30 考场 座号」单行格式。"
        }
    }

    private var replaceToggleTitle: String {
        switch mode {
        case .courses: return "覆盖现有课表（关闭则合并去重）"
        case .grades: return "覆盖现有绩点课程（关闭则追加）"
        case .exams: return "覆盖现有考试类 DDL（关闭则合并去重）"
        }
    }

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

                ZStack {
                    webImportView
                        .opacity(selectedMethod == 0 ? 1 : 0)
                        .allowsHitTesting(selectedMethod == 0)

                    if selectedMethod == 1 {
                        textImportView
                            .background(Color(uiColor: .systemBackground))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .navigationTitle(navTitle)
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                if statusMessage.isEmpty {
                    statusMessage = defaultStatusHint
                }
                if mode == .exams {
                    replaceExisting = false
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                if selectedMethod == 0 {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            openCurrentUrlInSafari()
                        } label: {
                            Image(systemName: "safari")
                        }
                        .accessibilityLabel("在 Safari 中打开")
                    }
                }
            }
            .sheet(isPresented: $showPreview) {
                previewSheet
            }
            .alert(
                "校内网站证书提示",
                isPresented: Binding(
                    get: { webController.activeSslHost != nil },
                    set: { shown in
                        if !shown, webController.activeSslHost != nil {
                            webController.rejectActiveSslHost()
                        }
                    }
                )
            ) {
                Button("信任并继续加载") {
                    webController.approveActiveSslHost()
                }
                Button("取消", role: .cancel) {
                    webController.rejectActiveSslHost()
                }
            } message: {
                Text("网站 \(webController.activeSslHost ?? "") 的 SSL 证书已过期或签发链不完整（高校教务系统常见现象）。是否信任该郑大域名并继续加载？")
            }
            .alert(
                "网页提示",
                isPresented: Binding(
                    get: { webController.activeJsDialog != nil },
                    set: { shown in
                        if !shown, webController.activeJsDialog != nil {
                            webController.resolveActiveJsDialog(confirmed: false)
                        }
                    }
                )
            ) {
                if webController.activeJsDialog?.isConfirm == true {
                    Button("确定") {
                        webController.resolveActiveJsDialog(confirmed: true)
                    }
                    Button("取消", role: .cancel) {
                        webController.resolveActiveJsDialog(confirmed: false)
                    }
                } else {
                    Button("好", role: .cancel) {
                        webController.resolveActiveJsDialog(confirmed: true)
                    }
                }
            } message: {
                Text(webController.activeJsDialog?.message ?? "")
            }
            .onChange(of: webController.currentUrlString) { newUrl in
                if !newUrl.isEmpty {
                    urlInput = newUrl
                }
            }
            .onChange(of: webController.lastErrorMessage) { err in
                if let err, !err.isEmpty {
                    statusMessage = err
                    isErrorStatus = true
                }
            }
            .onDisappear {
                webController.cancelAllPendingHandlers()
            }
        }
    }

    private var webImportView: some View {
        VStack(spacing: 0) {
            // Quick jump portal buttons + UA switch
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    portalLinkChip("教务门户(推荐)", url: ZzuPortalImporter.urlZzuSecondaryPortal)
                    if mode == .exams {
                        portalLinkChip("考试安排", url: ZzuPortalImporter.urlZzuExamArrange)
                    }
                    portalLinkChip("新版教务", url: ZzuPortalImporter.urlZzuStudent)
                    portalLinkChip("网上办事大厅", url: ZzuPortalImporter.urlZzuEhall)
                    portalLinkChip("老版教务", url: ZzuPortalImporter.urlZzuOldJw)

                    Button {
                        AppleHaptics.tick()
                        webController.toggleDesktopMode()
                        statusMessage = webController.desktopMode ? "已切换为桌面版 UA 并重新加载" : "已切换为手机版 UA 并重新加载"
                        isErrorStatus = false
                    } label: {
                        Label(webController.desktopMode ? "桌面版UA" : "手机版UA", systemImage: webController.desktopMode ? "desktopcomputer" : "iphone")
                            .font(.caption.bold())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.primary.opacity(0.08), in: Capsule())
                            .foregroundStyle(.primary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
            }

            // Compact URL bar
            HStack(spacing: 6) {
                TextField("输入教务或 WebVPN 网址", text: $urlInput)
                    .font(.caption)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .keyboardType(.URL)
                    .submitLabel(.go)
                    .onSubmit {
                        navigateToUrlInput()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                Button {
                    navigateToUrlInput()
                } label: {
                    Image(systemName: "arrow.right.circle.fill")
                        .font(.title3)
                        .foregroundStyle(primaryColor)
                }
                .accessibilityLabel("访问网址")
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 6)

            if webController.isLoading {
                ProgressView(value: max(0.08, min(1.0, webController.estimatedProgress)))
                    .progressViewStyle(.linear)
                    .tint(primaryColor)
            }

            PortalWebView(controller: webController)
                .ignoresSafeArea(.container, edges: .bottom)

            // Bottom Action Bar
            VStack(spacing: 8) {
                Text(statusMessage)
                    .font(.caption2)
                    .foregroundStyle(isErrorStatus ? Color.red : Color.secondary)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 8) {
                    Button {
                        webController.goBack()
                    } label: {
                        Image(systemName: "chevron.left")
                            .frame(width: 34, height: 34)
                            .background(Color.primary.opacity(0.08), in: Circle())
                    }
                    .disabled(!webController.canGoBack)

                    Button {
                        isErrorStatus = false
                        webController.reload()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .frame(width: 34, height: 34)
                            .background(Color.primary.opacity(0.08), in: Circle())
                    }

                    Button {
                        diagnoseWebView()
                    } label: {
                        Image(systemName: "stethoscope")
                            .frame(width: 34, height: 34)
                            .background(Color.primary.opacity(0.08), in: Circle())
                    }
                    .accessibilityLabel("诊断当前页面")

                    Button {
                        extractFromWebView()
                    } label: {
                        Label(extractButtonTitle, systemImage: "wand.and.stars")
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
            Text(pasteHintText)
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
                    Toggle(replaceToggleTitle, isOn: $replaceExisting)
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
                } else if mode == .grades {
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
                } else {
                    Section("已识别 \(previewExams.count) 场考试（将导入为 DDL 考试倒计时）") {
                        ForEach(previewExams) { exam in
                            let days = exam.daysRemaining()
                            let badgeText = days < 0 ? "已结束 \(-days)天" : (days == 0 ? "今天" : "剩 \(days) 天")
                            HStack(alignment: .top) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(exam.title).font(.subheadline.bold())
                                    Text(exam.dueDateIso)
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(primaryColor)
                                    if !exam.note.isEmpty {
                                        Text(exam.note)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Text(badgeText)
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(primaryColor.opacity(0.14), in: Capsule())
                                    .foregroundStyle(primaryColor)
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
                        switch mode {
                        case .courses:
                            onImportCourses(previewCourses, replaceExisting)
                            if !detectedSemesterStart.isEmpty {
                                onSemesterStartDetected(detectedSemesterStart)
                            }
                        case .grades:
                            onImportGrades(previewGrades, replaceExisting)
                        case .exams:
                            onImportExams(previewExams, replaceExisting)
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
            isErrorStatus = false
            statusMessage = "正在打开 \(title)..."
            urlInput = url
            webController.load(urlString: url)
        }
        .font(.caption.bold())
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(primaryColor.opacity(0.12), in: Capsule())
        .foregroundStyle(primaryColor)
        .buttonStyle(.plain)
    }

    private func navigateToUrlInput() {
        isErrorStatus = false
        statusMessage = "正在加载网页..."
        webController.load(urlString: urlInput)
    }

    private func openCurrentUrlInSafari() {
        let raw = urlInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = (raw.hasPrefix("http://") || raw.hasPrefix("https://")) ? raw : "https://\(raw)"
        if let url = URL(string: normalized) {
            openURL(url)
        } else {
            statusMessage = "当前网址格式无效，无法在 Safari 打开。"
            isErrorStatus = true
        }
    }

    private func diagnoseWebView() {
        AppleHaptics.tick()
        webController.evaluate(js: ZzuPortalScripts.diagnoseJS) { raw, error in
            if let error {
                statusMessage = "诊断失败：\(error.localizedDescription)"
                isErrorStatus = true
                return
            }
            statusMessage = "页面诊断：\(raw ?? "无返回数据")"
            isErrorStatus = false
        }
    }

    private func extractFromWebView() {
        let js: String
        switch mode {
        case .courses: js = ZzuPortalScripts.courseExtractJS
        case .grades: js = ZzuPortalScripts.gradeExtractJS
        case .exams: js = ZzuPortalScripts.examExtractJS
        }
        statusMessage = "正在解析页面数据..."
        isErrorStatus = false
        webController.evaluate(js: js) { raw, error in
            if let error {
                statusMessage = "脚本执行失败：\(error.localizedDescription)"
                isErrorStatus = true
                AppleHaptics.warning()
                return
            }
            guard let raw, !raw.isEmpty else {
                statusMessage = "未提取到数据，请确认已打开对应教务页面。"
                isErrorStatus = true
                AppleHaptics.warning()
                return
            }
            switch mode {
            case .courses:
                let res = ZzuPortalImporter.parseExtractedCoursesResult(raw)
                if res.courses.isEmpty {
                    statusMessage = "当前页面未检测到课表数据，请切换到「我的课表」并等待渲染完成后再试（可点刷新触发 JSON 抓取）。"
                    isErrorStatus = true
                    AppleHaptics.warning()
                } else {
                    previewCourses = res.courses
                    detectedSemesterStart = res.semesterStartDateIso
                    statusMessage = "成功识别 \(res.courses.count) 条课程（\(res.sourceLabel)）"
                    isErrorStatus = false
                    AppleHaptics.success()
                    showPreview = true
                }
            case .grades:
                let grades = ZzuPortalImporter.parseExtractedGradesJson(raw)
                if grades.isEmpty {
                    statusMessage = "当前页面未检测到成绩表格，请切换到「我的成绩」后再试。"
                    isErrorStatus = true
                    AppleHaptics.warning()
                } else {
                    previewGrades = grades
                    statusMessage = "成功识别 \(grades.count) 门课程成绩"
                    isErrorStatus = false
                    AppleHaptics.success()
                    showPreview = true
                }
            case .exams:
                let res = ZzuPortalImporter.parseExtractedExamsResult(raw)
                if res.exams.isEmpty {
                    statusMessage = "当前页面未检测到考试安排，请切换到「我的考试」或「考试安排」并等待加载完成后再试。"
                    isErrorStatus = true
                    AppleHaptics.warning()
                } else {
                    previewExams = res.exams
                    statusMessage = "成功识别 \(res.exams.count) 场考试（\(res.sourceLabel)）"
                    isErrorStatus = false
                    AppleHaptics.success()
                    showPreview = true
                }
            }
        }
    }

    private func parsePastedText() {
        switch mode {
        case .courses:
            let courses = ZzuPortalImporter.parseCoursesFromTextOrHtml(pasteText)
            if courses.isEmpty {
                statusMessage = "未能从粘贴内容中识别出课程，请检查格式。"
                isErrorStatus = true
                AppleHaptics.warning()
            } else {
                previewCourses = courses
                detectedSemesterStart = ""
                isErrorStatus = false
                showPreview = true
            }
        case .grades:
            let grades = ZzuPortalImporter.parseGradesFromTextOrHtml(pasteText)
            if grades.isEmpty {
                statusMessage = "未能从粘贴内容中识别出成绩，请检查格式。"
                isErrorStatus = true
                AppleHaptics.warning()
            } else {
                previewGrades = grades
                isErrorStatus = false
                showPreview = true
            }
        case .exams:
            let exams = ZzuPortalImporter.parseExamsFromTextOrHtml(pasteText)
            if exams.isEmpty {
                statusMessage = "未能从粘贴内容中识别出考试信息，请检查是否包含课程名与考试日期。"
                isErrorStatus = true
                AppleHaptics.warning()
            } else {
                previewExams = exams
                isErrorStatus = false
                showPreview = true
            }
        }
    }
}

// MARK: - WKWebView Wrapper

struct PendingJsDialog: Identifiable {
    let id = UUID()
    let message: String
    let isConfirm: Bool
    let onAlertComplete: (() -> Void)?
    let onConfirmComplete: ((Bool) -> Void)?
}

private struct PendingSslChallenge {
    let host: String
    let trust: SecTrust
    let completionHandler: (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
}

final class PortalWebViewController: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    private static let mobileUserAgent =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1"
    private static let desktopUserAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Safari/605.1.15"

    @Published var isLoading = false
    @Published var estimatedProgress: Double = 0
    @Published var canGoBack = false
    @Published var currentUrlString: String
    @Published var desktopMode = false
    @Published var lastErrorMessage: String? = nil
    @Published var activeSslHost: String? = nil
    @Published var activeJsDialog: PendingJsDialog? = nil

    weak var webView: WKWebView?
    private var pendingURL: URL?
    private var progressObservation: NSKeyValueObservation?
    private var trustedSslHosts: Set<String> = []
    private var pendingSslChallenges: [PendingSslChallenge] = []
    private var pendingJsDialogs: [PendingJsDialog] = []

    init(initialUrl: String) {
        self.currentUrlString = initialUrl
        self.pendingURL = URL(string: initialUrl)
        super.init()
    }

    deinit {
        progressObservation?.invalidate()
        drainPendingHandlersSynchronously()
    }

    func attach(webView: WKWebView) {
        self.webView = webView
        applyUserAgent(to: webView)

        progressObservation?.invalidate()
        progressObservation = webView.observe(\.estimatedProgress, options: [.new]) { [weak self] wv, _ in
            DispatchQueue.main.async {
                self?.estimatedProgress = wv.estimatedProgress
            }
        }

        if webView.url == nil {
            let target = pendingURL ?? URL(string: currentUrlString)
            if let target {
                pendingURL = nil
                webView.load(URLRequest(url: target))
            }
        }
    }

    func load(urlString: String) {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let normalized = (trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://"))
            ? trimmed
            : "https://\(trimmed)"
        let url = URL(string: normalized) ??
            normalized.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed).flatMap(URL.init(string:))
        guard let url else {
            DispatchQueue.main.async {
                self.lastErrorMessage = "网址格式无效：\(trimmed)"
            }
            return
        }

        DispatchQueue.main.async {
            self.currentUrlString = normalized
            self.lastErrorMessage = nil
        }

        if let webView {
            pendingURL = nil
            webView.load(URLRequest(url: url))
        } else {
            pendingURL = url
        }
    }

    func toggleDesktopMode() {
        desktopMode.toggle()
        if let webView {
            applyUserAgent(to: webView)
            webView.reload()
        }
    }

    private func applyUserAgent(to webView: WKWebView) {
        webView.customUserAgent = desktopMode ? Self.desktopUserAgent : Self.mobileUserAgent
        webView.configuration.defaultWebpagePreferences.preferredContentMode = desktopMode ? .desktop : .mobile
    }

    func goBack() {
        webView?.goBack()
    }

    func reload() {
        lastErrorMessage = nil
        if let webView {
            if webView.url == nil {
                load(urlString: currentUrlString)
            } else {
                webView.reload()
            }
        }
    }

    func evaluate(js: String, completion: @escaping (String?, Error?) -> Void) {
        guard let webView else {
            DispatchQueue.main.async {
                completion(nil, nil)
            }
            return
        }
        webView.evaluateJavaScript(js) { result, error in
            DispatchQueue.main.async {
                completion(result as? String, error)
            }
        }
    }

    // MARK: - SSL & JS Dialog Resolution

    func approveActiveSslHost() {
        guard let host = activeSslHost else { return }
        trustedSslHosts.insert(host)
        let matching = pendingSslChallenges.filter { $0.host == host }
        pendingSslChallenges.removeAll { $0.host == host }
        for item in matching {
            item.completionHandler(.useCredential, URLCredential(trust: item.trust))
        }
        activeSslHost = pendingSslChallenges.first?.host
    }

    func rejectActiveSslHost() {
        guard let host = activeSslHost else { return }
        let matching = pendingSslChallenges.filter { $0.host == host }
        pendingSslChallenges.removeAll { $0.host == host }
        for item in matching {
            item.completionHandler(.cancelAuthenticationChallenge, nil)
        }
        activeSslHost = pendingSslChallenges.first?.host
        lastErrorMessage = "已取消加载 \(host)（证书未信任）"
    }

    func resolveActiveJsDialog(confirmed: Bool) {
        guard let current = activeJsDialog else { return }
        activeJsDialog = nil
        if current.isConfirm {
            current.onConfirmComplete?(confirmed)
        } else {
            current.onAlertComplete?()
        }
        if !pendingJsDialogs.isEmpty {
            activeJsDialog = pendingJsDialogs.removeFirst()
        }
    }

    func cancelAllPendingHandlers() {
        drainPendingHandlersSynchronously()
        activeSslHost = nil
        activeJsDialog = nil
    }

    private func drainPendingHandlersSynchronously() {
        let sslCopy = pendingSslChallenges
        pendingSslChallenges.removeAll()
        for item in sslCopy {
            item.completionHandler(.cancelAuthenticationChallenge, nil)
        }

        var dialogs: [PendingJsDialog] = []
        if let active = activeJsDialog {
            dialogs.append(active)
        }
        dialogs.append(contentsOf: pendingJsDialogs)
        pendingJsDialogs.removeAll()
        for dialog in dialogs {
            if dialog.isConfirm {
                dialog.onConfirmComplete?(false)
            } else {
                dialog.onAlertComplete?()
            }
        }
    }

    // MARK: - WKNavigationDelegate

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }
        let scheme = (url.scheme ?? "").lowercased()
        let allowedSchemes: Set<String> = ["http", "https", "about", "blob", "data"]
        guard scheme.isEmpty || allowedSchemes.contains(scheme) else {
            decisionHandler(.cancel)
            return
        }
        // Handle target="_blank" links cleanly inside the same WebView
        if navigationAction.targetFrame == nil {
            webView.load(navigationAction.request)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        DispatchQueue.main.async {
            self.isLoading = true
            self.canGoBack = webView.canGoBack
            if let urlStr = webView.url?.absoluteString, !urlStr.isEmpty, urlStr != "about:blank" {
                self.currentUrlString = urlStr
            }
        }
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        DispatchQueue.main.async {
            self.canGoBack = webView.canGoBack
            if let urlStr = webView.url?.absoluteString, !urlStr.isEmpty, urlStr != "about:blank" {
                self.currentUrlString = urlStr
            }
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        DispatchQueue.main.async {
            self.isLoading = false
            self.estimatedProgress = 1.0
            self.canGoBack = webView.canGoBack
            if let urlStr = webView.url?.absoluteString, !urlStr.isEmpty, urlStr != "about:blank" {
                self.currentUrlString = urlStr
            }
        }
        // Re-inject sniffer after DOM is ready so MutationObserver and dynamic iframes are guaranteed to hook
        webView.evaluateJavaScript(ZzuPortalScripts.networkSnifferJS, completionHandler: nil)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        handleNavigationError(error, webView: webView)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handleNavigationError(error, webView: webView)
    }

    private func handleNavigationError(_ error: Error, webView: WKWebView) {
        let nsError = error as NSError
        // Ignore benign cancellations triggered by CAS/SSO redirects or policy handoffs
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled {
            return
        }
        if nsError.domain == "WebKitErrorDomain" && nsError.code == 102 {
            return
        }

        let hint: String
        switch nsError.code {
        case NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost:
            hint = "网络连接已断开，请检查 Wi-Fi 或移动网络后重试。"
        case NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost, NSURLErrorTimedOut:
            hint = "无法连接教务服务器（\(nsError.localizedDescription)）。若在校外请先连接郑大校园网 / VPN，或点右上角在 Safari 打开。"
        case NSURLErrorServerCertificateUntrusted, NSURLErrorSecureConnectionFailed,
             NSURLErrorServerCertificateHasBadDate, NSURLErrorServerCertificateNotYetValid:
            hint = "SSL 证书校验失败（\(nsError.localizedDescription)），请重新加载并在弹窗中选择信任郑大域名。"
        default:
            hint = "页面加载失败：\(nsError.localizedDescription)（若在校外请先连校园网/VPN，或点右上角用 Safari 打开）"
        }

        DispatchQueue.main.async {
            self.isLoading = false
            self.canGoBack = webView.canGoBack
            self.lastErrorMessage = hint
        }
    }

    func webView(
        _ webView: WKWebView,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let serverTrust = challenge.protectionSpace.serverTrust else {
            completionHandler(.performDefaultHandling, nil)
            return
        }

        // If the system already trusts the certificate, proceed normally without prompting
        if SecTrustEvaluateWithError(serverTrust, nil) {
            completionHandler(.performDefaultHandling, nil)
            return
        }

        let host = challenge.protectionSpace.host.lowercased()
        let isZzuDomain = host == "zzu.edu.cn" || host.hasSuffix(".zzu.edu.cn")
        guard isZzuDomain else {
            completionHandler(.performDefaultHandling, nil)
            return
        }

        DispatchQueue.main.async {
            if self.trustedSslHosts.contains(host) {
                completionHandler(.useCredential, URLCredential(trust: serverTrust))
            } else {
                self.pendingSslChallenges.append(
                    PendingSslChallenge(host: host, trust: serverTrust, completionHandler: completionHandler)
                )
                if self.activeSslHost == nil {
                    self.activeSslHost = host
                }
            }
        }
    }

    // MARK: - WKUIDelegate

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if navigationAction.targetFrame == nil || navigationAction.targetFrame?.isMainFrame == false {
            webView.load(navigationAction.request)
        }
        return nil
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptAlertPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping () -> Void
    ) {
        DispatchQueue.main.async {
            let dialog = PendingJsDialog(
                message: message,
                isConfirm: false,
                onAlertComplete: completionHandler,
                onConfirmComplete: nil
            )
            if self.activeJsDialog == nil {
                self.activeJsDialog = dialog
            } else {
                self.pendingJsDialogs.append(dialog)
            }
        }
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptConfirmPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping (Bool) -> Void
    ) {
        DispatchQueue.main.async {
            let dialog = PendingJsDialog(
                message: message,
                isConfirm: true,
                onAlertComplete: nil,
                onConfirmComplete: completionHandler
            )
            if self.activeJsDialog == nil {
                self.activeJsDialog = dialog
            } else {
                self.pendingJsDialogs.append(dialog)
            }
        }
    }
}

private struct PortalWebView: UIViewRepresentable {
    let controller: PortalWebViewController

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.allowsInlineMediaPlayback = true
        config.websiteDataStore = .default()

        let userContent = WKUserContentController()
        let sniffer = WKUserScript(
            source: ZzuPortalScripts.networkSnifferJS,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        userContent.addUserScript(sniffer)
        config.userContentController = userContent

        let wv = WKWebView(frame: .zero, configuration: config)
        wv.navigationDelegate = controller
        wv.uiDelegate = controller
        wv.allowsBackForwardNavigationGestures = true
        controller.attach(webView: wv)
        return wv
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
