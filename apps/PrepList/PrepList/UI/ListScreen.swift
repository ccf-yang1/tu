import SwiftUI

// MARK: - 编辑目标

struct EditorTarget: Identifiable {
    let id = UUID()
    var item: Item?
}

enum DateSheetKind: String, Identifiable {
    case due
    case birth
    var id: String { rawValue }
}

// MARK: - 清单页

struct ListScreen: View {
    let side: Side
    @Binding var tab: Int
    @EnvironmentObject private var app: AppModel

    @State private var filter = FilterState()
    @State private var showFilter = false
    @State private var editing: EditorTarget?
    @State private var selecting = false
    @State private var selection: Set<String> = []
    @State private var searchText = ""
    @State private var showSearch = false
    @State private var confirm: ConfirmKind?
    @State private var dateSheet: DateSheetKind?

    private enum ConfirmKind: Identifiable {
        case single(Item)
        case batch(Int)

        var id: String {
            switch self {
            case .single(let item): return item.id
            case .batch: return "batch"
            }
        }
    }

    private var reference: Date { app.doc.referenceDate(for: side) }
    private var today: Date { Date() }

    // MARK: 数据

    private func matches(_ item: Item, _ f: FilterState) -> Bool {
        if f.status == .todo && item.isBought { return false }
        if f.status == .bought && !item.isBought { return false }
        if !f.categories.isEmpty && !f.categories.contains(item.categoryID) { return false }
        if let r = f.range(reference: reference, today: today), !r.contains(item.offsetDays) {
            return false
        }
        if !searchText.isEmpty {
            let hit = item.title.localizedCaseInsensitiveContains(searchText)
                || item.note.localizedCaseInsensitiveContains(searchText)
            if !hit { return false }
        }
        return true
    }

    private var visible: [Item] {
        app.doc.items(of: side)
            .filter { $0.kind == .supply || app.doc.showTips }
            .filter { matches($0, filter) }
            .filter { !(app.doc.hideBoughtByDefault && $0.isBought && filter.status == .all) }
            .sorted { a, b in
                if a.offsetDays != b.offsetDays { return a.offsetDays < b.offsetDays }
                if a.kind != b.kind { return a.kind == .supply }
                return a.title < b.title
            }
    }

    private var groups: [ItemGroup] {
        let items = visible
        var result: [ItemGroup] = []
        for b in Timeline.all(side) {
            let list = items.filter { b.range.contains($0.offsetDays) }
            if !list.isEmpty { result.append(ItemGroup(bucket: b, items: list)) }
        }
        let covered = Set(result.flatMap { $0.items.map(\.id) })
        let rest = items.filter { !covered.contains($0.id) }
        if !rest.isEmpty {
            result.append(ItemGroup(bucket: Bucket(id: "other", title: "其他时间", hint: "", range: 0 ... 0),
                                    items: rest))
        }
        return result
    }

    private var pendingInView: Int {
        visible.filter { $0.kind == .supply && !$0.isBought }.count
    }

    // MARK: Body

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                topBar

                if showSearch {
                    searchBar
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }

                hero

                categoryRow

                if filter.isActive || app.doc.hideBoughtByDefault {
                    filterSummary
                }

                if !selecting && pendingInView > 0 {
                    HStack(spacing: 6) {
                        Circle().fill(PV.tint(side)).frame(width: 5, height: 5)
                        Text("还有 \(pendingInView) 件没买")
                            .font(.system(size: 12))
                            .foregroundColor(PV.text2)
                        Spacer()
                    }
                    .padding(.horizontal, 4)
                }

                if visible.isEmpty {
                    PVEmpty(icon: filter.isActive ? "line.3.horizontal.decrease.circle" : "checkmark.circle",
                            title: filter.isActive ? "这些条件下没有条目" : "这一栏还是空的",
                            message: filter.isActive
                                ? "试着放宽时间段或分类，也可以直接新增一条。"
                                : "点右下角的 + 添加第一条。",
                            actionTitle: filter.isActive ? "清空筛选" : nil,
                            action: filter.isActive ? ({ filter = FilterState() }) : nil)
                        .padding(.top, 20)
                } else {
                    ForEach(groups) { group in
                        section(group.bucket, items: group.items)
                    }
                }

