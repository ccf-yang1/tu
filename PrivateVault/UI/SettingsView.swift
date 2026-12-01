import SwiftUI

// MARK: - 设置首页

struct SettingsRoot: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss

    var isRoot: Bool = false
    var onNavigate: ((Route) -> Void)? = nil

    private func go(_ r: Route) {
        if let onNavigate { onNavigate(r) }
    }

    var body: some View {
        ZStack {
            PV.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                if isRoot {
                    PVHeader(title: "设置")
                } else {
                    PVNavBar(title: "设置", onBack: { dismiss() })
                }

                ScrollView {
                    VStack(spacing: 0) {
                        backupCard

                        PVSectionTitle(text: "安全")
                        group {
                            row(icon: "key.fill", gold: true, title: "修改密码",
                                sub: "只重新包裹密钥，不重加密照片") { go(.changePassword) }
                            row(icon: "circle.grid.3x3.fill", gold: app.hasPattern, title: "图案锁",
                                sub: app.hasPattern ? "已启用 · 绑定本机" : "未启用") { go(.patternSettings) }
                            row(icon: "timer", gold: false, title: "自动锁定",
                                sub: nil,
                                value: AppSettings.autoLockSeconds == 0 ? "立即" : "\(AppSettings.autoLockSeconds) 秒") { go(.autoLock) }
                        }

                        PVSectionTitle(text: "数据")
                        group {
                            row(icon: "square.and.arrow.up", gold: true, title: "导出加密备份",
                                sub: "生成 .vault 文件，密码独立") { go(.export) }
                            row(icon: "square.and.arrow.down", gold: false, title: "导入加密备份",
                                sub: "从 .vault 恢复") { go(.importBackup) }
                            row(icon: "internaldrive", gold: false, title: "存储用量",
                                value: Fmt.bytes(app.totalBytes)) { go(.storage) }
                            row(icon: "trash", gold: false, title: "回收站",
                                value: app.trashedCount > 0 ? "\(app.trashedCount) 项" : "空") { go(.trash) }
                        }

                        PVSectionTitle(text: "关于")
                        group {
                            row(icon: "checkmark.shield.fill", gold: false, title: "健康检查",
                                sub: "验证备份排除、密钥与索引") { go(.health) }
                            row(icon: "info.circle", gold: false, title: "版本",
                                value: "1.0 (1)") { }
                            row(icon: "lock.fill", gold: false, title: "立即锁定", value: "") {
                                app.lock()
                            }
                        }

                        Text("PrivateVault · 自用构建\n数据只存在这台设备上，不联网、不上传")
                            .font(.system(size: 10.5))
                            .foregroundColor(PV.fg3.opacity(0.75))
                            .multilineTextAlignment(.center)
                            .lineSpacing(2)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 26)
                            .padding(.bottom, 30)
                    }
                    .padding(.horizontal, 20)
                }
            }
        }
    }

    private var backupCard: some View {
        PVCard {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(PV.goldSoft).frame(width: 36, height: 36)
                    Image(systemName: "archivebox.fill")
                        .font(.system(size: 15)).foregroundColor(PV.gold)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("上次备份").font(.system(size: 13, weight: .semibold)).foregroundColor(PV.fg)
                    Text(backupSubtitle).font(.system(size: 11.5)).foregroundColor(PV.fg3)
                }
                Spacer(minLength: 4)
                Button {
                    go(.export)
                } label: {
                    Text("去导出")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(PV.gold)
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .background(PV.goldSoft)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 2)
    }

    private var backupSubtitle: String {
        guard let d = AppSettings.lastBackupAt else { return "从未导出 · 建议尽快做一次" }
        return "\(Fmt.day(d)) · \(Fmt.bytes(AppSettings.lastBackupBytes))"
    }

    private func group<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        PVCard(padding: 0) {
            VStack(spacing: 0) {
                content()
            }
            .padding(.horizontal, 14)
        }
    }

    private func row(icon: String, gold: Bool, title: String, sub: String? = nil,
                     value: String = "", action: @escaping () -> Void) -> some View {
        Button(action: action) {
            PVRow(icon: icon,
                  tint: gold ? PV.gold : PV.fg2,
                  iconBg: gold ? PV.goldSoft : PV.s2,
                  title: title, subtitle: sub) {
                HStack(spacing: 6) {
                    if !value.isEmpty {
                        Text(value).font(.system(size: 13)).foregroundColor(PV.fg3)
                    }
                    PVChevron()
                }
            }
            .overlay(alignment: .bottom) { PVDivider().padding(.leading, 42) }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 自动锁定

struct AutoLockView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var value = AppSettings.autoLockSeconds

    private let options: [(Int, String)] = [(0, "立即"), (30, "30 秒"), (60, "1 分钟"), (300, "5 分钟")]

    var body: some View {
        ZStack {
            PV.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                PVNavBar(title: "自动锁定", onBack: { dismiss() })

                ScrollView {
                    VStack(spacing: 0) {
                        Text("切到后台超过设定时间后，回来需要重新解锁。")
                            .font(.system(size: 11.5))
                            .foregroundColor(PV.fg3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.bottom, 12)

                        PVCard(padding: 0) {
                            VStack(spacing: 0) {
                                ForEach(options, id: \.0) { opt in
                                    Button {
                                        value = opt.0
                                        AppSettings.autoLockSeconds = opt.0
                                    } label: {
                                        HStack {
                                            Text(opt.1).font(.system(size: 14.5)).foregroundColor(PV.fg)
                                            Spacer()
                                            if value == opt.0 {
                                                Image(systemName: "checkmark")
                                                    .font(.system(size: 14, weight: .semibold))
                                                    .foregroundColor(PV.gold)
                                            }
                                        }
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 14)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .overlay(alignment: .bottom) { PVDivider().padding(.leading, 14) }
                                }
                            }
                        }

                        PVCallout(kind: .info, text: "「立即」最安全：切出去再回来就必须重新解锁。")
                            .padding(.top, 16)
                    }
                    .padding(.horizontal, 20)
                }
            }
        }
    }
}

