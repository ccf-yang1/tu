import SwiftUI

struct ContextDataView: View {
    @EnvironmentObject var store: ConfigStore
    @State private var cleared = false

    var body: some View {
        Form {
            Section("键盘行为") {
                Text("「帮我回」只处理复制的消息（剪贴板）；「帮我改」「翻译」只处理输入框里的内容，两者互不混用。")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Toggle("自动读取剪贴板", isOn: store.binding(\.general.autoReadClipboard))
                Text("切到键盘时，若剪贴板计数有变化则自动读取一次；关闭后顶栏只显示「新剪贴板 · 读取」胶囊，点一下才读。")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Toggle("进入「帮我回」自动生成", isOn: store.binding(\.general.autoGenerateReply))
                Text("剪贴板里有对方消息时，切到「帮我回」直接生成，少点一次。")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Toggle("显示洞察（情绪 / 潜台词 / 建议）", isOn: store.binding(\.general.showInsight))
                Text("只在「帮我回」里请求并展示洞察行；关闭后省 token 也省版面。")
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
                        Text("流式空闲超时")
                        Spacer()
                        Text("\(Int(store.config.general.streamIdleTimeout)) 秒").foregroundStyle(.secondary)
                    }
                    Slider(value: store.binding(\.general.streamIdleTimeout), in: 10...60, step: 5)
                    Text("两个数据包之间的最长等待；持续吐字就不会超时，整次请求另有 4 倍总时长兜底。")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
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
                Text("只在内存中处理；对话上下文与生成结果不写本地历史，关闭键盘即清空。")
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
                Text("文本只发送到你配置的 API 地址；剪贴板只轮询变更计数，读内容由你点「读取」或开启自动读取触发；对话上下文只在内存处理，不落盘。模型思考内容（reasoning / 内部思考）不会展示也不会写入输入框。非 JSON 返回会放到可编辑文本区，需你确认后才应用。")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("上下文与数据")
        .navigationBarTitleDisplayMode(.inline)
    }
}