                Color.clear.frame(height: selecting ? 90 : 84)
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
        }
        .background(PV.bg.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) {
            if selecting {
                batchBar
            } else {
                fab
            }
        }
        .sheet(item: $editing) { target in
            ItemEditor(side: side,
                       item: target.item,
                       reference: reference,
                       defaultOffset: defaultOffset) { saved in
                if target.item == nil {
                    app.add(saved)
                } else {
                    app.update(saved)
                }
            } onDelete: { item in
                app.delete([item.id])
            }
            .environmentObject(app)
        }
        .sheet(isPresented: $showFilter) {
            FilterSheet(side: side,
                        reference: reference,
                        categories: app.categories(side),
                        filter: $filter,
                        matchCount: { f in
                            app.doc.items(of: side)
                                .filter { $0.kind == .supply || app.doc.showTips }
                                .filter { matches($0, f) }
                                .count
                        },
                        onApply: { filter = $0 })
        }
        .sheet(item: $dateSheet) { kind in
            DateSheet(kind: kind)
                .environmentObject(app)
        }
        .alert("确认删除", isPresented: Binding(
            get: { confirm != nil },
            set: { if !$0 { confirm = nil } }
        )) {
            Button("删除", role: .destructive) { performDelete() }
            Button("取消", role: .cancel) { confirm = nil }
        } message: {
            Text(confirmMessage)
        }
        .animation(.easeInOut(duration: 0.18), value: showSearch)
        .animation(.easeInOut(duration: 0.18), value: selecting)
    }

    private var confirmMessage: String {
        switch confirm {
        case .single(let item):
            return "「\(item.title)」会被永久删除，不会进入回收站。"
        case .batch(let n):
            return "选中的 \(n) 条会被永久删除，不会进入回收站。"
        case .none:
            return ""
        }
    }

    private func performDelete() {
        switch confirm {
        case .single(let item):
            app.delete([item.id])
            selection.remove(item.id)
        case .batch:
            app.delete(selection)
            selection.removeAll()
            selecting = false
        case .none:
            break
        }
        confirm = nil
    }

    private var defaultOffset: Int {
        if side == .mom {
            let st = Age.mom(due: app.dueDate)
            if st.hasDue && st.daysToDue > 21 { return -14 }
            return 3
        }
        return 0
    }

    // MARK: 顶部

    private var topBar: some View {
        HStack(alignment: .center, spacing: 10) {
            if selecting {
                Text("已选 \(selection.count) 条")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(PV.text)
                Spacer()
                Button("取消") {
                    selecting = false
                    selection.removeAll()
                }
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(PV.text2)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text(side == .mom ? "妈妈清单" : "宝宝清单")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundColor(PV.text)
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundColor(PV.text3)
                }
                Spacer()

                iconButton("magnifyingglass") {
                    withAnimation {
                        showSearch.toggle()
                        if !showSearch { searchText = "" }
                    }
                }

                Button {
                    showFilter = true
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundColor(PV.text)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(PV.card))
                            .overlay(Circle().stroke(PV.line, lineWidth: 1))
                        if filter.isActive {
                            Circle().fill(PV.tint(side))
                                .frame(width: 8, height: 8)
                                .offset(x: 1, y: -1)
                        }
                    }
                }
                .buttonStyle(.plain)

                NavigationLink(value: Route.settings) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundColor(PV.text)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(PV.card))
                        .overlay(Circle().stroke(PV.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 8)
    }

    private var subtitle: String {
        switch side {
        case .mom:
            let st = Age.mom(due: app.dueDate)
            if st.hasDue {
                return st.overdue
                    ? "已过预产期 \(-st.daysToDue) 天 · 共 \(app.doc.supplyCount(of: .mom)) 条物资"
                    : "孕 \(st.week) 周 \(st.day) 天 · 共 \(app.doc.supplyCount(of: .mom)) 条物资"
            }
            return "产前 1 个月到产后 3 个月"
        case .baby:
            let st = Age.baby(birth: app.birthDate ?? app.dueDate)
            if st.hasBirth {
                return "\(st.months) 个月 \(st.days) 天 · 共 \(app.doc.supplyCount(of: .baby)) 条物资"
            }
            return "出生到 1 岁"
        }
    }

    private func iconButton(_ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: 17, weight: .medium))
                .foregroundColor(PV.text)
                .frame(width: 34, height: 34)
                .background(Circle().fill(PV.card))
                .overlay(Circle().stroke(PV.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14))
                .foregroundColor(PV.text3)
            TextField("搜名称或备注，比如「产褥垫」", text: $searchText)
                .font(.system(size: 14))
                .submitLabel(.search)
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundColor(PV.text3)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 13)
        .frame(height: 40)
        .background(Capsule().fill(PV.card))
        .overlay(Capsule().stroke(PV.line, lineWidth: 1))
    }

    // MARK: 顶部卡片

    private var hero: some View {
        PVCard(padding: 18) {
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 7) {
                    if side == .mom { momHeroText } else { babyHeroText }
                }
                Spacer(minLength: 6)
                ringBlock
            }
        }
    }

    @ViewBuilder
    private var momHeroText: some View {
        let st = Age.mom(due: app.dueDate)
        if st.hasDue {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(st.overdue ? "产后" : "孕 \(st.week) 周")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundColor(PV.accent)
                if !st.overdue {
                    Text("+ \(st.day) 天")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(PV.accent.opacity(0.7))
                }
            }
            Text(st.overdue
                 ? "预产期已过 \(-st.daysToDue) 天"
                 : "预产期 \(Fmt.monthDay.string(from: app.dueDate ?? Date())) · 还有 \(st.daysToDue) 天")
                .font(.system(size: 12.5))
                .foregroundColor(PV.text2)

            HStack(spacing: 5) {
                Image(systemName: "shippingbox")
                    .font(.system(size: 10))
                Text("待买 \(app.momPending) 件")
                    .font(.system(size: 11.5, weight: .medium))
            }
            .foregroundColor(PV.accent)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(PV.accentSoft))
        } else {
            Text("还没设预产期")
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(PV.text)
            Text("设了才能把每条物资换算成日期和孕周")
                .font(.system(size: 12))
                .foregroundColor(PV.text2)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                dateSheet = .due
            } label: {
                Text("去设置")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .frame(height: 30)
                    .background(Capsule().fill(PV.accent))
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var babyHeroText: some View {
        let st = Age.baby(birth: app.birthDate ?? app.dueDate)
        if st.hasBirth {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(st.months) 个月")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundColor(PV.ok)
                Text("\(st.days) 天")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(PV.ok.opacity(0.7))
            }
            Text("距 1 岁还有 \(st.daysToYear) 天")
                .font(.system(size: 12.5))
                .foregroundColor(PV.text2)
            HStack(spacing: 5) {
                Image(systemName: "shippingbox")
                    .font(.system(size: 10))
                Text("待买 \(app.babyPending) 件")
                    .font(.system(size: 11.5, weight: .medium))
            }
            .foregroundColor(PV.ok)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(PV.okSoft))
        } else {
            Text(app.dueDate == nil ? "还没填生日" : "宝宝还没出生")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(PV.text)
            Text(app.dueDate == nil
                 ? "填了生日才能按月龄提醒"
                 : "按预产期先备着，出生后再改")
                .font(.system(size: 12))
                .foregroundColor(PV.text2)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                dateSheet = .birth
            } label: {
                Text(app.dueDate == nil ? "填生日" : "已出生，填生日")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .frame(height: 30)
                    .background(Capsule().fill(PV.ok))
            }
            .buttonStyle(.plain)
        }
    }

    private var ringBlock: some View {
        let total = app.doc.supplyCount(of: side)
        let bought = app.doc.boughtCount(of: side)
        return ZStack {
            ProgressRing(progress: app.progress(side), size: 62, lineWidth: 6, tint: PV.tint(side))
            VStack(spacing: 0) {
                Text("\(bought)")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(PV.text)
                Text("/ \(total)")
                    .font(.system(size: 9.5))
                    .foregroundColor(PV.text3)
            }
        }
    }

    // MARK: 分类

    private var categoryRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                PVChip(title: "全部",
                       selected: filter.categories.isEmpty,
                       tint: PV.tint(side)) {
                    filter.categories.removeAll()
                }
                ForEach(app.categories(side)) { c in
                    PVChip(title: c.name,
                           icon: c.icon,
                           selected: filter.categories.contains(c.id),
                           tint: PV.tint(side)) {
                        if filter.categories.contains(c.id) {
                            filter.categories.remove(c.id)
                        } else {
                            filter.categories.insert(c.id)
                        }
                    }
                }
                NavigationLink(value: Route.categories(side)) {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(PV.text2)
                        .frame(width: 34, height: 32)
                        .background(Capsule().fill(PV.card))
                        .overlay(Capsule().stroke(PV.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 2)
            .padding(.vertical, 2)
        }
        .scrollClipDisabledIfAvailable()
    }

    private var filterSummary: some View {
        HStack(spacing: 8) {
            Image(systemName: "line.3.horizontal.decrease")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(PV.tint(side))
            Text(filter.summary(side, reference: reference, today: today))
                .font(.system(size: 12))
                .foregroundColor(PV.text2)
                .lineLimit(1)
            if app.doc.hideBoughtByDefault {
                Text("· 隐藏已买")
                    .font(.system(size: 12))
                    .foregroundColor(PV.text2)
            }
            Spacer()
            Button("清空") {
                filter = FilterState()
                app.setHideBought(false)
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(PV.text3)
        }
        .padding(.horizontal, 12)
        .frame(height: 34)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(PV.card2))
    }

    // MARK: 分组

    private func section(_ bucket: Bucket, items: [Item]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(bucket.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(PV.text)
                Text(bucket.hint)
                    .font(.system(size: 11))
                    .foregroundColor(PV.text3)
                    .lineLimit(1)
                Spacer()
                Text("\(items.filter { $0.kind == .supply && !$0.isBought }.count) 待买")
                    .font(.system(size: 11))
                    .foregroundColor(PV.text3)
            }
            .padding(.horizontal, 4)

            VStack(spacing: 0) {
                ForEach(items) { item in
                    if item.id != items.first?.id {
                        Rectangle()
                            .fill(PV.line)
                            .frame(height: 0.7)
                            .padding(.leading, 46)
                    }
                    ItemRow(item: item,
                            side: side,
                            dateText: dateText(item),
                            selecting: selecting,
                            isSelected: selection.contains(item.id),
                            onTap: { tap(item) },
                            onToggle: { app.toggleBought(item) },
                            onEdit: { editing = EditorTarget(item: item) },
                            onDuplicate: { app.duplicate(item) },
                            onDelete: { confirm = .single(item) },
                            onSelect: { toggleSelection(item) })
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous).fill(PV.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(PV.line, lineWidth: 0.8)
            )
        }
    }

    private func dateText(_ item: Item) -> String {
        let date = app.doc.date(for: item)
        return Fmt.relative(date)
    }

    private func tap(_ item: Item) {
        if selecting {
            toggleSelection(item)
        } else {
            editing = EditorTarget(item: item)
        }
    }

    private func toggleSelection(_ item: Item) {
        if selection.contains(item.id) {
            selection.remove(item.id)
        } else {
            selection.insert(item.id)
        }
    }

    // MARK: 底部

    private var fab: some View {
        HStack {
            Spacer()
            Button {
                editing = EditorTarget(item: nil)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 56, height: 56)
                    .background(Circle().fill(PV.tint(side)))
                    .shadow(color: PV.tint(side).opacity(0.32), radius: 12, x: 0, y: 6)
            }
            .buttonStyle(.plain)
            .padding(.trailing, 18)
            .padding(.bottom, 8)
        }
    }

    private var batchBar: some View {
        HStack(spacing: 8) {
            Button {
                if selection.count == visible.count {
                    selection.removeAll()
                } else {
                    selection = Set(visible.map(\.id))
                }
            } label: {
                Text(selection.count == visible.count ? "取消全选" : "全选")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(PV.text)
                    .frame(maxWidth: .infinity)
                    .frame(height: 42)
                    .background(RoundedRectangle(cornerRadius: 12).fill(PV.card))
            }
            .buttonStyle(.plain)

            Button {
                app.setBought(selection, bought: true)
                selection.removeAll()
                selecting = false
            } label: {
                Text("标为已买")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 42)
                    .background(RoundedRectangle(cornerRadius: 12).fill(PV.ok))
            }
            .buttonStyle(.plain)
            .disabled(selection.isEmpty)
            .opacity(selection.isEmpty ? 0.5 : 1)

            Button {
                confirm = .batch(selection.count)
            } label: {
                Text("删除")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(PV.danger)
                    .frame(width: 66, height: 42)
                    .background(RoundedRectangle(cornerRadius: 12).fill(PV.dangerSoft))
            }
            .buttonStyle(.plain)
            .disabled(selection.isEmpty)
            .opacity(selection.isEmpty ? 0.5 : 1)
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .background(
            PV.bg.opacity(0.97)
                .overlay(alignment: .top) {
                    Rectangle().fill(PV.line).frame(height: 0.6)
                }
        )
    }
}