// MARK: - 修改密码

struct ChangePasswordView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss

    private enum Mode { case normal, viaPattern }

    @State private var mode: Mode = .normal
    @State private var current = ""
    @State private var newPassword = ""
    @State private var confirmText = ""
    @State private var pattern: [Int] = []
    @State private var working = false
    @State private var errorText: String?

    var body: some View {
        ZStack {
            PV.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                PVNavBar(title: mode == .normal ? "修改密码" : "用图案重设", onBack: { dismiss() })

                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if mode == .normal {
                            PVSectionTitle(text: "当前密码")
                            PVField(icon: "key.fill", placeholder: "当前密码", text: $current, secure: true)
                        } else {
                            Text("画出你的图案，验证通过后即可设置新密码。")
                                .font(.system(size: 12.5))
                                .foregroundColor(PV.fg2)
                                .padding(.top, 8)
                            PatternPad(points: $pattern) { pts in
                                pattern = pts
                            }
                            .frame(maxWidth: 260)
                            .frame(maxWidth: .infinity)
                        }

                        PVSectionTitle(text: "新密码")
                        PVField(icon: "key.fill", placeholder: "至少 \(PasswordPolicy.minLength) 位",
                                text: $newPassword, secure: true)
                        PVField(icon: "key.fill", placeholder: "再输入一次",
                                text: $confirmText, secure: true,
                                ok: !confirmText.isEmpty && confirmText == newPassword)

                        if let errorText {
                            Text(errorText).font(.system(size: 12)).foregroundColor(PV.redText)
                        }

                        PVCallout(kind: .info,
                                  text: "改密码只会重新包裹数据密钥，不会重加密任何一张照片，通常 1 秒内完成。")

                        PVButton(title: working ? "处理中…" : "确认修改",
                                 enabled: canSubmit && !working) {
                            submit()
                        }
                        .padding(.top, 6)

                        if mode == .normal && app.hasPattern {
                            Button {
                                mode = .viaPattern
                                errorText = nil
                            } label: {
                                Text("忘记当前密码？用图案重设")
                                    .font(.system(size: 12.5))
                                    .foregroundColor(PV.gold)
                                    .frame(maxWidth: .infinity)
                                    .padding(.top, 10)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 30)
                }
            }
        }
    }

    private var canSubmit: Bool {
        if PasswordPolicy.validate(newPassword) != nil { return false }
        if confirmText != newPassword { return false }
        if mode == .normal { return !current.isEmpty }
        return pattern.count >= PatternCode.minPoints
    }

    private func submit() {
        working = true
        Task {
            let ok: Bool
            if mode == .normal {
                ok = await app.changePassword(current: current, new: newPassword)
            } else {
                ok = await app.resetPassword(pattern: pattern, new: newPassword)
            }
            working = false
            if ok {
                dismiss()
            } else {
                errorText = app.errorMessage
                app.clearError()
            }
        }
    }
}

