import SwiftUI

struct LockView: View {
    @EnvironmentObject private var app: AppModel

    @State private var mode: UnlockMethod = .password
    @State private var password = ""
    @State private var points: [Int] = []
    @State private var working = false
    @State private var errorText: String?
    @State private var errorFlash = false
    @State private var lockUntil: Date?
    @State private var now = Date()

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    /// 依赖 @State now 而不是 Date()，否则计时器触发时不会重绘，数字会卡住不动
    private var countdown: Int {
        guard let lockUntil else { return 0 }
        return max(0, Int(lockUntil.timeIntervalSince(now).rounded(.up)))
    }

    var body: some View {
        ZStack {
            PV.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer(minLength: 24)

                // 标志
                ZStack {
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(LinearGradient(colors: [Color(hex: 0x2A3140), Color(hex: 0x151922)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 88, height: 88)
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(PV.line2, lineWidth: 1)
                        .frame(width: 88, height: 88)
                    Image(systemName: "lock.fill")
                        .font(.system(size: 36, weight: .medium))
                        .foregroundColor(PV.gold)
                }
                .padding(.bottom, 18)

                Text("PrivateVault")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundColor(PV.fg)
                    .tracking(-0.4)

                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundColor(PV.fg3)
                    .padding(.top, 4)

                Spacer(minLength: 20)

                if mode == .password {
                    passwordBlock
                } else {
                    patternBlock
                }

                if let errorText {
                    Text(errorText)
                        .font(.system(size: 12))
                        .foregroundColor(PV.redText)
                        .multilineTextAlignment(.center)
                        .padding(.top, 10)
                        .padding(.horizontal, 10)
                        .transition(.opacity)
                }

                Spacer(minLength: 16)

                switchButton
                    .padding(.bottom, 6)

                Text("忘记密码后将无法恢复数据")
                    .font(.system(size: 11))
                    .foregroundColor(PV.fg3.opacity(0.85))
                    .padding(.bottom, 12)
            }
            .padding(.horizontal, 28)
        }
        .onAppear {
            mode = (app.hasPattern && app.preferredUnlock == .pattern) ? .pattern : .password
            if app.lockoutRemaining > 0 {
                lockUntil = Date().addingTimeInterval(app.lockoutRemaining)
            }
        }
        .onReceive(ticker) { _ in
            now = Date()
            if let lockUntil, lockUntil <= now {
                self.lockUntil = nil
            }
        }
    }

    private var subtitle: String {
        if let idx = app.index, !idx.livePhotos.isEmpty {
            return "\(idx.livePhotos.count) 张 · 已加密"
        }
        return "本地加密 · 不联网"
    }

    // MARK: 密码

    private var passwordBlock: some View {
        VStack(spacing: 12) {
            PVField(icon: "key.fill",
                    placeholder: "输入主密码",
                    text: $password,
                    secure: true,
                    error: errorText != nil,
                    onSubmit: doUnlock)

            PVButton(title: countdown > 0 ? "解锁（\(countdown)）" : "解锁",
                     enabled: !password.isEmpty && countdown == 0 && !working) {
                doUnlock()
            }
        }
    }

    private func doUnlock() {
        guard !password.isEmpty, countdown == 0, !working else { return }
        working = true
        let input = password
        Task {
            let ok = await app.unlock(password: input)
            working = false
            if ok {
                password = ""
                errorText = nil
            } else {
                fail(app.errorMessage ?? "密码错误")
                password = ""
            }
        }
    }

    // MARK: 图案

    private var patternBlock: some View {
        VStack(spacing: 12) {
            PatternPad(points: $points, errorFlash: errorFlash) { pts in
                doPattern(pts)
            }
            .frame(maxWidth: 290)

            Text(countdown > 0 ? "请 \(countdown) 秒后重试" : "连接至少 4 个点")
                .font(.system(size: 12))
                .foregroundColor(countdown > 0 ? PV.redText : PV.fg3)
        }
    }

    private func doPattern(_ pts: [Int]) {
        guard countdown == 0 else { return }
        Task {
            let ok = await app.unlock(pattern: pts)
            if !ok {
                fail(app.errorMessage ?? "图案错误")
            } else {
                errorText = nil
            }
        }
    }

    // MARK: 失败处理

    private func fail(_ message: String) {
        withAnimation(.easeOut(duration: 0.12)) {
            errorText = message
            errorFlash = true
        }
        if app.lockoutRemaining > 0 {
            lockUntil = Date().addingTimeInterval(app.lockoutRemaining)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            withAnimation(.easeOut(duration: 0.2)) { errorFlash = false }
        }
        app.clearError()
    }

    // MARK: 切换

    private var switchButton: some View {
        Group {
            if app.hasPattern {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        mode = (mode == .password) ? .pattern : .password
                        errorText = nil
                        points = []
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: mode == .password ? "circle.grid.3x3.fill" : "key.fill")
                            .font(.system(size: 12))
                        Text(mode == .password ? "用图案解锁" : "用密码解锁")
                            .font(.system(size: 13, weight: .medium))
                    }
                    .foregroundColor(PV.gold)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(PV.s1)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(PV.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
            } else {
                Color.clear.frame(height: 34)
            }
        }
    }
}
