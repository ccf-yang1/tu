import SwiftUI

struct ContextDataView: View {
    @EnvironmentObject var store: ConfigStore
    @State private var cleared = false

    var body: some View {
        Form {
            Section("读取行为") {
                Toggle("自动读取剪贴板", isOn: store.binding(\.general.autoReadClipboard))
                Text("切到键盘时自动读取剪贴板最近一条消息。")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Toggle("在会话内保留对话上下文", isOn: store.binding(\.general.keepContext))
                Text("只在当前键盘会话内存中保留；关闭键盘或切 App 自动清空，不落盘。")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Stepper(value: store.binding(\.general.maxContextItems), in: 1...10) {
                    HStack {
                        Text("最多保留条数")
                        Spacer()
                        Text("\(store.config.general.maxContextItems) 条").foregroundStyle(.secondary)
                    }
                }
            }

            Section("性能与超时") {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("请求超时")
                        Spacer()
                        Text("\(Int(store.config.general.timeoutSeconds)) 秒").foregroundStyle(.secondary)
                    }
                    Slider(value: store.binding(\.general.timeoutSeconds), in: 5...30, step: 1)
                }
                Stepper(value: store.binding(\.general.maxInputChars), in: 500...4000, step: 100) {
                    HStack {
                        Text("最大读取字数")
                        Spacer()
                        Text("\(store.config.general.maxInputChars) 字").foregroundStyle(.secondary)
                    }
                }
            }

            Section("隐私与本地数据") {
                Label("原文与结果不落盘", systemImage: "checkmark.seal")
                Text("只在内存中处理；不做本地历史记录，关闭键盘即清空。")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Button("清空本地数据（设置除外）") {
                    let defaults = UserDefaults(suiteName: ConfigStore.appGroupID) ?? .standard
                    for key in defaults.dictionaryRepresentation().keys where key != ConfigStore.storageKey {
                        defaults.removeObject(forKey: key)
                    }
                    cleared = true
                }
                if cleared {
                    Text("已清空本地数据（保留设置）")
                        .font(.system(size: 12))
                        .foregroundStyle(.green)
                }
            }

            Section("隐私说明") {
                Text("文本只发送到你配置的 API 地址；剪贴板和对话上下文仅在内存处理，不落盘。模型思考内容（reasoning / <think>）不会展示也不会写入输入框。非 JSON 返回会放到可编辑文本区，需你确认后才应用。")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("上下文与数据")
        .navigationBarTitleDisplayMode(.inline)
    }
}
