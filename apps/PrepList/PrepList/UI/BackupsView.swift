import SwiftUI

struct BackupsView: View {
    @EnvironmentObject private var app: AppModel

    @State private var backups: [BackupInfo] = []
    @State private var loading = true
    @State private var restoring: BackupInfo?
    @State private var working = false

    var body: some View {
        Group {
            if loading {
                ProgressView().tint(PV.accent)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if backups.isEmpty {
                ScrollView {
                    PVEmpty(icon: "externaldrive",
                            title: "还没有备份",
                            message: "每次启动会自动存一份，最多保留 7 份。也可以现在手动存一份。",
                            actionTitle: "立即备份",
                            action: { makeBackup() })
                        .padding(.top, 60)
                }
            } else {
                List {
                    Section {
                        ForEach(backups) { info in
                            Button {
                                restoring = info
                            } label: {
                                HStack(spacing: 11) {
                                    ZStack {
                                        Circle().fill(PV.accentSoft).frame(width: 34, height: 34)
                                        Image(systemName: "clock.arrow.circlepath")
                                            .font(.system(size: 13))
                                            .foregroundColor(PV.accent)
                                    }
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(Fmt.stamp.string(from: info.date))
                                            .font(.system(size: 14, weight: .medium))
                                            .foregroundColor(PV.text)
                                        Text("\(info.itemCount) 条物资 · \(info.sizeText)")
                                            .font(.system(size: 11))
                                            .foregroundColor(PV.text3)
                                    }
                                    Spacer()
                                    Text("恢复")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(PV.accent)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Capsule().fill(PV.accentSoft))
                                }
                                .padding(.vertical, 2)
                            }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .trailing) {
                                Button {
                                    delete(info)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                                .tint(PV.danger)
                            }
                        }
                    } footer: {
                        Text("恢复会用备份覆盖当前清单。覆盖前会自动把当前数据另存一份，选错还能退回来。")
                            .font(.system(size: 11))
                            .foregroundColor(PV.text3)
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
            }
        }
        .background(PV.bg.ignoresSafeArea())
        .navigationTitle("备份")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(PV.bg, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    makeBackup()
                } label: {
                    Text("备份")
                        .font(.system(size: 14, weight: .medium))
                }
                .tint(PV.accent)
                .disabled(working)
            }
        }
        .task { await reload() }
        .confirmationDialog("恢复到这一份？", isPresented: Binding(
            get: { restoring != nil },
            set: { if !$0 { restoring = nil } }
        ), titleVisibility: .visible) {
            Button("恢复", role: .destructive) {
                if let info = restoring { restore(info) }
            }
            Button("取消", role: .cancel) { restoring = nil }
        } message: {
            if let info = restoring {
                Text("\(Fmt.stamp.string(from: info.date)) 的备份会覆盖当前清单。")
            }
        }
        .overlay {
            if working {
                ZStack {
                    Color.black.opacity(0.12).ignoresSafeArea()
                    ProgressView().tint(PV.accent)
                        .padding(18)
                        .background(RoundedRectangle(cornerRadius: 14).fill(PV.card))
                }
            }
        }
    }

    private func reload() async {
        backups = await Store.shared.listBackups()
        loading = false
    }

    private func makeBackup() {
        working = true
        Task {
            await app.backupNow()
            backups = await Store.shared.listBackups()
            working = false
        }
    }

    private func restore(_ info: BackupInfo) {
        restoring = nil
        working = true
        Task {
            do {
                let doc = try await Store.shared.loadBackup(name: info.name)
                await app.restore(doc)
            } catch {
                app.toast = "恢复失败：\(error.localizedDescription)"
            }
            working = false
        }
    }

    private func delete(_ info: BackupInfo) {
        Task {
            await Store.shared.deleteBackup(name: info.name)
            backups = await Store.shared.listBackups()
        }
    }
}
