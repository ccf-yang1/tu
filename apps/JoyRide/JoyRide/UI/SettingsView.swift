import SwiftUI

/// 设置页：最高/累计里程、转向灵敏度、HUD 与提示开关、存档说明。
struct SettingsView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 6) {
                        Text("最高里程")
                            .font(.system(size: 12))
                            .foregroundColor(DS.textSecondary)
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text(String(format: "%.1f", model.record.bestDistance / 1000))
                                .font(.system(size: 34, weight: .heavy))
                                .foregroundColor(DS.accent)
                            Text("km")
                                .font(.system(size: 14))
                                .foregroundColor(DS.textSecondary)
                        }
                        Text("累计里程 \(String(format: "%.1f", model.record.totalDistance / 1000)) km · 累计碰撞 \(model.record.totalCrashes) 次")
                            .font(.system(size: 12))
                            .foregroundColor(DS.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }

                Section("操作") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("转向灵敏度")
                            Spacer()
                            Text(sensitivityLabel).foregroundColor(DS.textSecondary)
                        }
                        Slider(value: Binding(
                            get: { model.record.sensitivity },
                            set: { value in model.updateRecord { $0.sensitivity = value } }
                        ), in: 0.5...1.6, step: 0.1)
                        .tint(DS.accent)
                    }
                    Toggle("显示 HUD", isOn: Binding(
                        get: { model.record.showHUD },
                        set: { value in model.updateRecord { $0.showHUD = value } }
                    ))
                    .tint(DS.accent)
                    Toggle("首次操作提示", isOn: Binding(
                        get: { model.record.showTouchHint },
                        set: { value in model.updateRecord { $0.showTouchHint = value } }
                    ))
                    .tint(DS.accent)
                }

                Section("存档") {
                    Text("覆盖安装不会丢记录；卸载重装会清空最高里程。游戏为纯单机，不联网。")
                        .font(.system(size: 12))
                        .foregroundColor(DS.textSecondary)
                }

                Section {
                    Text("兜风 JoyRide · v1.0 · 为看风景而造")
                        .font(.system(size: 12))
                        .foregroundColor(DS.textSecondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        model.screen = .title
                    } label: {
                        Label("返回", systemImage: "chevron.left")
                    }
                }
            }
        }
    }

    private var sensitivityLabel: String {
        let v = model.record.sensitivity
        if v < 0.8 { return "低" }
        if v < 1.25 { return "中" }
        return "高"
    }
}
