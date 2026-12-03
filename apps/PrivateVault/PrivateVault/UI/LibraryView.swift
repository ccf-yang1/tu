import SwiftUI
import PhotosUI
import UIKit

// MARK: - 路由

enum Route: Hashable {
    case categories
    case categoryDetail(String)
    case cleanup
    case cleanupBatch(String)
    case settings
    case autoLock
    case changePassword
    case patternSettings
    case storage
    case health
    case trash
    case export
    case importBackup
}

// MARK: - 主界面

struct MainView: View {
    @EnvironmentObject private var app: AppModel

    private enum Tab { case library, timeline, cleanup, settings }

    @State private var tab: Tab = .library
    @State private var path = NavigationPath()

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showPicker = false
    @State private var importing = false
    @State private var finishedReport: ImportReport?
    @State private var viewerStart: PhotoRecord?

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                PV.bg.ignoresSafeArea()

                VStack(spacing: 0) {
                    switch tab {
                    case .library:  libraryTab
                    case .timeline: timelineTab
                    case .cleanup:  cleanupTab
                    case .settings: SettingsRoot(isRoot: true, onNavigate: { path.append($0) })
                    }
                    tabBar
                }

                if importing { importingOverlay }
            }
            .toolbar(.hidden, for: .navigationBar)
            .pvSwipeBack()
            .navigationDestination(for: Route.self) { route in
                destination(route)
            }
        }
        .sheet(isPresented: $showPicker) {
            PhotoPickerView { results in
                showPicker = false
                handlePicked(results)
            }
        }
        .fullScreenCover(item: $finishedReport) { report in
            ImportResultView(report: report) {
                finishedReport = nil
            }
        }
        .fullScreenCover(item: $viewerStart) { photo in
            ViewerScreen(startID: photo.id, photos: app.photos)
        }
    }

    // MARK: 相册 Tab

    private var libraryTab: some View {
        VStack(spacing: 0) {
            PVHeader(title: "相册", subtitle: subtitle) {
                PVIconButton(icon: "folder") { path.append(Route.categories) }
                PVIconButton(icon: "plus", primary: true) { showPicker = true }
            }

            if app.pendingCleanupCount > 0 {
                Button {
                    tab = .cleanup
                } label: {
                    HStack(spacing: 11) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 14))
                            .foregroundColor(PV.redText)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(app.pendingCleanupCount) 张原图待清理")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(Color(hex: 0xFFD9CF))
                            Text("相册里还留着，仍会同步到 iCloud")
                                .font(.system(size: 11.5))
                                .foregroundColor(Color(hex: 0xE9A493))
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(Color(hex: 0xC97F6C))
                    }
                    .padding(.horizontal, 13)
                    .padding(.vertical, 11)
                    .background(PV.redSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(PV.red.opacity(0.26), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
            }

            if app.photos.isEmpty {
                PVEmptyState(icon: "photo.on.rectangle.angled",
                             title: "还没有照片",
                             message: "点右上角 ＋ 从系统相册选择。\n原图不会被修改，也不会被上传。",
                             actionTitle: "导入照片") {
                    showPicker = true
                }
            } else {
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 3),
                              spacing: 2) {
                        ForEach(app.photos) { photo in
                            PhotoCell(photo: photo)
                                .onTapGesture { viewerStart = photo }
                                .contextMenu {
                                    Button(role: .destructive) {
                                        Task { await app.delete([photo.id]) }
                                    } label: {
                                        Label("删除", systemImage: "trash")
                                    }
                                }
                        }
                    }
                    .padding(.bottom, 12)
                }
            }
        }
    }

    private var subtitle: String {
        if app.photos.isEmpty { return "0 张 · 空保险库" }
        return "\(app.photos.count) 张 · \(Fmt.bytes(app.totalBytes)) · 已加密"
    }

    // MARK: 时间线 Tab

    private var timelineTab: some View {
        VStack(spacing: 0) {
            PVHeader(title: "时间", subtitle: "按导入月份归档")
            if app.photos.isEmpty {
                PVEmptyState(icon: "clock", title: "暂无内容", message: "导入照片后会按月份自动归档。")
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(app.index?.groupedByMonth() ?? [], id: \.key) { group in
                            Text("\(group.title) · \(group.photos.count) 张")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(PV.fg3)
                                .padding(.horizontal, 20)
                                .padding(.top, 16)
                                .padding(.bottom, 8)

                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 3),
                                      spacing: 2) {
                                ForEach(group.photos) { photo in
                                    PhotoCell(photo: photo)
                                        .onTapGesture { viewerStart = photo }
                                }
                            }
                        }
                    }
                    .padding(.bottom, 14)
                }
            }
        }
    }

    // MARK: 待清理 Tab

    private var cleanupTab: some View {
        CleanupRoot(onOpenBatch: { path.append(Route.cleanupBatch($0)) })
    }

    // MARK: TabBar

    private var tabBar: some View {
        HStack(spacing: 0) {
            tabItem(.library, icon: "square.grid.2x2.fill", label: "相册", badge: 0)
            tabItem(.timeline, icon: "clock.fill", label: "时间", badge: 0)
            tabItem(.cleanup, icon: "exclamationmark.triangle.fill", label: "待清理",
                    badge: app.pendingCleanupCount)
            tabItem(.settings, icon: "slider.horizontal.3", label: "设置", badge: 0)
        }
        .padding(.top, 8)
        .padding(.bottom, 24)
        .background(
            PV.panel.opacity(0.97)
                .overlay(alignment: .top) { Rectangle().fill(PV.line).frame(height: 0.7) }
                .ignoresSafeArea(edges: .bottom)
        )
    }

    private func tabItem(_ t: Tab, icon: String, label: String, badge: Int) -> some View {
        Button {
            if t == .settings && tab == .settings { return }
            tab = t
        } label: {
            VStack(spacing: 4) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: icon)
                        .font(.system(size: 19, weight: .medium))
                        .frame(width: 26, height: 24)
                    if badge > 0 {
                        Text(badge > 99 ? "99+" : "\(badge)")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 4)
                            .frame(height: 15)
                            .background(PV.red)
                            .clipShape(Capsule())
                            .offset(x: 10, y: -5)
                    }
                }
                Text(label).font(.system(size: 10, weight: .medium))
            }
            .foregroundColor(tab == t ? PV.gold : PV.fg3)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: 导入

    private func handlePicked(_ results: [PHPickerResult]) {
        // 必须先收起选择器：用户点「取消」时也要关掉，否则会卡在 sheet 上
        showPicker = false
        guard !results.isEmpty else { return }
        importing = true
        Task {
            let outcome = await PhotoImporter.collect(results)
            guard !outcome.sources.isEmpty else {
                importing = false
                app.errorMessage = """
                这 \(max(outcome.failed, results.count)) 张照片没能读取。
                如果原图还在 iCloud 里没下载完，请先在「照片」中打开一次，或连上 Wi-Fi 等下载完成后再导入。
                """
                return
            }
            let report = await app.importPhotos(outcome.sources)
            importing = false
            if let report {
                finishedReport = ImportReport(batch: report.batch,
                                              failed: report.failed + outcome.failed)
            }
        }
    }

    private var importingOverlay: some View {
        ZStack {
            Color.black.opacity(0.72).ignoresSafeArea()
            VStack(spacing: 18) {
                PVRing(progress: progressValue, size: 118, lineWidth: 6)
                Text(progressText)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(PV.fg)
                Text("加密中，请勿退出")
                    .font(.system(size: 11.5))
                    .foregroundColor(PV.fg3)
            }
            .padding(28)
            .background(PV.s1)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(PV.line2, lineWidth: 1)
            )
        }
    }

    private var progressValue: Double {
        guard let p = app.importProgress, p.total > 0 else { return 0 }
        return Double(p.done) / Double(p.total)
    }

    private var progressText: String {
        guard let p = app.importProgress else { return "准备中" }
        return "\(p.done) / \(p.total) 张"
    }

    // MARK: 路由目标

    /// 二级页统一隐藏系统导航栏：返回按钮只保留 PVNavBar 里那一个。
    /// 同时挂上 pvSwipeBack()，隐藏导航栏后系统会禁用左滑返回，需要手动恢复。
    private func destination(_ route: Route) -> some View {
        routeContent(route)
            .toolbar(.hidden, for: .navigationBar)
            .pvSwipeBack()
    }

    @ViewBuilder
    private func routeContent(_ route: Route) -> some View {
        switch route {
        case .categories:
            CategoriesView(path: $path)
        case .categoryDetail(let id):
            CategoryDetailView(categoryID: id)
        case .cleanup:
            CleanupRoot(onOpenBatch: { path.append(Route.cleanupBatch($0)) }, embedded: true)
        case .cleanupBatch(let id):
            CleanupBatchView(batchID: id)
        case .settings:
            SettingsRoot(isRoot: false, onNavigate: { path.append($0) })
        case .autoLock:
            AutoLockView()
        case .changePassword:
            ChangePasswordView()
        case .patternSettings:
            PatternSettingsView()
        case .storage:
            StorageView()
        case .health:
            HealthView()
        case .trash:
            TrashView()
        case .export:
            ExportFlow()
        case .importBackup:
            ImportBackupView()
        }
    }
}