struct ItemGroup: Identifiable {
    let bucket: Bucket
    let items: [Item]
    var id: String { bucket.id }
}

// MARK: - 行

struct ItemRow: View {
    let item: Item
    let side: Side
    let dateText: String
    let selecting: Bool
    let isSelected: Bool
    let onTap: () -> Void
    let onToggle: () -> Void
    let onEdit: () -> Void
    let onDuplicate: () -> Void
    let onDelete: () -> Void
    let onSelect: () -> Void

    @EnvironmentObject private var app: AppModel

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            leading

            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundColor(item.isBought ? PV.text3 : PV.text)
                    .strikethrough(item.isBought, color: PV.text3)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 5) {
                    if side == .mom {
                        Text(phaseLabel)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundColor(PV.accent)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(RoundedRectangle(cornerRadius: 3.5).fill(PV.accentSoft))
                    }
                    Text(app.categoryName(item.categoryID))
                    Text("·")
                    Text(dateText)
                    if !item.note.isEmpty {
                        Text("·")
                        Text(item.note)
                            .lineLimit(1)
                    }
                }
                .font(.system(size: 11))
                .foregroundColor(PV.text3)
                .lineLimit(1)
            }

            Spacer(minLength: 4)

            if item.kind == .supply && !item.isBought {
                Text(item.quantityText)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(PV.text2)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(PV.card2))
                    .padding(.top, 1)
            }

        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .contentShape(Rectangle())
        .background(isSelected ? PV.tint(side).opacity(0.06) : Color.clear)
        .onTapGesture {
            if selecting { onSelect() } else { onTap() }
        }
        .contextMenu {
            if item.kind == .supply {
                Button {
                    onToggle()
                } label: {
                    Label(item.isBought ? "标为未买" : "标为已买",
                          systemImage: item.isBought ? "arrow.uturn.backward" : "checkmark.circle")
                }
            }
            Button {
                onEdit()
            } label: {
                Label("编辑", systemImage: "square.and.pencil")
            }
            Button {
                onDuplicate()
            } label: {
                Label("复制一条", systemImage: "doc.on.doc")
            }
            Button(role: .destructive) {
                onDelete()
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
    }

    private var phaseLabel: String {
        if item.offsetDays < 0 { return "产前" }
        if item.offsetDays <= 3 { return "待产" }
        return "产后"
    }

    @ViewBuilder
    private var leading: some View {
        if selecting {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 22))
                .foregroundColor(isSelected ? PV.tint(side) : PV.line2)
                .padding(.top, 1)
        } else if item.kind == .supply {
            Button(action: onToggle) {
                ZStack {
                    Circle()
                        .stroke(item.isBought ? PV.ok : PV.line2, lineWidth: 1.6)
                        .frame(width: 22, height: 22)
                    if item.isBought {
                        Circle().fill(PV.ok).frame(width: 22, height: 22)
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white)
                    }
                }
            }
            .buttonStyle(.plain)
            .padding(.top, 1)
        } else {
            ZStack {
                Circle().fill(PV.warnSoft).frame(width: 22, height: 22)
                Image(systemName: "lightbulb.fill")
                    .font(.system(size: 10))
                    .foregroundColor(PV.warn)
            }
            .padding(.top, 1)
        }
    }
}