// MARK: - 图案锁设置

struct PatternSettingsView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var password = ""
    @State private var points: [Int] = []
    @State private var stage: Stage = .idle
    @State private var firstPattern: [Int] = []
    @State private var working = false
    @State private var errorText: String?

    private enum Stage { case idle, draw, confirm }

    var body: some View {
        ZStack {
            PV.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                PVNavBar(title: "图案锁", onBack: { dismiss() })

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        PVCard {
                            HStack(spacing: 12) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(app.hasPattern ? PV.greenSoft : PV.s2)
                                        .frame(width: 34, height: 34)
                                    Image(systemName: app.hasPattern ? "checkmark.shield.fill" : "circle.grid.3x3")
                                        .font(.system(size: 15))
                                        .foregroundColor(app.hasPattern ? PV.green : PV.fg3)
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(app.hasPattern ? "图案锁已启用" : "图案锁未启用")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(PV.fg)
                                    Text(app.hasPattern ? "解锁时可用图案代替密码" : "启用后解锁更快")
                                        .font(.system(size: 11.5))
                                        .foregroundColor(PV.fg3)
                                }
                                Spacer()
                            }
                        }

                        if stage == .idle {
                            PVSectionTitle(text: "身份验证")
                            PVField(icon: "key.fill", placeholder: "输入主密码", text: $password, secure: true)

                            PVButton(title: app.hasPattern ? "更换图案" : "设置图案",
                                     enabled: !password.isEmpty) {
                                verifyThenDraw()
                            }

                            if app.hasPattern {
                                PVButton(title: "关闭图案锁", style: .danger, enabled: !password.isEmpty) {
                                    removePattern()
                                }
                            }

                            PVCallout(kind: .info,
                                      text: "图案绑定在这台设备的钥匙串里。换机或重装后图案会失效，用密码解锁即可重新设置。")
                                .padding(.top, 4)

                            PVCallout(kind: .warn,
                                      text: "图案的组合数远少于密码。因此它只作为快捷方式：真正保护数据的是密码 + 加密本身。")
                        } else {
                            Text(stage == .draw ? "画出新图案（至少 4 个点）" : "再画一次确认")
                                .font(.system(size: 12.5))
                                .foregroundColor(PV.fg2)
                                .frame(maxWidth: .infinity, alignment: .center)

                            PatternPad(points: $points) { pts in
                                handleDraw(pts)
                            }
                            .frame(maxWidth: 280)
                            .frame(maxWidth: .infinity)

                            if let errorText {
                                Text(errorText)
                                    .font(.system(size: 12))
                                    .foregroundColor(PV.redText)
                                    .frame(maxWidth: .infinity, alignment: .center)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 30)
                }
            }
        }
    }

    private func verifyThenDraw() {
        errorText = nil
        stage = .draw
        points = []
    }

    private func handleDraw(_ pts: [Int]) {
        if stage == .draw {
            firstPattern = pts
            points = []
            stage = .confirm
        } else {
            guard pts == firstPattern else {
                errorText = "两次图案不一致"
                firstPattern = []
                points = []
                stage = .draw
                return
            }
            save(pts)
        }
    }

    private func save(_ pts: [Int]) {
        working = true
        Task {
            let ok = await app.setPattern(pts, password: password)
            working = false
            if ok {
                dismiss()
            } else {
                errorText = app.errorMessage
                app.clearError()
                stage = .idle
            }
        }
    }

    private func removePattern() {
        Task {
            let ok = await app.removePattern(password: password)
            if ok { dismiss() }
            else {
                errorText = app.errorMessage
                app.clearError()
            }
        }
    }
}

