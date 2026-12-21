import SwiftUI

/// 标题页：开始 / 继续 / 设置 / 最高里程。
struct TitleView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.05, green: 0.16, blue: 0.20),
                    Color(red: 0.07, green: 0.27, blue: 0.25),
                    Color(red: 0.18, green: 0.49, blue: 0.26)
                ],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 12) {
                Spacer().frame(height: 60)

                Image(systemName: "car.fill")
                    .font(.system(size: 46, weight: .medium))
                    .foregroundColor(Color(red: 0.13, green: 0.09, blue: 0.03))
                    .frame(width: 94, height: 94)
                    .background(DS.accent, in: RoundedRectangle(cornerRadius: 28))
                    .shadow(radius: 18, y: 10)

                Text("兜风")
                    .font(.system(size: 44, weight: .heavy))
                    .foregroundColor(.white)
                Text("没有终点，就开着看风景吧")
                    .font(.system(size: 14))
                    .foregroundColor(Color.white.opacity(0.82))

                Spacer().frame(height: 40)

                VStack(spacing: 12) {
                    Button {
                        model.startGame(resume: false)
                    } label: {
                        primaryLabel("开始兜风")
                    }
                    Button {
                        model.startGame(resume: true)
                    } label: {
                        ghostLabel("继续上次")
                    }
                    .disabled(model.record.lastSessionDistance <= 0)

                    HStack(spacing: 6) {
                        Image(systemName: "flag.fill")
                        Text("最高里程")
                        Text(String(format: "%.1f km", model.record.bestDistance / 1000))
                            .fontWeight(.bold)
                            .foregroundColor(DS.accent)
                    }
                    .font(.system(size: 13))
                    .foregroundColor(Color.white.opacity(0.9))
                    .padding(.top, 4)

                    Button {
                        model.screen = .settings
                    } label: {
                        Text("设置")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(DS.accent)
                    }
                    .padding(.top, 8)
                }
                .padding(.horizontal, 40)

                Spacer()
            }
        }
        .statusBar(hidden: true)
    }

    private func primaryLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 16, weight: .bold))
            .foregroundColor(Color(red: 0.13, green: 0.09, blue: 0.03))
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(DS.accent, in: RoundedRectangle(cornerRadius: 14))
    }

    private func ghostLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 16, weight: .semibold))
            .foregroundColor(.white)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
    }
}
