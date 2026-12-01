import SwiftUI

struct SetupFlow: View {
    @EnvironmentObject private var app: AppModel

    private enum Step { case welcome, password, confirm, pattern, patternConfirm, done }

    @State private var step: Step = .welcome
    @State private var password = ""
    @State private var confirmText = ""
    @State private var agreed = false
    @State private var working = false
    @State private var errorText: String?

    @State private var patternFirst: [Int] = []
    @State private var pendingPattern: [Int]? = nil

    var body: some View {
        ZStack {
            PV.bg.ignoresSafeArea()
            Group {
                switch step {
                case .welcome:        welcome
                case .password:       passwordStep
                case .confirm:        confirmStep
                case .pattern:        patternStep
                case .patternConfirm: patternConfirmStep
                case .done:           doneStep
                }
            }
            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                    removal: .opacity))
        }
        .animation(.easeInOut(duration: 0.22), value: step)
    }

    // MARK: 欢迎

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 20)

            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0x2A3140), Color(hex: 0x151922)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 76, height: 76)
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(PV.line2, lineWidth: 1)
                    .frame(width: 76, height: 76)
                Image(systemName: "lock.fill")
                    .font(.system(size: 32, weight: .medium))
                    .foregroundColor(PV.gold)
            }
            .padding(.bottom, 22)

            Text("PrivateVault")
                .font(.system(size: 31, weight: .bold))
                .foregroundColor(PV.fg)
                .tracking(-0.6)
                .padding(.bottom, 6)

            Text("照片只留在这台手机上。\n不联网、不进备份、不进系统相册。")
                .font(.system(size: 13.5))
                .foregroundColor(PV.fg2)
                .lineSpacing(4)
                .padding(.bottom, 26)

            VStack(alignment: .leading, spacing: 16) {
                feature(icon: "icloud.slash", title: "零相册权限",
                        detail: "导入用系统选择器，App 看不到你的相册")
                feature(icon: "checkmark.shield.fill", title: "本地认证加密",
                        detail: "每张图独立加密，文件被拷走也是乱码")
                feature(icon: "archivebox.fill", title: "排除 iCloud 备份",
                        detail: "云上不会有任何副本")
            }

            Spacer(minLength: 24)

            PVButton(title: "设置主密码") {
                step = .password
            }
            .padding(.bottom, 10)

            Text("无需注册 · 不上传任何数据")
                .font(.system(size: 11.5))
                .foregroundColor(PV.fg3)
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 26)
        .padding(.bottom, 18)
    }

    private func feature(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15))
                .foregroundColor(PV.gold)
                .frame(width: 20)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13.5, weight: .semibold)).foregroundColor(PV.fg)
                Text(detail).font(.system(size: 11.5)).foregroundColor(PV.fg3)
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: 设置密码

    private var passwordStep: some View {
        VStack(alignment: .leading, spacing: 0) {
            nav(title: "设置主密码", back: { step = .welcome })

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("至少 \(PasswordPolicy.minLength) 位。建议用 4~5 个不相关的词组成口令句，比符号混合更好记也更难破解。")
                        .font(.system(size: 13))
                        .foregroundColor(PV.fg2)
                        .lineSpacing(3)
                        .padding(.top, 8)

                    PVField(icon: "key.fill", placeholder: "输入主密码", text: $password, secure: true)
                    strengthMeter

                    PVCallout(kind: .warn,
                              text: "忘记密码 = 数据永久丢失。没有找回途径，也无法通过任何方式恢复。")

                    Button {
                        agreed.toggle()
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(agreed ? PV.gold : PV.s2)
                                    .frame(width: 22, height: 22)
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .stroke(agreed ? Color.clear : PV.line2, lineWidth: 1)
                                    .frame(width: 22, height: 22)
                                if agreed {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundColor(PV.goldDim)
                                }
                            }
                            Text("我已了解：密码丢失后，保险库内所有照片无法恢复")
                                .font(.system(size: 12.5))
                                .foregroundColor(PV.fg2)
                                .multilineTextAlignment(.leading)
                                .lineSpacing(2)
                            Spacer(minLength: 0)
                        }
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)

                    if let errorText {
                        Text(errorText)
                            .font(.system(size: 12))
                            .foregroundColor(PV.redText)
                    }

                    PVButton(title: "继续",
                             enabled: agreed && PasswordPolicy.validate(password) == nil) {
                        errorText = nil
                        step = .confirm
                    }
                    .padding(.top, 6)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
            }
        }
    }

    private var strengthMeter: some View {
        let s = PasswordPolicy.strength(password)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                ForEach(0..<5, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(i < s.score ? strengthColor(s.score) : PV.s3)
                        .frame(height: 3)
                }
            }
            Text(password.isEmpty ? " " : "强度：\(s.label)")
                .font(.system(size: 11.5))
                .foregroundColor(strengthColor(s.score))
        }
        .padding(.top, -4)
    }

    private func strengthColor(_ score: Int) -> Color {
        switch score {
        case 0, 1: return PV.red
        case 2, 3: return PV.gold
        default:   return PV.green
        }
    }

    // MARK: 确认密码

    private var confirmStep: some View {
        VStack(alignment: .leading, spacing: 0) {
            nav(title: "确认密码", back: { step = .password })

            VStack(alignment: .leading, spacing: 14) {
                Text("再输入一次刚才的密码。")
                    .font(.system(size: 13))
                    .foregroundColor(PV.fg2)
                    .padding(.top, 8)

                PVField(icon: "key.fill", placeholder: "再次输入", text: $confirmText,
                        secure: true, ok: !confirmText.isEmpty && confirmText == password)

                if !confirmText.isEmpty && confirmText != password {
                    Text("两次输入不一致").font(.system(size: 12)).foregroundColor(PV.redText)
                }

                PVCallout(kind: .info, text: "创建后请立刻导入照片，并到系统相册删除原图。这是本 App 唯一需要你手动配合的步骤。")

                Spacer(minLength: 10)

                PVButton(title: working ? "正在创建…" : "创建保险库",
                         enabled: confirmText == password && !password.isEmpty && !working) {
                    create()
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 28)
        }
    }

    private func create() {
        working = true
        Task {
            let ok = await app.createVault(password: password)
            working = false
            if ok {
                step = .pattern
            } else {
                errorText = app.errorMessage
                app.clearError()
                step = .password
            }
        }
    }

    // MARK: 设置图案（可选）

    private var patternStep: some View {
        VStack(spacing: 0) {
            nav(title: "设置图案锁", back: {
                skipPattern()
            })

            VStack(spacing: 14) {
                Text("图案用于快速解锁。它绑定在这台手机上，\n换机或重装后失效，届时用密码解锁即可。")
                    .font(.system(size: 12.5))
                    .foregroundColor(PV.fg2)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .padding(.top, 10)

                PatternPad(points: $patternFirst) { pts in
                    pendingPattern = pts
                    step = .patternConfirm
                }
                .frame(maxWidth: 300)

                Text("连接至少 4 个点")
                    .font(.system(size: 12))
                    .foregroundColor(PV.fg3)

                Spacer(minLength: 8)

                PVButton(title: "暂时跳过", style: .ghost) {
                    skipPattern()
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 26)
        }
    }

    private var patternConfirmStep: some View {
        VStack(spacing: 0) {
            nav(title: "再画一次", back: {
                pendingPattern = nil
                patternFirst = []
                step = .pattern
            })

            VStack(spacing: 14) {
                Text("确认刚才的图案")
                    .font(.system(size: 12.5))
                    .foregroundColor(PV.fg2)
                    .padding(.top, 10)

                PatternPad(points: $patternFirst) { pts in
                    if let first = pendingPattern, first == pts {
                        savePattern(pts)
                    } else {
                        errorText = "两次图案不一致，请重新设置"
                        pendingPattern = nil
                        patternFirst = []
                        step = .pattern
                    }
                }
                .frame(maxWidth: 300)

                if let errorText {
                    Text(errorText).font(.system(size: 12)).foregroundColor(PV.redText)
                }

                Spacer(minLength: 8)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 26)
        }
    }

    private func savePattern(_ pts: [Int]) {
        Task {
            let ok = await app.setPattern(pts, password: password)
            if ok {
                step = .done
            } else {
                errorText = app.errorMessage
                app.clearError()
                step = .pattern
            }
        }
    }

    private func skipPattern() {
        AppSettings.preferredUnlock = .password
        app.hasPattern = false
        step = .done
    }

    // MARK: 完成

    private var doneStep: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 40)

            ZStack {
                Circle().fill(PV.greenSoft).frame(width: 78, height: 78)
                Circle().stroke(PV.green.opacity(0.32), lineWidth: 1).frame(width: 78, height: 78)
                Image(systemName: "checkmark")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundColor(PV.green)
            }
            .padding(.bottom, 20)

            Text("保险库已就绪")
                .font(.system(size: 23, weight: .bold))
                .foregroundColor(PV.fg)
                .padding(.bottom, 8)

            Text("接下来导入第一批照片，\n然后到系统相册把原图删掉。")
                .font(.system(size: 13))
                .foregroundColor(PV.fg2)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .padding(.bottom, 26)

            PVCallout(kind: .warn,
                      text: "原图不删除，照片仍然会同步到 iCloud —— 加密副本并不能降低这部分风险。")

            Spacer(minLength: 24)

            PVButton(title: "开始使用") {
                app.phase = .unlocked
                Task { await app.refresh() }
            }
            .padding(.bottom, 8)

            Text("首次建议先做一次加密备份，但空库导不出内容")
                .font(.system(size: 11))
                .foregroundColor(PV.fg3)
                .multilineTextAlignment(.center)
                .padding(.bottom, 20)
        }
        .padding(.horizontal, 26)
    }

    // MARK: 顶栏

    private func nav(title: String, back: @escaping () -> Void) -> some View {
        PVNavBar(title: title, backTitle: "返回", onBack: back)
            .padding(.top, 6)
    }
}
