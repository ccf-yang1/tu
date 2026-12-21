import SwiftUI

/// 主游戏：Canvas 场景 + HUD + 左右半屏触摸转向 + 暂停/退出/提示。
struct GameView: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var loop = GameLoop()
    @State private var paused = false
    @State private var showExitConfirm = false
    @State private var crashText: String?
    @State private var themeBanner: String?
    @State private var showTouchHint: Bool

    init() {
        _showTouchHint = State(initialValue: SaveStore.load().showTouchHint)
    }

    private var speedKmh: Int { Int(loop.snapshot.speed.rounded()) }
    private var distanceText: String {
        let km = loop.snapshot.distance / 1000
        return String(format: "%.2f", km)
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                DrivingCanvas(snapshot: loop.snapshot, time: timeValue)
                    .ignoresSafeArea()

                // 左右半屏触摸区（透明，拦截手势）
                if loop.running && !paused && !showExitConfirm {
                    HStack(spacing: 0) {
                        Color.clear
                            .contentShape(Rectangle())
                            .gesture(steerGesture(.left))
                        Color.clear
                            .contentShape(Rectangle())
                            .gesture(steerGesture(.right))
                    }
                    .ignoresSafeArea()
                }

                // HUD
                if model.record.showHUD {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .top, spacing: 8) {
                            pill(title: "里程", value: distanceText, unit: "km")
                            pill(title: "时速", value: "\(speedKmh)", unit: "km/h")
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("当前")
                                    .font(.system(size: 10))
                                    .foregroundColor(Color.white.opacity(0.72))
                                Text(loop.snapshot.theme.name)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.white)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 14))
                        }
                        pill(title: "本次碰撞", value: "\(loop.snapshot.crashCount)", unit: "次")
                            .frame(maxWidth: 118, alignment: .leading)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 54)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .allowsHitTesting(false)
                }

                // 首次触摸提示
                if showTouchHint && loop.running && !paused {
                    VStack {
                        Spacer()
                        HStack {
                            Label("按住左转", systemImage: "arrow.left")
                            Spacer()
                            Label("按住右转", systemImage: "arrow.right")
                        }
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 96)
                    }
                    .allowsHitTesting(false)
                    .transition(.opacity)
                }

                // 碰撞提示
                if let crashText {
                    Text(crashText)
                        .font(.system(size: 20, weight: .heavy))
                        .foregroundColor(.white)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 12)
                        .background(DS.danger.opacity(0.9), in: RoundedRectangle(cornerRadius: 18))
                        .rotationEffect(.degrees(-4))
                        .shadow(radius: 12)
                        .transition(.scale.combined(with: .opacity))
                        .allowsHitTesting(false)
                        .zIndex(5)
                }

                // 主题横幅
                if let themeBanner {
                    VStack(spacing: 2) {
                        Text("新风景").font(.system(size: 10)).foregroundColor(DS.accent)
                        Text(themeBanner).font(.system(size: 16, weight: .bold)).foregroundColor(.white)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(.black.opacity(0.7), in: Capsule())
                    .padding(.top, 150)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .allowsHitTesting(false)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(5)
                }

                // 暂停按钮
                if !showExitConfirm {
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            Button {
                                pauseGame()
                            } label: {
                                Image(systemName: "pause.fill")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundColor(.white)
                                    .frame(width: 44, height: 44)
                                    .background(.black.opacity(0.55), in: Circle())
                            }
                            .padding(.trailing, 18)
                            .padding(.bottom, 34)
                        }
                    }
                }
            }
            // 碰撞闪一下
            .overlay(
                Color.white
                    .opacity(flashOpacity)
                    .allowsHitTesting(false)
            )
        }
        .statusBar(hidden: true)
        .overlay {
            if paused {
                PausePanel(
                    distance: distanceText,
                    crashes: loop.snapshot.crashCount,
                    onResume: { resumeGame() },
                    onRestart: { restartGame() },
                    onSettings: { model.screen = .settings },
                    onExit: { showExitConfirm = true }
                )
            }
            if showExitConfirm {
                ExitConfirmPanel(
                    distance: distanceText,
                    onStay: {
                        showExitConfirm = false
                        resumeGame()
                    },
                    onExit: { finishAndExit() }
                )
            }
        }
        .onAppear {
            loop.sensitivity = model.record.sensitivity
            loop.start(startDistance: model.sessionDistance)
        }
        .onDisappear {
            loop.stop()
        }
        .onChange(of: loop.snapshot.crashSerial) { _ in
            guard loop.snapshot.crashSerial > 0 else { return }
            crashText = loop.snapshot.lastCrashLabel
            flash = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                withAnimation(.easeOut(duration: 0.28)) { flash = false }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                withAnimation(.easeOut(duration: 0.25)) { crashText = nil }
            }
            // 首次碰撞后不再显示触摸提示
            if showTouchHint {
                withAnimation { showTouchHint = false }
                model.updateRecord { $0.showTouchHint = false }
            }
        }
        .onChange(of: loop.snapshot.themeSerial) { _ in
            guard loop.snapshot.themeSerial > 0 else { return }
            themeBanner = "进入 \(loop.snapshot.theme.name)"
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                withAnimation(.easeOut(duration: 0.4)) { themeBanner = nil }
            }
        }
    }

    @State private var flash = false
    private var flashOpacity: Double { flash ? 0.28 : 0 }

    /// 车道虚线滚动相位跟里程走：暂停即停、速度越快滚得越快
    private var timeValue: Double { loop.snapshot.distance / 18.0 }

    private func steerGesture(_ dir: Steer) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { _ in loop.engine.steer = dir }
            .onEnded { _ in
                if loop.engine.steer == dir { loop.engine.steer = .none }
            }
    }

    private func pill(title: String, value: String, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 10)).foregroundColor(Color.white.opacity(0.72))
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).font(.system(size: 18, weight: .bold)).foregroundColor(.white)
                Text(unit).font(.system(size: 11)).foregroundColor(Color.white.opacity(0.72))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 14))
    }

    private func pauseGame() {
        loop.pause()
        loop.engine.steer = .none
        withAnimation { paused = true }
    }

    private func resumeGame() {
        withAnimation { paused = false }
        loop.resume()
    }

    private func restartGame() {
        loop.engine.steer = .none
        loop.start(startDistance: 0)
        model.sessionDistance = 0
        model.sessionCrashes = 0
        withAnimation { paused = false }
    }

    private func finishAndExit() {
        model.updateSession(distance: loop.snapshot.distance, crashes: loop.snapshot.crashCount)
        model.commitSession()
        loop.stop()
        model.screen = .title
    }
}
