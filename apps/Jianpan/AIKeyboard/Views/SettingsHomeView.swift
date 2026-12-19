import SwiftUI

struct SettingsHomeView: View {
    @EnvironmentObject var store: ConfigStore
    var onShowOnboarding: () -> Void

    var body: some View {
        List {
            Section {
                statusCard
            }

            Section("配置") {
                NavigationLink(destination: ModelsView()) {
                    row(title: "模型", detail: "Base URL · Key · 多模型与连通性测试", systemImage: "cpu")
                }
                NavigationLink(destination: PersonasView()) {
                    row(title: "我的人设", detail: "说话身份与语气，键盘顶栏「人设」可切换", systemImage: "person.crop.circle")
                }
                NavigationLink(destination: ObjectsView()) {
                    row(title: "对象", detail: "对谁聊：名字、关系、亲密度、备注", systemImage: "person.2")
                }
                NavigationLink(destination: ModesView()) {
                    row(title: "模式", detail: "帮我回 / 帮我改 / 翻译 各自的场景芯片", systemImage: "square.grid.2x2")
                }
            }

            Section("高级") {
                NavigationLink(destination: ReplyConfigView()) {
                    row(title: "回复参数", detail: "长度、语气、Emoji、每次生成条数", systemImage: "slider.horizontal.3")
                }
                NavigationLink(destination: PromptTemplatesView()) {
                    row(title: "提示语模板", detail: "系统提示与变量拼装模板", systemImage: "text.badge.checkmark")
                }
                NavigationLink(destination: ContextDataView()) {
                    row(title: "上下文与数据", detail: "剪贴板、上下文条数、洞察开关、超时", systemImage: "externaldrive")
                }
                NavigationLink(destination: DiagnosticsView()) {
                    row(title: "键盘诊断", detail: "排查完全访问不生效（只读）", systemImage: "stethoscope")
                }
            }

            Section {
                Button("重新查看引导") { onShowOnboarding() }
                    .font(.system(size: 13, weight: .semibold))
                Text("自用版：无会员、无截图分析、无统计 SDK；模型走自备 OpenAI 兼容接口，配置只存在本机 App Group 容器。")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("设置")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: "keyboard")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.indigo)
                VStack(alignment: .leading, spacing: 2) {
                    Text("AI 聊天键盘")
                        .font(.system(size: 16, weight: .bold))
                    Text("\(store.config.selectedObject.name) · \(currentPersonaName)")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            Divider()
            statusRow(title: "键盘已启用", ok: KeyboardStatus.isAdded, okText: "已添加并调起过", failText: "还没在系统里添加或调起过")
            statusRow(title: "允许完全访问", ok: KeyboardStatus.hasFullAccess, okText: "已放行（可联网 / 读剪贴板）", failText: "未放行：TrollStore 下将走主 App 工作台兜底")
            statusRow(title: "模型", ok: modelReady, okText: "默认模型已配置 Key", failText: "还没填 API Key")
        }
        .padding(.vertical, 4)
    }

    private var currentPersonaName: String {
        if let id = store.config.selectedObject.personaID, let matched = store.config.personas.first(where: { $0.id == id }) {
            return matched.name
        }
        return store.config.persona(id: nil)?.name ?? "未选人设"
    }

    private var modelReady: Bool {
        guard let model = store.config.defaultModel() else { return false }
        return !model.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && model.chatCompletionsURL() != nil
    }

    private func statusRow(title: String, ok: Bool, okText: String, failText: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(ok ? .green : .orange)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(ok ? okText : failText).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer()
        }
    }

    private func row(title: String, detail: String, systemImage: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.indigo)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 15, weight: .semibold))
                Text(detail).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .padding(.vertical, 2)
    }
}
