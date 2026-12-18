import SwiftUI

struct SettingsHomeView: View {
    @EnvironmentObject var store: ConfigStore
    var onShowOnboarding: () -> Void

    var body: some View {
        List {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: "keyboard")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.green)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("AI 聊天键盘")
                            .font(.system(size: 16, weight: .bold))
                        Text(statusText)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("引导") { onShowOnboarding() }
                        .font(.system(size: 12, weight: .semibold))
                }
                .padding(.vertical, 4)
            }

            Section("模型与接口") {
                NavigationLink(destination: APIConfigView()) {
                    row(title: "API 配置", detail: "Base URL、API Key、默认模型", systemImage: "link")
                }
                NavigationLink(destination: ModelConfigView()) {
                    row(title: "模型配置", detail: "多模型管理与模式绑定", systemImage: "cpu")
                }
                NavigationLink(destination: PromptTemplatesView()) {
                    row(title: "提示语模板", detail: "系统提示与变量组装模板、输出解析规则", systemImage: "text.badge.checkmark")
                }
            }

            Section("改写与回复") {
                NavigationLink(destination: ModesView()) {
                    row(title: "模式配置", detail: "帮我改/帮我回的模式按钮，可新增、修改、删除、排序", systemImage: "square.grid.2x2")
                }
                NavigationLink(destination: ReplyConfigView()) {
                    row(title: "回复配置", detail: "默认人设、关系阶段、滑杆参数、生成条数", systemImage: "slider.horizontal.3")
                }
                NavigationLink(destination: PersonasView()) {
                    row(title: "人设管理", detail: "高情商 / 幽默 / 正能量 / 职场 / 朋友，自建人设", systemImage: "person.2")
                }
            }

            Section("上下文与数据") {
                NavigationLink(destination: ContextDataView()) {
                    row(title: "上下文与数据", detail: "自动读取剪贴板、上下文条数、超时、隐私", systemImage: "externaldrive")
                }
            }

            Section("诊断") {
                NavigationLink(destination: DiagnosticsView()) {
                    row(title: "键盘权限诊断", detail: "查看扩展 entitlements 与系统键盘偏好，排查完全访问不生效", systemImage: "stethoscope")
                }
            }

            Section {
                Text("模式=改写动作；人设=说话身份语气；提示语模板=发给模型的拼装格式。键盘默认打开“帮我回”。")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("设置")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var statusText: String {
        let hasKey = !(store.config.defaultModel()?.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        return hasKey ? "API 已配置 · 可随时调整所有设置" : "尚未填写 API Key"
    }

    private func row(title: String, detail: String, systemImage: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 15, weight: .semibold))
                Text(detail).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .padding(.vertical, 2)
    }
}
