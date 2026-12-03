import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var app: AppModel

    @State private var showClear = false
    @State private var showExport = false
    @State private var showImport = false

    private var dueBinding: Binding<Date> {
        Binding(get: { app.dueDate ?? Date().adding(days: 90) },
                set: { app.setDueDate($0) })
    }

    private var birthEnabled: Binding<Bool> {
        Binding(get: { app.birthDate != nil },
                set: { on in
                    if on {
                        app.setBirthDate(max(Date(), app.dueDate ?? Date()))
                    } else {
                        app.setBirthDate(nil)
                    }
                })
    }

    private var birthBinding: Binding<Date> {
        Binding(get: { app.birthDate ?? app.dueDate ?? Date() },
                set: { app.setBirthDate($0) })
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // 时间线
                block("时间线") {
                    row {
                        HStack {
                            label("预产期", "妈妈清单的日期都以它为基准")
                            Spacer()
                            DatePicker("", selection: dueBinding, displayedComponents: .date)
                                .datePickerStyle(.compact)
                                .labelsHidden()
                                .environment(\.locale, Locale(identifier: "zh_CN"))
                        }
                        .padding(.vertical, 11)

                        divider

                        HStack {
                            label("宝宝生日", "按月龄提示，可随时改")
                            Spacer()
                            Toggle("", isOn: birthEnabled)
                                .labelsHidden()
                                .tint(PV.ok)
                        }
                        .padding(.vertical, 11)

                        if app.birthDate != nil {
                            divider
                            HStack {
                                label("出生日期", nil)
                                Spacer()
                                DatePicker("", selection: birthBinding, displayedComponents: .date)
                                    .datePickerStyle(.compact)
                                    .labelsHidden()
                                    .environment(\.locale, Locale(identifier: "zh_CN"))
                            }
                            .padding(.vertical, 11)
                        }
                    }
                }

                // 显示
                block("显示") {
                    row {
                        Toggle(isOn: Binding(
                            get: { app.doc.hideBoughtByDefault },
                            set: { app.setHideBought($0) }
                        )) {
                            label("默认隐藏已买", "清单只显示还没买的")
                        }
                        .tint(PV.accent)
                        .padding(.vertical, 11)

                        divider

                        Toggle(isOn: Binding(
                            get: { app.doc.showTips },
                            set: { app.setShowTips($0) }
                        )) {
                            label("显示注意事项", "与物资混排，不计入购买进度")
                        }
                        .tint(PV.accent)
                        .padding(.vertical, 11)
                    }
                }

                // 数据
                block("数据") {
                    row {
                        Button {
                            Task { await app.backupNow() }
                        } label: {
                            HStack {
                                label("立即备份", lastBackupText)
                                Spacer()
                                Text("备份")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(PV.accent)
                            }
                            .padding(.vertical, 13)
                        }
                        .buttonStyle(.plain)

                        divider

                        NavigationLink(value: Route.backups) {
                            HStack {
                                label("恢复备份", "每次覆盖前都会先存一份当前的")
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(PV.text3)
                            }
                            .padding(.vertical, 13)
                        }
                        .buttonStyle(.plain)

                        divider

                        Button {
                            showExport = true
                        } label: {
                            HStack {
                                label("导出", "JSON 可导回，CSV 可看表格")
                                Spacer()
                                Image(systemName: "square.and.arrow.up")
                                    .font(.system(size: 13))
                                    .foregroundColor(PV.text3)
                            }
                            .padding(.vertical, 13)
                        }
                        .buttonStyle(.plain)

                        divider

                        Button {
                            showImport = true
                        } label: {
                            HStack {
                                label("从文件导入", "选择之前导出的 JSON")
                                Spacer()
                                Image(systemName: "square.and.arrow.down")
                                    .font(.system(size: 13))
                                    .foregroundColor(PV.text3)
                            }
                            .padding(.vertical, 13)
                        }
                        .buttonStyle(.plain)

                        divider

                        Button {
                            showClear = true
                        } label: {
                            HStack {
                                Text("清空所有数据")
                                    .font(.system(size: 14.5))
                                    .foregroundColor(PV.danger)
                                Spacer()
                            }
                            .padding(.vertical, 13)
                        }
                        .buttonStyle(.plain)
                    }
                }

                // 关于
                block("关于") {
                    row {
                        HStack {
                            label("版本", nil)
                            Spacer()
                            Text("1.0")
                                .font(.system(size: 13))
                                .foregroundColor(PV.text3)
                        }
                        .padding(.vertical, 11)
                        divider
                        VStack(alignment: .leading, spacing: 6) {
                            Text("数据只在这台手机上")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(PV.text)
                            Text("不联网、不上传、不需要账号。换机请用「导出 JSON」或备份文件，卸载会连数据一起删除。")
                                .font(.system(size: 11.5))
                                .foregroundColor(PV.text3)
                                .lineSpacing(2)
                        }
                        .padding(.vertical, 12)
                    }
                }

                Color.clear.frame(height: 20)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }
        .background(PV.bg.ignoresSafeArea())
        .navigationTitle("设置")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(PV.bg, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .confirmationDialog("清空所有数据？", isPresented: $showClear, titleVisibility: .visible) {
            Button("清空并恢复预置清单", role: .destructive) {
                Task { await app.clearAll() }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("会先自动存一份备份，之后仍可从「恢复备份」找回。")
        }
        .sheet(isPresented: $showExport) {
            ExportSheet()
                .environmentObject(app)
        }
        .fileImporter(isPresented: $showImport,
                      allowedContentTypes: [.json],
                      allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                Task { _ = await app.importFrom(url) }
            case .failure(let error):
                app.toast = "导入失败：\(error.localizedDescription)"
            }
        }
    }

    private var lastBackupText: String? {
        guard let date = app.doc.lastBackupAt else { return "还没有备份过" }
        return "上次 \(Fmt.stamp.string(from: date))"
    }

    private func label(_ title: String, _ subtitle: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 14.5))
                .foregroundColor(PV.text)
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundColor(PV.text3)
            }
        }
    }

    private var divider: some View {
        Rectangle().fill(PV.line).frame(height: 0.7)
    }

    private func block<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(PV.text3)
                .padding(.horizontal, 4)
            content()
                .padding(.horizontal, 14)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(PV.card))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(PV.line, lineWidth: 0.8))
        }
    }

    private func row<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }
    }
}

