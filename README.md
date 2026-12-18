# 郑大助手（ZzuCampus）原生 iOS 版

基于开源 Android 项目 [anchend/zzu-campus-helper](https://github.com/anchend/zzu-campus-helper)（v2.1.0）完整移植的 **原生 SwiftUI iOS 应用**（支持 iOS 16.0+），采用 Apple 原生 `.ultraThinMaterial` 液态玻璃、弹簧动效与系统触感反馈，100% 本地存储、无广告、零第三方依赖。

## 已完整移植功能

- **课表管理**：1–10 节周课表、5 天/7 天切换、开学日期自动算周与表头日期、今日下节提醒、单双周与断续周精确支持。
- **内置 `WKWebView` 教务直抓**：保留原版 XHR/Fetch 被动嗅探 + 2D 表格矩阵无损补全脚本，支持登录后直接抓取郑大新版教务课表与成绩单；同时支持文本/HTML/JSON 粘贴导入。
- **DDL 倒计时墙**：作业/实验/考试/竞赛分类、3 天内紧急预警、完成状态切换与编辑。
- **GPA 绩点计算与模拟**：严格对齐郑州大学 2024 官方 4.0 分段制 + 5.0/4.0 线性制、导入成绩默认锁定防误滑、公选/通识选修一键切换「不计绩点」、五级/三级制快速填入与历史学分累计测算。
- **四校区干饭转盘**：完整包含主校区、南校区、北校区、东校区 58 个真实食堂窗口与商圈，支持交互式动画转盘抽签、OpenStreetMap 实时搜店、高德 Web Key 拉取、内置高德/百度网页抓店与分享文案导入。
- **5 套校园主题**：郑大红、眉湖青、银杏金、荷韵粉、博雅蓝，支持浅色 / 深色 / 跟随系统。

---

## 实时预览与一键更新（已集成 GitHub Actions 自动化）

每次推送代码到 `main`（或在 Actions 页面手动点击 **Run workflow**），云端会自动完成单元测试、模拟器构建、真机 IPA 打包、GitHub Release 发布与更新源刷新。

### 方式 A：电脑浏览器直接试玩（Appetize.io，免手机/免下载）

1. 注册并登录 [Appetize.io](https://appetize.io/)（免费账号自带每月免费试玩额度），在后台 **API Token** 页面生成一个 API Token。
2. 打开本仓库的 **Settings → Secrets and variables → Actions**：
   - 在 **Secrets** 中新增：`APPETIZE_API_TOKEN` = 你的 API Token。
3. 推送一次代码（或手动触发 **Build & Publish iOS** 工作流）：
   - 构建完成后，在这次运行的 **Summary（摘要页）** 中会直接显示 **Appetize.io 浏览器在线试玩链接** 以及生成的 `publicKey`。
4. 将这个 `publicKey` 保存到仓库 **Settings → Secrets and variables → Actions → Variables**，命名为 `APPETIZE_PUBLIC_KEY`。
   - 此后每次推送代码，都会自动覆盖更新**同一个试玩链接**，直接在电脑浏览器刷新即可体验最新版。

### 方式 B：iPhone 真机免手动传包（SideStore / AltStore 一键更新）

> 注意：请确保本 GitHub 仓库为 **Public（公开）**，否则 SideStore 无法直接拉取 `source.json` 和 Release 中的 `.ipa`。

1. 推送一次代码让 **Build & Publish iOS** 跑完，仓库根目录会自动生成/更新 `source.json`，同时自动发布对应的 GitHub Release。
2. 在 iPhone 上打开 **SideStore**（或 AltStore）→ **Sources（源）** → 右上角 **+**，添加订阅源地址：
   ```text
   https://raw.githubusercontent.com/Tutoufighter/zzu-campus-helper-inIOS/main/source.json
   ```
3. 首次点击安装「郑大助手」；之后每次代码更新并完成云端构建，只需在手机 SideStore 里下拉刷新并点一下 **Update（更新）**，无需电脑传包。

---

## 手动安装到 iPhone

### 方式一：Windows 电脑（无需 Mac，通过 GitHub Actions 云端打包 `.ipa`）

1. 在 GitHub 上新建一个仓库（公开或私有均可），将本目录 `zzu-campus-helper-ios` 推送上去：
   ```powershell
   cd e:\郑大app\zzu-campus-helper-ios
   git init
   git add .
   git commit -m "Initial native iOS port of ZzuCampus"
   git branch -M main
   git remote add origin https://github.com/<你的用户名>/<仓库名>.git
   git push -u origin main
   ```
2. 打开 GitHub 仓库的 **Actions** 页面，等待 **Build iOS IPA** 工作流跑完（约 2–4 分钟，会自动运行单元测试并打包）。
3. 在运行完成的页面底部 **Artifacts** 区域下载 `ZzuCampus-iOS-v2.1.0-ipa`，解压得到 `ZzuCampus-iOS-v2.1.0.ipa`。
4. 将 `.ipa` 安装到 iPhone（任选其一）：
   - **Sideloadly**（Windows 推荐）：连接 iPhone，拖入 `.ipa`，登录 Apple ID 即可自签安装（免费账号需每 7 天续签一次，开启 Wi-Fi 自动续签即可）。
   - **AltStore / SideStore**：支持在手机端自动续签。
   - **TrollStore（巨魔商店）**：如果设备支持巨魔商店，可直接永久免签安装。
5. 首次打开前，在 iPhone 的 **设置 → 通用 → VPN 与设备管理** 中信任你的开发者证书。

### 方式二：Mac 电脑（使用 Xcode 直接安装）

1. 安装 [XcodeGen](https://github.com/yonaskolb/XcodeGen)：
   ```bash
   brew install xcodegen
   ```
2. 生成并打开工程：
   ```bash
   cd zzu-campus-helper-ios
   xcodegen generate
   open ZzuCampus.xcodeproj
   ```
3. 在 Xcode 的 **Signing & Capabilities** 中选择你的 Apple ID（Team），连接 iPhone 点击 **Run (⌘R)** 即可直接安装。
