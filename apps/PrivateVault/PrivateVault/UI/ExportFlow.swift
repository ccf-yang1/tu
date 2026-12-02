import SwiftUI
import UniformTypeIdentifiers

// MARK: - 导出向导

struct ExportFlow: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss

    private enum Step { case password, scope, progress, done }

    @State private var step: Step = .password
    @State private var password = ""
    @State private var confirmText = ""
    @State private var scopeAll = true
    @State private var categoryID: String? = nil
    @State private var working = false
    @State private var errorText: String?

    private var selectedCount: Int {
        scopeAll ? app.photos.count : app.photos.filter { $0.categoryID == categoryID }.count
    }

    private var exportPasswordOK: Bool {
        PasswordPolicy.validate(password) == nil && confirmText == password
    }

    var body: some View {
        ZStack {
            PV.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                PVNavBar(title: navTitle, backTitle: step == .password ? "取消" : "上一步",
                         onBack: { back() }) {
                    if step == .done {
                        Button("完成") { dismiss() }
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(PV.gold)
                    }
                }

                Group {
                    switch step {
                    case .password: passwordStep
                    case .scope:    scopeStep
                    case .progress: progressStep
                    case .done:     doneStep
                    }
                }
            }
        }
    }

    private var navTitle: String {
        switch step {
        case .password: return "导出加密备份"
        case .scope:    return "导出加密备份"
        case .progress: return "正在导出"
        case .done:     return "导出完成"
        }
    }

    private func back() {
        switch step {
        case .password: dismiss()
        case .scope:    step = .password
        case .progress: break
        case .done:     dismiss()
        }
    }

    // MARK: 第 1 步

    private var passwordStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("第 1 步 · 设置导出密码")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(PV.fg3)
                    .padding(.top, 10)

                PVField(icon: "key.fill", placeholder: "至少 \(PasswordPolicy.minLength) 位",
                        text: $password, secure: true)
                PVField(icon: "key.fill", placeholder: "再输入一次", text: $confirmText,
                        secure: true, ok: !confirmText.isEmpty && confirmText == password)

                PVCallout(kind: .warn,
                          text: "与库密码分开保存。忘记导出密码，这个备份文件就永远打不开，App 也无法帮你恢复。")

                PVCallout(kind: .info,
                          text: "导出文件只包含密文，可以安全地放在电脑或移动硬盘上。")

                PVButton(title: "下一步", enabled: exportPasswordOK) {
                    step = .scope
                }
                .padding(.top, 6)
            }
            .padding(.horizontal, 20)
        }
    }

    // MARK: 第 2 步

    private var scopeStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("第 2 步 · 选择范围")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(PV.fg3)
                    .padding(.top, 10)

                PVCard {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(PV.goldSoft).frame(width: 44, height: 44)
                            Image(systemName: "photo.stack")
                                .font(.system(size: 18)).foregroundColor(PV.gold)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(scopeAll ? "全部照片" : (categoryName ?? "分类"))
                                .font(.system(size: 13.5, weight: .semibold)).foregroundColor(PV.fg)
                            Text("\(selectedCount) 张 · \(Fmt.bytes(app.totalBytes))")
                                .font(.system(size: 11.5)).foregroundColor(PV.fg3)
                        }
                        Spacer()
                    }
                }

                if !app.categories.isEmpty {
                    PVSectionTitle(text: "导出哪个分类")
                    PVCard(padding: 0) {
                        VStack(spacing: 0) {
                            scopeRow(title: "全部照片", selected: scopeAll) {
                                scopeAll = true
                                categoryID = nil
                            }
                            ForEach(app.categories) { c in
                                scopeRow(title: c.name, selected: !scopeAll && categoryID == c.id) {
                                    scopeAll = false
                                    categoryID = c.id
                                }
                            }
                        }
                    }
                }

                PVSectionTitle(text: "提醒")
                PVCallout(kind: .info,
                          text: "导出后建议校验一次：重新导入这个文件，能解开就说明备份是好的。")

                if let errorText {
                    Text(errorText).font(.system(size: 12)).foregroundColor(PV.redText)
                }

                PVButton(title: "开始导出", enabled: selectedCount > 0) {
                    startExport()
                }
                .padding(.top, 6)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 30)
        }
    }

    private var categoryName: String? {
        guard let categoryID else { return nil }
        return app.categories.first { $0.id == categoryID }?.name
    }

    private func scopeRow(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).font(.system(size: 14)).foregroundColor(PV.fg)
                Spacer()
                if selected {
                    Image(systemName: "checkmark").font(.system(size: 13, weight: .semibold))
                        .foregroundColor(PV.gold)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottom) { PVDivider().padding(.leading, 14) }
    }

    private func startExport() {
        step = .progress
        Task {
            let url = await app.exportBackup(password: password, categoryID: scopeAll ? nil : categoryID)
            if url != nil {
                step = .done
            } else {
                errorText = app.errorMessage
                app.clearError()
                step = .scope
            }
        }
    }

    // MARK: 第 3 步

    private var progressStep: some View {
        VStack(spacing: 16) {
            Spacer()
            PVRing(progress: app.exportProgress ?? 0)
            Text("正在加密打包")
                .font(.system(size: 13)).foregroundColor(PV.fg2)
            Text("\(selectedCount) 张")
                .font(.system(size: 11.5)).foregroundColor(PV.fg3)
            Spacer()
            PVCallout(kind: .warn, text: "导出期间请保持 App 在前台，锁屏可能中断。")
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
        }
    }

    // MARK: 第 4 步

    private var doneStep: some View {
        ScrollView {
            VStack(spacing: 14) {
                PVCard {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(PV.greenSoft).frame(width: 40, height: 40)
                            Image(systemName: "checkmark")
                                .font(.system(size: 18, weight: .semibold)).foregroundColor(PV.green)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("备份已生成")
                                .font(.system(size: 14.5, weight: .semibold)).foregroundColor(PV.fg)
                            Text("已加密 · 与库密码无关")
                                .font(.system(size: 11.5)).foregroundColor(PV.fg3)
                        }
                        Spacer()
                    }
                }

                if let url = app.exportedURL {
                    PVCard {
                        HStack(spacing: 10) {
                            Image(systemName: "doc.fill").font(.system(size: 15)).foregroundColor(PV.gold)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(url.lastPathComponent)
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundColor(PV.fg)
                                    .lineLimit(1)
                                Text(Fmt.bytes(AppSettings.lastBackupBytes))
                                    .font(.system(size: 11)).foregroundColor(PV.fg3)
                            }
                            Spacer()
                        }
                    }

                    ShareLink(item: url) {
                        HStack(spacing: 8) {
                            Image(systemName: "square.and.arrow.up").font(.system(size: 15, weight: .semibold))
                            Text("保存到「我的 iPhone」").font(.system(size: 15.5, weight: .semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .foregroundColor(PV.goldDim)
                        .background(PV.gold)
                        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                    }
                }

                PVCallout(kind: .warn,
                          text: "不要存到 iCloud Drive。存进云盘等于把密文又交回云端，虽然打不开，但失去了「数据不出本机」的意义。")

                PVButton(title: "完成", style: .ghost) { dismiss() }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 30)
        }
    }
}