// MARK: - 存储用量

struct StorageView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var breakdown: (media: Int64, thumbs: Int64, other: Int64) = (0, 0, 0)

    private var total: Int64 { breakdown.media + breakdown.thumbs + breakdown.other }

    var body: some View {
        ZStack {
            PV.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                PVNavBar(title: "存储用量", onBack: { dismiss() })

                ScrollView {
                    VStack(spacing: 0) {
                        VStack(spacing: 4) {
                            Text(Fmt.bytes(total))
                                .font(.system(size: 40, weight: .bold))
                                .foregroundColor(PV.fg)
                                .tracking(-1)
                            Text("\(app.photos.count) 张照片")
                                .font(.system(size: 11.5))
                                .foregroundColor(PV.fg3)
                        }
                        .padding(.vertical, 18)

                        GeometryReader { geo in
                            HStack(spacing: 2) {
                                let t = max(1, Double(total))
                                Rectangle().fill(PV.gold)
                                    .frame(width: geo.size.width * Double(breakdown.media) / t)
                                Rectangle().fill(Color(hex: 0x7C8AA5))
                                    .frame(width: geo.size.width * Double(breakdown.thumbs) / t)
                                Rectangle().fill(PV.s3)
                            }
                            .frame(height: 10)
                            .clipShape(Capsule())
                        }
                        .frame(height: 10)

                        VStack(spacing: 0) {
                            legend(color: PV.gold, title: "原图密文", value: Fmt.bytes(breakdown.media))
                            legend(color: Color(hex: 0x7C8AA5), title: "缩略图密文", value: Fmt.bytes(breakdown.thumbs))
                            legend(color: PV.s3, title: "索引与临时文件", value: Fmt.bytes(breakdown.other))
                        }
                        .padding(.top, 16)

                        PVCard {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("本机可用空间").font(.system(size: 13, weight: .semibold))
                                        .foregroundColor(PV.fg)
                                    Text("导入前会预留 10% 余量").font(.system(size: 11.5))
                                        .foregroundColor(PV.fg3)
                                }
                                Spacer()
                                Text(Fmt.bytes(DiskSpace.freeBytes()))
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(PV.fg)
                            }
                        }
                        .padding(.top, 16)

                        PVButton(title: "清理残留临时文件", icon: "trash", style: .ghost) {
                            Task {
                                await app.cleanTemp()
                                await load()
                            }
                        }
                        .padding(.top, 14)
                    }
                    .padding(.horizontal, 20)
                }
            }
        }
        .task { await load() }
    }

    private func load() async {
        breakdown = await app.storageBreakdown()
    }

    private func legend(color: Color, title: String, value: String) -> some View {
        HStack(spacing: 9) {
            RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 9, height: 9)
            Text(title).font(.system(size: 13.5)).foregroundColor(PV.fg2)
            Spacer()
            Text(value).font(.system(size: 13)).foregroundColor(PV.fg3)
        }
        .padding(.vertical, 9)
    }
}

