import SwiftUI

// MARK: - 筛选状态

struct FilterState: Equatable {
    enum Status: String, CaseIterable, Identifiable {
        case all, todo, bought
        var id: String { rawValue }
        var title: String {
            switch self {
            case .all: return "全部"
            case .todo: return "未买"
            case .bought: return "已买"
            }
        }
    }

    enum Preset: String, CaseIterable, Identifiable {
        case all, next7, next30, phaseA, phaseB, custom
        var id: String { rawValue }

        func title(_ side: Side) -> String {
            switch self {
            case .all: return "全部时间"
            case .next7: return "未来 7 天"
            case .next30: return "未来 30 天"
            case .phaseA: return side == .mom ? "产前 1 个月" : "出生前"
            case .phaseB: return side == .mom ? "产后 3 个月" : "出生后 1 年"
            case .custom: return "自定义"
            }
        }
    }

    var preset: Preset = .all
    var customStart: Date = Date()
    var customEnd: Date = Date().adding(days: 30)
    var categories: Set<String> = []
    var status: Status = .all

    var isActive: Bool {
        preset != .all || !categories.isEmpty || status != .all
    }

    func range(reference: Date, today: Date) -> ClosedRange<Int>? {
        let t = today.startOfDay.days(since: reference)
        switch preset {
        case .all:
            return nil
        case .next7:
            return t ... (t + 7)
        case .next30:
            return t ... (t + 30)
        case .phaseA:
            return (reference > today ? -30 : -30) ... 3
        case .phaseB:
            return 0 ... 120
        case .custom:
            let a = customStart.startOfDay.days(since: reference)
            let b = customEnd.startOfDay.days(since: reference)
            return min(a, b) ... max(a, b)
        }
    }

    func summary(_ side: Side, reference: Date, today: Date) -> String {
        var parts: [String] = []
        if preset != .all {
            if preset == .custom {
                parts.append("\(Fmt.monthDay.string(from: customStart))–\(Fmt.monthDay.string(from: customEnd))")
            } else {
                parts.append(preset.title(side))
            }
        }
        if !categories.isEmpty {
            parts.append("\(categories.count) 个分类")
        }
        if status != .all {
            parts.append(status.title)
        }
        return parts.isEmpty ? "全部" : parts.joined(separator: " · ")
    }
}

// MARK: - 流式布局

struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? 320
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0

        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x + size.width > maxWidth && x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX && x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

// MARK: - 面板

struct FilterSheet: View {
    let side: Side
    let reference: Date
    let categories: [Category]
    @Binding var filter: FilterState
    let matchCount: (FilterState) -> Int
    let onApply: (FilterState) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: FilterState

    init(side: Side,
         reference: Date,
         categories: [Category],
         filter: Binding<FilterState>,
         matchCount: @escaping (FilterState) -> Int,
         onApply: @escaping (FilterState) -> Void) {
        self.side = side
        self.reference = reference
        self.categories = categories
        self._filter = filter
        self.matchCount = matchCount
        self.onApply = onApply
        self._draft = State(initialValue: filter.wrappedValue)
    }

    private var count: Int { matchCount(draft) }

    var body: some View {
        VStack(spacing: 0) {
            PVSheetHeader(title: "筛选",
                          subtitle: "条件可以叠加",
                          onClose: { dismiss() })

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    // 时间
                    VStack(alignment: .leading, spacing: 10) {
                        Text("时间段")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(PV.text)
                        FlowLayout(spacing: 8) {
                            ForEach(FilterState.Preset.allCases) { p in
                                PVChip(title: p.title(side),
                                       selected: draft.preset == p,
                                       tint: PV.tint(side)) {
                                    draft.preset = p
                                }
                            }
                        }

                        if draft.preset == .custom {
                            HStack(spacing: 10) {
                                DatePicker("", selection: $draft.customStart, displayedComponents: .date)
                                    .labelsHidden()
                                    .datePickerStyle(.compact)
                                    .environment(\.locale, Locale(identifier: "zh_CN"))
                                Text("至")
                                    .font(.system(size: 12))
                                    .foregroundColor(PV.text3)
                                DatePicker("", selection: $draft.customEnd, displayedComponents: .date)
                                    .labelsHidden()
                                    .datePickerStyle(.compact)
                                    .environment(\.locale, Locale(identifier: "zh_CN"))
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 12).fill(PV.card2))
                        }
                    }

                    // 分类
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("分类")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(PV.text)
                            Spacer()
                            if !draft.categories.isEmpty {
                                Button("清空") { draft.categories.removeAll() }
                                    .font(.system(size: 12))
                                    .foregroundColor(PV.text3)
                            }
                        }
                        FlowLayout(spacing: 8) {
                            ForEach(categories) { c in
                                PVChip(title: c.name,
                                       icon: c.icon,
                                       selected: draft.categories.contains(c.id),
                                       tint: PV.tint(side)) {
                                    if draft.categories.contains(c.id) {
                                        draft.categories.remove(c.id)
                                    } else {
                                        draft.categories.insert(c.id)
                                    }
                                }
                            }
                        }
                    }

                    // 状态
                    VStack(alignment: .leading, spacing: 10) {
                        Text("购买状态")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(PV.text)
                        Picker("", selection: $draft.status) {
                            ForEach(FilterState.Status.allCases) { s in
                                Text(s.title).tag(s)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    Text("当前条件命中 \(count) 条")
                        .font(.system(size: 12))
                        .foregroundColor(PV.text3)
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 20)
            }

            VStack(spacing: 10) {
                PVButton(title: count > 0 ? "查看 \(count) 条" : "没有符合的条目",
                         tint: PV.tint(side),
                         enabled: count > 0) {
                    onApply(draft)
                    dismiss()
                }
                Button("重置全部条件") {
                    draft = FilterState()
                }
                .font(.system(size: 13))
                .foregroundColor(PV.text2)
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .background(PV.bg)
        }
        .background(PV.bg.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}
