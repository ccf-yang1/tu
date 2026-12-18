import SwiftUI

struct ReplyConfigView: View {
    @EnvironmentObject var store: ConfigStore

    var body: some View {
        Form {
            Section("默认人设") {
                Picker("人设", selection: store.binding(\.replySettings.defaultPersonaID)) {
                    ForEach(store.config.personas) { persona in
                        Text(persona.name).tag(Optional(persona.id))
                    }
                }
                .pickerStyle(.menu)
            }

            Section("关系阶段") {
                Picker("关系", selection: store.binding(\.replySettings.relationship)) {
                    ForEach(AppConfig.relationships, id: \.self) { item in
                        Text(item).tag(item)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section("对话参数") {
                sliderRow(title: "亲密度", value: store.binding(\.replySettings.intimacy), display: "\(Int((store.config.replySettings.intimacy * 100).rounded()))%")
                sliderRow(title: "长度", value: store.binding(\.replySettings.length), display: PromptBuilder.lengthLabel(store.config.replySettings.length))
                sliderRow(title: "语气强度", value: store.binding(\.replySettings.tone), display: PromptBuilder.toneLabel(store.config.replySettings.tone))
                sliderRow(title: "Emoji 数量", value: store.binding(\.replySettings.emojiCount), display: PromptBuilder.emojiLabel(store.config.replySettings.emojiCount))
            }

            Section {
                Stepper(value: store.binding(\.replySettings.resultCount), in: 3...5) {
                    HStack {
                        Text("每次生成条数")
                        Spacer()
                        Text("\(store.config.replySettings.resultCount) 条").foregroundStyle(.secondary)
                    }
                }
                Toggle("记住选中的回复（仅当前会话）", isOn: store.binding(\.replySettings.rememberSelected))
                Toggle("回复后插入光标处", isOn: store.binding(\.replySettings.insertReply))
            } footer: {
                Text("这些是键盘里的默认值；在键盘“人设与参数面板”里临时修改后也会保存为新的默认值。")
            }
        }
        .navigationTitle("回复配置")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func sliderRow(title: String, value: Binding<Double>, display: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                Spacer()
                Text(display).foregroundStyle(.secondary)
            }
            Slider(value: value, in: 0...1)
        }
    }
}