// MARK: - 缩略图单元

struct PhotoCell: View {
    let photo: PhotoRecord
    @EnvironmentObject private var app: AppModel
    @State private var image: UIImage?

    var body: some View {
        Rectangle()
            .fill(PV.s2)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    ProgressView().tint(PV.fg3).scaleEffect(0.7)
                }
            }
            .clipped()
            .contentShape(Rectangle())
            .task(id: photo.id) {
                if image == nil {
                    image = await app.thumbnail(for: photo.id)
                }
            }
    }
}

// MARK: - 分类

struct CategoriesView: View {
    @EnvironmentObject private var app: AppModel
    @Binding var path: NavigationPath
    @State private var newName = ""
    @State private var showNew = false

    var body: some View {
        ZStack {
            PV.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                PVNavBar(title: "分类", onBack: { path.removeLast() }) {
                    Button("新建") { showNew = true }
                        .font(.system(size: 14))
                        .foregroundColor(PV.gold)
                }

                ScrollView {
                    VStack(spacing: 0) {
                        row(icon: "photo.on.rectangle", gold: false,
                            title: "全部照片", sub: "\(app.photos.count) 张") { }

                        ForEach(app.categories) { c in
                            let count = app.photos.filter { $0.categoryID == c.id }.count
                            row(icon: "folder.fill", gold: true, title: c.name, sub: "\(count) 张") {
                                path.append(Route.categoryDetail(c.id))
                            }
                        }

                        if app.categories.isEmpty {
                            Text("还没有分类。分类名同样加密存储，不会出现在明文索引里。")
                                .font(.system(size: 11.5))
                                .foregroundColor(PV.fg3)
                                .lineSpacing(2)
                                .padding(.top, 16)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }
        }
        .alert("新建分类", isPresented: $showNew) {
            TextField("名称", text: $newName)
            Button("取消", role: .cancel) { newName = "" }
            Button("创建") {
                let n = newName
                newName = ""
                Task { await app.createCategory(n) }
            }
        }
    }

    private func row(icon: String, gold: Bool, title: String, sub: String,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            PVRow(icon: icon,
                  tint: gold ? PV.gold : PV.fg2,
                  iconBg: gold ? PV.goldSoft : PV.s2,
                  title: title, subtitle: sub) {
                PVChevron()
            }
            .overlay(alignment: .bottom) { PVDivider().padding(.leading, 42) }
        }
        .buttonStyle(.plain)
    }
}

struct CategoryDetailView: View {
    @EnvironmentObject private var app: AppModel
    let categoryID: String
    @Environment(\.dismiss) private var dismiss
    @State private var viewerStart: PhotoRecord?

    private var photos: [PhotoRecord] {
        app.photos.filter { $0.categoryID == categoryID }
    }

    private var name: String {
        app.categories.first { $0.id == categoryID }?.name ?? "分类"
    }

    var body: some View {
        ZStack {
            PV.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                PVNavBar(title: name, onBack: { dismiss() }) {
                    Button {
                        Task {
                            await app.deleteCategory(categoryID)
                            dismiss()
                        }
                    } label: {
                        Image(systemName: "trash").font(.system(size: 14))
                    }
                    .foregroundColor(PV.redText)
                }

                if photos.isEmpty {
                    PVEmptyState(icon: "folder", title: "空分类",
                                 message: "在照片查看页可以把它加入这个分类。")
                } else {
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 3),
                                  spacing: 2) {
                            ForEach(photos) { p in
                                PhotoCell(photo: p).onTapGesture { viewerStart = p }
                            }
                        }
                    }
                }
            }
        }
        .fullScreenCover(item: $viewerStart) { p in
            ViewerScreen(startID: p.id, photos: photos)
        }
    }
}