// MARK: - 日期快设

struct DateSheet: View {
    let kind: DateSheetKind
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var date = Date()

    var body: some View {
        VStack(spacing: 0) {
            PVSheetHeader(title: kind == .due ? "设置预产期" : "宝宝生日",
                          subtitle: kind == .due ? "改日期不会影响已买状态" : "按月龄提示用",
                          onClose: { dismiss() })

            DatePicker("", selection: $date,
                       in: kind == .due ? Date().adding(days: -30) ... Date().adding(days: 300) : Date().adding(days: -800) ... Date(),
                       displayedComponents: .date)
                .datePickerStyle(.graphical)
                .environment(\.locale, Locale(identifier: "zh_CN"))
                .tint(PV.tint(kind == .due ? .mom : .baby))
                .padding(.horizontal, 12)

            VStack(spacing: 10) {
                PVButton(title: "保存", tint: PV.tint(kind == .due ? .mom : .baby)) {
                    if kind == .due {
                        app.setDueDate(date)
                    } else {
                        app.setBirthDate(date)
                    }
                    dismiss()
                }
                if kind == .birth {
                    Button("清除生日") {
                        app.setBirthDate(nil)
                        dismiss()
                    }
                    .font(.system(size: 13))
                    .foregroundColor(PV.text2)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
        .background(PV.bg.ignoresSafeArea())
        .presentationDetents([.height(520)])
        .onAppear {
            if kind == .due {
                date = app.dueDate ?? Date().adding(days: 90)
            } else {
                date = app.birthDate ?? app.dueDate ?? Date()
            }
        }
    }
}

// MARK: - 兼容

extension View {
    /// iOS 16 没有 scrollClipDisabled，直接原样返回
    func scrollClipDisabledIfAvailable() -> some View { self }
}
