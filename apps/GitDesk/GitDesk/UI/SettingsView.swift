import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel

    @State private var showAccount = false
    @State private var showClientID = false
    @State private var confirmClear = false
    @State private var clientIDDraft = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                accountCard

                SectionHeader(title: "账号")
                GroupCard {
                    Button {
                        showAccount = true
                    } label: {
                        ValueRow(title: "已登录账号", value: "\(model.accounts.count) 个")
                    }
                    .buttonStyle(.plain)

                    Hairline()

                    NavigationLink {
                        TokenListView(embedded: true)
                    } label: {
                        ValueRow(title: "令牌管理", value: "\(model.activeTokens.count) 个")
                    }
                    .buttonStyle(.plain)

                    Hairline()

                    Button {
                        clientIDDraft = model.clientID
                        showClientID = true
                    } label: {
                        HStack(spacing: 8) {
                            Text("OAuth Client ID")
                                .font(.system(size: 14))
                                .foregroundColor(DS.text)
                            Spacer(minLength: 8)
                            Text(model.clientID.isEmpty ? "未设置" : shorten(model.clientID))
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundColor(DS.text3)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(DS.text3)
                        }
                        .padding(.horizontal, 15)
                        .frame(height: 50)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                SectionHeader(title: "安全")
                    .padding(.top, 2)
                GroupCard {
                    ToggleRow(icon: "lock",
                              title: "打开时验证",
                              subtitle: "重开 App 时要求 Face ID 或设备密码",
                              isOn: Binding(
                                get: { model.data.settings.requireUnlock },
                                set: { value in Task { await model.setRequireUnlock(value) } }
                              ))
                    Hairline()
                    ToggleRow(icon: "checkmark.shield",
                              title: "切后台时模糊内容",
                              subtitle: "不让仓库名出现在多任务快照里",
                              isOn: Binding(
                                get: { model.data.settings.blurInBackground },
                                set: { value in Task { await model.setBlurInBackground(value) } }
                              ))
                    Hairline()
                    KVRow(icon: "clock", title: "复制令牌后清空剪贴板", subtitle: nil) {
                        Text("60 秒")
                            .font(.system(size: 13))
                            .foregroundColor(DS.text3)
                    }
                }

                Button {
                    confirmClear = true
                } label: {
                    Text("清除本机全部数据")
                }
                .buttonStyle(DangerOutlineButtonStyle())
                .padding(.top, 8)

                Text("会删掉所有令牌与缓存，不影响 GitHub 上的仓库\nGitDesk 1.0.0 (1)")
                    .font(.system(size: 11.5))
                    .foregroundColor(DS.text3)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 28)
        }
        .background(DS.bg.ignoresSafeArea())
        .navTitle("设置")
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                AvatarView(login: model.activeAccount?.login ?? "?", size: 30)
            }
        }
        .sheet(isPresented: $showAccount) {
            AccountSheet()
        }
        .sheet(isPresented: $showClientID) {
            clientIDEditor
        }
        .confirmationDialog("清除本机全部数据？",
                            isPresented: $confirmClear,
                            titleVisibility: .visible) {
            Button("清除并退出", role: .destructive) {
                Task { await model.clearAll() }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("会删除 \(model.accounts.count) 个账号、\(model.data.tokens.count) 个令牌和全部缓存。GitHub 上已签发的令牌不会被吊销，清除前请先去网页把它们删掉。")
        }
    }

    private var accountCard: some View {
        HStack(spacing: 12) {
            AvatarView(login: model.activeAccount?.login ?? "?", size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.activeAccount?.login ?? "未登录")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(DS.text)
                Text("\(model.repos.count) 个仓库 · \(model.activeTokens.count) 个令牌")
                    .font(.system(size: 12))
                    .foregroundColor(DS.text3)
            }
            Spacer(minLength: 8)
            Button("切换") { showAccount = true }
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(DS.text)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(DS.panel2))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(DS.line, lineWidth: 1))
                .buttonStyle(.plain)
        }
        .padding(15)
        .background(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).fill(DS.panel))
        .overlay(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).stroke(DS.line, lineWidth: 1))
    }

    private var clientIDEditor: some View {
        VStack(alignment: .leading, spacing: 14) {
            Capsule()
                .fill(Color(hex: 0x3C465A))
                .frame(width: 38, height: 5)
                .frame(maxWidth: .infinity)
                .padding(.top, 8)

            Text("OAuth Client ID")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(DS.text)

            Text("换一个账号登录时，用的还是这个 Client ID。它不是密钥，可以公开。")
                .font(.system(size: 12.5))
                .foregroundColor(DS.text2)
                .fixedSize(horizontal: false, vertical: true)

            TextField("Ov23li…", text: $clientIDDraft)
                .font(.system(size: 14, design: .monospaced))
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .padding(.horizontal, 14)
                .frame(height: 46)
                .background(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).fill(DS.panel))
                .overlay(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).stroke(DS.line, lineWidth: 1))

            Button("保存") {
                Task { await model.updateClientID(clientIDDraft) }
                showClientID = false
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(clientIDDraft.trimmingCharacters(in: .whitespaces).isEmpty)

            Button("取消") { showClientID = false }
                .buttonStyle(GhostButtonStyle())

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 20)
        .background(DS.bg.ignoresSafeArea())
        .presentationDetents([.height(340)])
    }

    private func shorten(_ id: String) -> String {
        guard id.count > 12 else { return id }
        return String(id.prefix(8)) + "…" + String(id.suffix(4))
    }
}
