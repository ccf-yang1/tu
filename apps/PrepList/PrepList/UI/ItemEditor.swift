import SwiftUI

struct ItemEditor: View {
    let side: Side
    let item: Item?
    let reference: Date
    let defaultOffset: Int

    var onSave: (Item) -> Void
    var onDelete: ((Item) -> Void)?

    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var kind: ItemKind
    @State private var title: String
    @State private var note: String
    @State private var categoryID: String
    @State private var date: Date
    @State private var quantity: Double
    @State private var qtyText: String
    @State private var unit: String
    @State private var isBought: Bool
    @State private var showDelete = false
    @FocusState private var focusTitle: Bool

    private static let units = ["个", "件", "包", "盒", "条", "套", "双", "斤", "瓶", "罐",
                                "台", "张", "卷", "把", "本", "片", "对", "箱", "支", "块", "袋"]

    init(side: Side,
         item: Item?,
         reference: Date,
         defaultOffset: Int,
         onSave: @escaping (Item) -> Void,
         onDelete: ((Item) -> Void)? = nil) {
        self.side = side
        self.item = item
        self.reference = reference
        self.defaultOffset = defaultOffset
        self.onSave = onSave
        self.onDelete = onDelete

        _kind = State(initialValue: item?.kind ?? .supply)
        _title = State(initialValue: item?.title ?? "")
        _note = State(initialValue: item?.note ?? "")
        _categoryID = State(initialValue: item?.categoryID ?? "")
        _date = State(initialValue: item.map { reference.adding(days: $0.offsetDays) }
                      ?? reference.adding(days: defaultOffset))
        _quantity = State(initialValue: item?.quantity ?? 1)
        _qtyText = State(initialValue: ItemEditor.formatQty(item?.quantity ?? 1))
        _unit = State(initialValue: item?.unit ?? "个")
        _isBought = State(initialValue: item?.isBought ?? false)
    }

