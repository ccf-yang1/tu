import SwiftUI
import UIKit

struct OnboardingView: View {
    var onContinue: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                RoundedRectangle(cornerRadius: 20)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.36, green: 0.36, blue: 0.94), Color(red: 0.54, green: 0.49, blue: 1.0)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(height: 150)
                    .overlay(alignment: .bottomLeading) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("AI 聊天键盘")
                                .font(.system(size: 26, weight: .bold))
                                .foregroundStyle(.white)
                            Text("在微信里切到本键盘，改写草稿、生成回复、翻译。模型用你自己的 API。")
                                .font(.system(size: 13))
                                .foregroundStyle(.white.opacity(0.88))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(18)
                    }

                Text("启用三步")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.secondary)

                VStack(spacing: 0) {
                    stepRow(title: "1. 添加键盘", detail: "设置 → 通用 → 键盘 → 键盘 → 添加新键盘", pill: "待完成", pillColor: .orange)
                    Divider()
                    stepRow(title: "2. 开启“允许完全访问”", detail: "联网和自动读取剪贴板必须开启", pill: "待完成", pillColor: .orange)
                    Divider()
                    stepRow(title: "3. 配置 API", detail: "Base URL、API Key、模型，可随时改", pill: "下一步", pillColor: .secondary)
                }
                .padding(.horizontal, 16)
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16))

                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Text("打开系统设置")
                        .font(.system(size: 15, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button("已开启，去配置 API", action: onContinue)
                    .font(.system(size: 14, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color.accentColor.opacity(0.12))
                    .foregroundStyle(Color.accentColor)
                    .clipShape(RoundedRectangle(cornerRadius: 12))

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
    }

    private func stepRow(title: String, detail: String, pill: String, pillColor: Color) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 15, weight: .semibold))
                Text(detail).font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
            Text(pill)
                .font(.system(size: 11, weight: .semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(pillColor.opacity(0.14))
                .foregroundStyle(pillColor)
                .clipShape(Capsule())
        }
        .padding(.vertical, 12)
    }
}