// MARK: - 导出

struct ExportSheet: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var shareItem: ShareItem?
    @State private var working = false

    var body: some View {
        VStack(spacing: 0) {
            PVSheetHeader(title: "导出", subtitle: "文件只会存到你选择的位置", onClose: { dismiss() })

            VStack(spacing: 12) {
                ForEach(ExportFormat.allCases) { format in
                    Button {
                        export(format)
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(PV.accentSoft)
                                    .frame(width: 38, height: 38)
                                Image(systemName: format == .json ? "curlybraces" : "tablecells")
                                    .font(.system(size: 15, weight: .medium))
                                    .foregroundColor(PV.accent)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(format.title)
                                    .font(.system(size: 14.5, weight: .semibold))
                                    .foregroundColor(PV.text)
                                Text(format.detail)
                                    .font(.system(size: 11))
                                    .foregroundColor(PV.text3)
                            }
                            Spacer()
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 13))
                                .foregroundColor(PV.text3)
                        }
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(PV.card))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(PV.line, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }

                Text("JSON 保留全部字段，可以在新手机「从文件导入」；CSV 只用于查看和打印。")
                    .font(.system(size: 11))
                    .foregroundColor(PV.text3)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 10)
                    .padding(.top, 4)

                if working {
                    ProgressView().tint(PV.accent).padding(.top, 6)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 6)

            Spacer(minLength: 10)
        }
        .background(PV.bg.ignoresSafeArea())
        .presentationDetents([.height(400)])
        .sheet(item: $shareItem) { item in
            ShareSheet(items: [item.url])
        }
    }

    private func export(_ format: ExportFormat) {
        working = true
        Task {
            if let url = await app.export(format) {
                shareItem = ShareItem(url: url)
            }
            working = false
        }
    }
}

// MARK: - 系统分享

struct ShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
