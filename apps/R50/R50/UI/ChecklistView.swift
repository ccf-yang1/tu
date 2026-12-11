import SwiftUI

/// 拍前 2 分钟清单（可勾选，状态本机保存）
struct ChecklistView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Card(title: "出发前 2 分钟", dot: .green) {
                        VStack(spacing: 0) {
                            ForEach(Store.checklistItems, id: \.id) { item in
                                checkRow(item)
                            }
                        }
                    }
                    NoticeBox(kind: .ok,
                              text: "全勾完再开拍。清单状态会记住，下次打开还是上次的进度。")
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 24)
            }
            .background(DS.bg.ignoresSafeArea())
            .navigationTitle("拍前清单")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                        .font(.system(size: 13, weight: .semibold))
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func checkRow(_ item: (id: String, title: String, note: String)) -> some View {
        Button {
            store.toggleCheck(item.id)
        } label: {
            HStack(alignment: .center, spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 5)
                        .fill(store.isChecked(item.id) ? DS.green : DS.card2)
                        .frame(width: 17, height: 17)
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(store.isChecked(item.id) ? DS.green : DS.line, lineWidth: 1.2)
                        .frame(width: 17, height: 17)
                    if store.isChecked(item.id) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .black))
                            .foregroundColor(Color(red: 0.05, green: 0.07, blue: 0.08))
                    }
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(store.isChecked(item.id) ? DS.dim : DS.txt)
                        .strikethrough(store.isChecked(item.id))
                    Text(item.note)
                        .font(.system(size: 9.5))
                        .foregroundColor(DS.dim)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
    }
}