// MARK: - 健康检查

struct HealthView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var items: [HealthItem] = []
    @State private var loading = true

    private var allOK: Bool { items.allSatisfy(\.ok) }

    var body: some View {
        ZStack {
            PV.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                PVNavBar(title: "健康检查", onBack: { dismiss() })

                ScrollView {
                    VStack(spacing: 12) {
                        PVCard {
                            HStack(spacing: 12) {
                                ZStack {
                                    Circle().fill(allOK ? PV.greenSoft : PV.redSoft).frame(width: 38, height: 38)
                                    Image(systemName: allOK ? "checkmark" : "exclamationmark")
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundColor(allOK ? PV.green : PV.redText)
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(allOK ? "全部通过" : "有项目未通过")
                                        .font(.system(size: 14, weight: .semibold)).foregroundColor(PV.fg)
                                    Text("\(items.count) 项检查").font(.system(size: 11.5)).foregroundColor(PV.fg3)
                                }
                                Spacer()
                            }
                        }

                        PVCard(padding: 0) {
                            VStack(spacing: 0) {
                                ForEach(items) { item in
                                    HStack(alignment: .top, spacing: 10) {
                                        Image(systemName: item.ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                                            .font(.system(size: 15))
                                            .foregroundColor(item.ok ? PV.green : PV.red)
                                            .padding(.top, 1)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.title).font(.system(size: 13.5)).foregroundColor(PV.fg)
                                            Text(item.detail).font(.system(size: 11.5)).foregroundColor(PV.fg3)
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                        Spacer(minLength: 0)
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 12)
                                    .overlay(alignment: .bottom) { PVDivider().padding(.leading, 14) }
                                }
                            }
                        }

                        PVButton(title: loading ? "检查中…" : "重新检查",
                                 icon: "arrow.clockwise", style: .ghost, enabled: !loading) {
                            Task { await run() }
                        }
                        .padding(.top, 6)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 30)
                }
            }
        }
        .task { await run() }
    }

    private func run() async {
        loading = true
        items = await app.healthCheck()
        loading = false
    }
}

// MARK: - 回收站

struct TrashView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var showEmptyConfirm = false

    private var items: [PhotoRecord] { app.index?.trashedPhotos ?? [] }

    var body: some View {
        ZStack {
            PV.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                PVNavBar(title: "回收站", onBack: { dismiss() }) {
                    if !items.isEmpty {
                        Button("清空") { showEmptyConfirm = true }
                            .font(.system(size: 14))
                            .foregroundColor(PV.redText)
                    }
                }

                if items.isEmpty {
                    PVEmptyState(icon: "trash", title: "回收站是空的",
                                 message: "删除的照片会在这里保留 7 天，之后自动清除。")
                } else {
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 3),
                                  spacing: 2) {
                            ForEach(items) { p in
                                PhotoCell(photo: p)
                                    .overlay(alignment: .bottom) {
                                        Text(p.deletedAt.map { Fmt.relative($0) } ?? "")
                                            .font(.system(size: 9))
                                            .foregroundColor(.white.opacity(0.85))
                                            .padding(.vertical, 3)
                                            .frame(maxWidth: .infinity)
                                            .background(Color.black.opacity(0.45))
                                    }
                                    .onTapGesture {
                                        Task { await app.restore([p.id]) }
                                    }
                            }
                        }
                        Text("点一下即可恢复。7 天后自动永久删除。")
                            .font(.system(size: 11))
                            .foregroundColor(PV.fg3)
                            .padding(.top, 14)
                    }
                }
            }
        }
        .confirmationDialog("清空回收站？", isPresented: $showEmptyConfirm, titleVisibility: .visible) {
            Button("永久删除 \(items.count) 项", role: .destructive) {
                Task { await app.emptyTrash() }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("此操作不可撤销。")
        }
    }
}
