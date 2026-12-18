import SwiftUI
import UIKit

struct OnboardingView: View {
    var onContinue: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @State private var kbAdded = false
    @State private var kbFullAccess = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // 顶部 Hero：文字水平垂直居中
                RoundedRectangle(cornerRadius: 20)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.36, green: 0.36, blue: 0.94), Color(red: 0.54, green: 0.49, blue: 1.0)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(height: 148)
                    .overlay {
                        VStack(spacing: 7) {
                            Text("聊天键盘")
                                .font(.system(size: 27, weight: .bold))
                                .foregroundStyle(.white)
                            Text("在聊天 App 里改写草稿、生成回复、翻译。\n模型用你自己的 API。")
                                .font(.system(size: 13))
                                .foregroundStyle(.white.opacity(0.88))
                                .multilineTextAlignment(.center)
                                .lineSpacing(2)
                        }
                        .padding(.horizontal, 20)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }

                HStack(alignment: .center) {
                    Text("启用三步")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if kbFullAccess {
                        Label("已检测到完全访问", systemImage: "checkmark.circle.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.green)
                    }
                }

                VStack(spacing: 0) {
                    stepRow(index: 1, title: "添加键盘", detail: "设置 → 通用 → 键盘 → 键盘 → 添加新键盘", done: kbAdded)
                    Divider()
                    stepRow(index: 2, title: "开启“允许完全访问”", detail: "联网和自动读取剪贴板必须开启", done: kbFullAccess)
                    Divider()
                    stepRow(index: 3, title: "配置 API", detail: "Base URL、API Key、模型，可随时改", done: false, trailingTag: "下一步")
                }
                .padding(.horizontal, 16)
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16))

                if !kbFullAccess {
                    Text("开启后，在任意输入框切到本键盘一次，回到这里会自动打勾。也可以现在直接去配置 API。")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 4)
                }

                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Text("打开系统设置")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 2)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .tint(Color.accentColor)

                Button(action: onContinue) {
                    Text("已开启，去配置 API")
                        .font(.system(size: 16, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 2)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Text("提示：没有“允许完全访问”时键盘无法联网和读剪贴板，只能显示静态面板。")
                    .font(.system(size: 12))
                    .foregroundStyle(.orange)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.orange.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .padding(16)
        }
        .navigationTitle("AI 聊天键盘")
        .navigationBarTitleDisplayMode(.inline)
        .background(Color(.systemGroupedBackground))
        .onAppear { refreshStatus() }
        .onChange(of: scenePhase) { phase in
            if phase == .active { refreshStatus() }
        }
    }

    private func refreshStatus() {
        kbAdded = KeyboardStatus.isAdded
        kbFullAccess = KeyboardStatus.hasFullAccess
    }

    private func stepRow(index: Int, title: String, detail: String, done: Bool, trailingTag: String? = nil) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle()
                    .fill(done ? Color.green.opacity(0.16) : Color.accentColor.opacity(0.12))
                    .frame(width: 26, height: 26)
                if done {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.green)
                } else {
                    Text("\(index)")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color.accentColor)
                }
            }
            .padding(.top, 1)

            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 15, weight: .semibold))
                Text(detail).font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
            if let trailingTag = trailingTag {
                Text(trailingTag)
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.secondary.opacity(0.14))
                    .foregroundStyle(.secondary)
                    .clipShape(Capsule())
            }
        }
        .padding(.vertical, 12)
    }
}