    private var offset: Int {
        date.startOfDay.days(since: reference.startOfDay)
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !categoryID.isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            PVSheetHeader(title: item == nil ? "新增" : "编辑",
                          subtitle: side == .mom ? "妈妈清单" : "宝宝清单",
                          trailingTitle: "保存",
                          trailingEnabled: canSave,
                          onClose: { dismiss() },
                          onTrailing: { save() })

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // 类型
                    Picker("", selection: $kind) {
                        Text("物资").tag(ItemKind.supply)
                        Text("注意事项").tag(ItemKind.tip)
                    }
                    .pickerStyle(.segmented)

                    // 名称
                    PVCard(padding: 14) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(kind == .supply ? "买什么" : "提醒什么")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundColor(PV.text3)
                            TextField(kind == .supply ? "比如「产褥垫 60×90」" : "比如「破水后平躺，立刻去医院」",
                                      text: $title,
                                      axis: .vertical)
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(PV.text)
                                .lineLimit(1 ... 3)
                                .focused($focusTitle)
                        }
                    }

                    // 分类
                    VStack(alignment: .leading, spacing: 9) {
                        Text("分类")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(PV.text3)
                        FlowLayout(spacing: 8) {
                            ForEach(app.categories(side)) { c in
                                PVChip(title: c.name,
                                       icon: c.icon,
                                       selected: categoryID == c.id,
                                       tint: PV.tint(side)) {
                                    categoryID = c.id
                                }
                            }
                        }
                    }

                    // 时间
                    VStack(alignment: .leading, spacing: 9) {
                        Text("时间")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(PV.text3)
                        PVCard(padding: 14) {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(Fmt.offsetLabel(side: side, offset: offset))
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundColor(PV.tint(side))
                                        Text(Fmt.fullDate.string(from: date))
                                            .font(.system(size: 11.5))
                                            .foregroundColor(PV.text3)
                                    }
                                    Spacer()
                                    DatePicker("", selection: $date, displayedComponents: .date)
                                        .datePickerStyle(.compact)
                                        .labelsHidden()
                                        .environment(\.locale, Locale(identifier: "zh_CN"))
                                }
                                Text(side == .mom
                                     ? "改预产期后，这条会自动跟着平移"
                                     : "按宝宝生日换算，改生日后自动跟着平移")
                                    .font(.system(size: 10.5))
                                    .foregroundColor(PV.text3)
                            }
                        }
                    }

                    // 数量
                    if kind == .supply {
                        VStack(alignment: .leading, spacing: 9) {
                            Text("数量")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(PV.text3)
                            PVCard(padding: 12) {
                                HStack(spacing: 10) {
                                    stepButton("minus") { bump(-1) }
                                    TextField("1", text: $qtyText)
                                        .keyboardType(.decimalPad)
                                        .multilineTextAlignment(.center)
                                        .font(.system(size: 20, weight: .semibold))
                                        .foregroundColor(PV.text)
                                        .frame(width: 62)
                                    stepButton("plus") { bump(1) }

                                    Spacer()

                                    Menu {
                                        ForEach(Self.units, id: \.self) { u in
                                            Button(u) { unit = u }
                                        }
                                    } label: {
                                        HStack(spacing: 4) {
                                            Text(unit)
                                                .font(.system(size: 14, weight: .medium))
                                                .foregroundColor(PV.text)
                                            Image(systemName: "chevron.up.chevron.down")
                                                .font(.system(size: 9))
                                                .foregroundColor(PV.text3)
                                        }
                                        .padding(.horizontal, 12)
                                        .frame(height: 34)
                                        .background(Capsule().fill(PV.card2))
                                    }
                                }
                            }
                        }
                    }

                    // 备注
                    VStack(alignment: .leading, spacing: 9) {
                        Text("备注")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(PV.text3)
                        PVCard(padding: 14) {
                            TextField("为什么买、买哪种、注意什么（可留空）",
                                      text: $note,
                                      axis: .vertical)
                                .font(.system(size: 14))
                                .foregroundColor(PV.text)
                                .lineLimit(2 ... 5)
                        }
                    }

                    if kind == .supply {
                        PVCard(padding: 14) {
                            Toggle(isOn: $isBought) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("已经买了")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(PV.text)
                                    Text("计入已买进度，不计入待买")
                                        .font(.system(size: 11))
                                        .foregroundColor(PV.text3)
                                }
                            }
                            .tint(PV.ok)
                        }
                    }

                    if item != nil {
                        PVButton(title: "删除这一条", style: .danger) {
                            showDelete = true
                        }
                        .padding(.top, 2)
                    }

                    Color.clear.frame(height: 20)
                }
                .padding(.horizontal, 18)
                .padding(.top, 6)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(PV.bg.ignoresSafeArea())
        .presentationDragIndicator(.visible)
        .confirmationDialog("删除这一条？", isPresented: $showDelete, titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                if let item { onDelete?(item) }
                dismiss()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("删除后不会进入回收站，需要重新添加。")
        }
        .onAppear {
            if categoryID.isEmpty {
                categoryID = app.categories(side).first?.id ?? ""
            }
            if item == nil {
                focusTitle = false
            }
        }
    }

    static func formatQty(_ value: Double) -> String {
        let r = value.rounded()
        return abs(value - r) < 0.01 ? "\(Int(r))" : String(format: "%.1f", value)
    }

    private func bump(_ delta: Double) {
        let current = Double(qtyText) ?? quantity
        let next = min(9999, max(1, current + delta))
        quantity = next
        qtyText = Self.formatQty(next)
    }

    private func stepButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(PV.tint(side))
                .frame(width: 34, height: 34)
                .background(Circle().fill(PV.soft(side)))
        }
        .buttonStyle(.plain)
    }

    private func save() {
        guard canSave else { return }
        var result = item ?? Item(side: side,
                                  kind: kind,
                                  title: title,
                                  categoryID: categoryID,
                                  offsetDays: offset)
        result.kind = kind
        result.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        result.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        result.categoryID = categoryID
        result.offsetDays = offset
        let parsed = Double(qtyText) ?? quantity
        result.quantity = kind == .supply ? max(0, min(9999, parsed)) : 0
        result.unit = kind == .supply ? unit : ""
        if result.isBought != isBought {
            result.isBought = isBought
            result.boughtAt = isBought ? Date() : nil
        }
        result.updatedAt = Date()
        onSave(result)
        dismiss()
    }
}
