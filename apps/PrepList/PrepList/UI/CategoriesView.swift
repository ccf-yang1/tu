import SwiftUI

struct CategoryEditTarget: Identifiable {
    enum Mode {
        case add
        case rename
    }

    let id = UUID()
    let mode: Mode
    let category: Category?
}

struct CategoriesView: View {
    let side: Side
    @EnvironmentObject private var app: AppModel
    @State private var editTarget: CategoryEditTarget?
    @State private var deleting: Category?

    private var cats: [Category] { app.categories(side) }

    var body: some View {
        List {
            Section {
                ForEach(cats) { c in
                    Button {
                        editTarget = CategoryEditTarget(mode: .rename, category: c)
                    } label: {
                        HStack(spacing: 11) {
                            ZStack {
                                Circle()
                                    .fill(Color(hex: c.tintHex).opacity(0.12))
                                    .frame(width: 30, height: 30)
                                Image(systemName: c.icon)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(Color(hex: c.tintHex))
                            }
                            Text(c.name)
                                .font(.system(size: 14.5))
                                .foregroundColor(PV.text)
                            if c.isCustom {
                                PVBadge(text: "自定义")
                            }
                            Spacer()
                            Text("\(count(c.id)) 条")
                                .font(.system(size: 11.5))
                                .foregroundColor(PV.text3)
                        }
                        .padding(.vertical, 2)
                    }
                    .buttonStyle(.plain)
                    .swipeActions(edge: .trailing) {
                        Button {
                            deleting = c
                        } label: {
                            Label("删除", systemImage: "trash")
                        }
                        .tint(PV.danger)
                    }
                }
                .onMove { from, to in
                    app.moveCategories(side, from: from, to: to)
                }
            } footer: {
                Text("删除分类不会删除里面的条目，会移到该清单的第一个分类。拖动右侧手柄可以调整顺序。")
                    .font(.system(size: 11))
                    .foregroundColor(PV.text3)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(PV.bg.ignoresSafeArea())
        .navigationTitle("分类管理")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(PV.bg, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                EditButton()
                    .font(.system(size: 14))
                    .foregroundColor(PV.accent)
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    editTarget = CategoryEditTarget(mode: .add, category: nil)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .semibold))
                }
                .tint(PV.accent)
            }
        }
        .sheet(item: $editTarget) { target in
            CategoryEditSheet(side: side,
                              target: target)
                .environmentObject(app)
        }
        .confirmationDialog("删除「\(deleting?.name ?? "")」？", isPresented: Binding(
            get: { deleting != nil },
            set: { if !$0 { deleting = nil } }
        ), titleVisibility: .visible) {
            Button("删除分类", role: .destructive) {
                if let c = deleting { app.deleteCategory(c.id) }
                deleting = nil
            }
            Button("取消", role: .cancel) { deleting = nil }
        } message: {
            Text("里面的条目会移到第一个分类，不会被删除。")
        }
    }

    private func count(_ id: String) -> Int {
        app.doc.items.filter { $0.categoryID == id }.count
    }
}

// MARK: - 新建 / 重命名

struct CategoryEditSheet: View {
    let side: Side
    let target: CategoryEditTarget

    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @FocusState private var focused: Bool

    private var isAdd: Bool { target.mode == .add }

    var body: some View {
        VStack(spacing: 0) {
            PVSheetHeader(title: isAdd ? "新建分类" : "重命名",
                          subtitle: side == .mom ? "妈妈清单" : "宝宝清单",
                          trailingTitle: "保存",
                          trailingEnabled: !name.trimmingCharacters(in: .whitespaces).isEmpty,
                          onClose: { dismiss() },
                          onTrailing: { save() })

            VStack(alignment: .leading, spacing: 8) {
                Text("分类名称")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(PV.text3)
                TextField("比如「产检随身」「朋友送的」", text: $name)
                    .font(.system(size: 16))
                    .padding(.horizontal, 14)
                    .frame(height: 48)
                    .background(RoundedRectangle(cornerRadius: 12).fill(PV.card))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(PV.line, lineWidth: 1))
                    .focused($focused)
                    .submitLabel(.done)
                    .onSubmit { save() }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)

            Spacer(minLength: 10)
        }
        .background(PV.bg.ignoresSafeArea())
        .presentationDetents([.height(240)])
        .onAppear {
            if let c = target.category { name = c.name }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { focused = true }
        }
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        if let c = target.category {
            app.renameCategory(c.id, to: trimmed)
        } else {
            app.addCategory(name: trimmed, side: side, icon: "tag.fill")
        }
        dismiss()
    }
}