// MARK: - 导入备份

struct ImportBackupView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var showPicker = false
    @State private var fileURL: URL?
    @State private var password = ""
    @State private var working = false
    @State private var errorText: String?
    @State private var result: (Int, Int)?

    var body: some View {
        ZStack {
            PV.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                PVNavBar(title: "导入加密备份", onBack: { dismiss() })

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if let result {
                            PVCallout(kind: .good,
                                      text: "已导入 \(result.0) 张，跳过 \(result.1) 张（已存在）。")
                        }

                        Button {
                            showPicker = true
                        } label: {
                            PVCard {
                                HStack(spacing: 12) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(PV.goldSoft).frame(width: 42, height: 42)
                                        Image(systemName: "doc.badge.plus")
                                            .font(.system(size: 17)).foregroundColor(PV.gold)
                                    }
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(fileURL?.lastPathComponent ?? "选择 .vault 文件")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundColor(PV.fg)
                                            .lineLimit(1)
                                        Text(fileURL == nil ? "从「文件」App 或 Finder 中选取" : "已选择")
                                            .font(.system(size: 11.5)).foregroundColor(PV.fg3)
                                    }
                                    Spacer()
                                    PVChevron()
                                }
                            }
                        }
                        .buttonStyle(.plain)

                        PVSectionTitle(text: "输入这个备份的导出密码")
                        PVField(icon: "key.fill", placeholder: "导出时设置的密码",
                                text: $password, secure: true)

                        PVCallout(kind: .info,
                                  text: "导入后会用当前库的密钥重新加密，之后与原备份文件再无关系。")

                        if let errorText {
                            Text(errorText).font(.system(size: 12)).foregroundColor(PV.redText)
                        }

                        PVButton(title: working ? "正在解密…" : "解密并导入",
                                 enabled: fileURL != nil && !password.isEmpty && !working) {
                            runImport()
                        }
                        .padding(.top, 4)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 30)
                }
            }
        }
        .fileImporter(isPresented: $showPicker,
                      allowedContentTypes: allowedTypes,
                      allowsMultipleSelection: false) { res in
            switch res {
            case .success(let urls):
                guard let url = urls.first else { return }
                let ok = url.startAccessingSecurityScopedResource()
                let dst = FileManager.default.temporaryDirectory
                    .appendingPathComponent("import-\(UUID().uuidString).vault")
                try? FileManager.default.copyItem(at: url, to: dst)
                if ok { url.stopAccessingSecurityScopedResource() }
                fileURL = dst
                errorText = nil
            case .failure(let e):
                errorText = e.localizedDescription
            }
        }
    }

    private var allowedTypes: [UTType] {
        var types: [UTType] = [.data]
        if let t = UTType(filenameExtension: "vault") { types.insert(t, at: 0) }
        return types
    }

    private func runImport() {
        guard let fileURL else { return }
        working = true
        errorText = nil
        Task {
            let r = await app.importBackup(url: fileURL, password: password)
            working = false
            if let r {
                result = r
                password = ""
                try? FileManager.default.removeItem(at: fileURL)
                self.fileURL = nil
            } else {
                errorText = app.errorMessage
                app.clearError()
            }
        }
    }
}
