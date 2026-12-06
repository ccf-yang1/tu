import SwiftUI

struct LibraryView: View {
    @EnvironmentObject private var model: AppModel
    @State private var sex = "全部"
    @State private var cat = "全部"
    @State private var style = "全部"
    @State private var element = "全部"
    @State private var showSurname = false

    private var list: [NameEntry] {
        model.library(sex: sex, cat: cat, style: style, element: element)
    }

    private var filtering: Bool {
        sex != "全部" || cat != "全部" || style != "全部" || element != "全部"
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 10) {
                searchBar
                surnameBar
                sexSegment
                elementRow
                catRow
                styleRow

                SectionLabel(
                    title: filtering ? "筛选结果" : "全部名字",
                    trailing: filtering ? "\(list.count) 个 / 共 \(model.names.count)" : "\(list.count) 个"
                )
                .padding(.top, 2)

                LazyVStack(spacing: 8) {
                    ForEach(list) { entry in
                        NavigationLink(value: Route.detail(entry)) {
                            NameRow(
                                entry: entry,
                                surname: model.surname,
                                showSex: true,
                                favorite: model.isNameFavorite(entry.id),
                                onFav: { model.toggleName(entry.id) }
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                if list.isEmpty {
                    EmptyStateView(
                        icon: "line.3.horizontal.decrease.circle",
                        title: "这个组合没有名字",
                        message: "同时选了「\(cat)」「\(style)」「\(element)」，名字库里没有交集。少选一个条件试试。",
                        actionTitle: "清空筛选",
                        action: {
                            sex = "全部"
                            cat = "全部"
                            style = "全部"
                            element = "全部"
                        }
                    )
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
        .background(DS.bg)
        .navigationTitle("名字库")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                NavigationLink(value: Route.search("")) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 16))
                        .foregroundStyle(DS.ink2)
                }
            }
        }
        .sheet(isPresented: $showSurname) {
            SurnameSheet()
                .environmentObject(model)
        }
    }

    // MARK: 搜索

    private var searchBar: some View {
        NavigationLink(value: Route.search("")) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14))
                    .foregroundStyle(DS.ink3)
                Text("搜名字、拼音、出处、气质")
                    .font(.system(size: 13))
                    .foregroundStyle(DS.ink3)
                Spacer()
            }
            .padding(.horizontal, 12)
            .frame(height: 42)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(DS.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(DS.line, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: 姓氏

    private var surnameBar: some View {
        Button {
            showSurname = true
        } label: {
            HStack(spacing: 10) {
                Text("姓氏")
                    .font(.system(size: 10.5))
                    .foregroundStyle(DS.ink3)
                Text(model.surname)
                    .font(DS.serif(21, .bold))
                    .foregroundStyle(DS.ink)
                Text("改")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(DS.accent)
                    .padding(.horizontal, 6)
                    .frame(height: 18)
                    .background(Capsule().fill(DS.accentSoft))
                Spacer()
                Text("例：\(model.surname)\(list.first?.name ?? "其琛")")
                    .font(DS.serif(12.5))
                    .foregroundStyle(DS.ink3)
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(DS.ink3)
            }
            .padding(.horizontal, 12)
            .frame(height: 52)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous).fill(DS.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(DS.line, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: 性别

    private var sexSegment: some View {
        HStack(spacing: 0) {
            ForEach(["全部", "男", "女"], id: \.self) { item in
                Button {
                    sex = item
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    Text(item == "全部" ? "全部 \(model.names.count)" : "\(item) \(model.names.filter { $0.sex == item }.count)")
                        .font(.system(size: 12.5, weight: sex == item ? .semibold : .regular))
                        .foregroundStyle(sex == item ? DS.ink : DS.ink2)
                        .frame(maxWidth: .infinity)
                        .frame(height: 33)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(sex == item ? DS.card : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(sex == item ? DS.line2 : Color.clear, lineWidth: 0.5)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(hex: 0xF1E9DC))
        )
    }

    // MARK: 五行

    private var elementRow: some View {
        HStack(spacing: 5) {
            elementChip("全部", label: "五行", color: DS.ink)
            ForEach(ZemLogic.elementsOrder, id: \.self) { e in
                elementChip(e, label: "\(e) \(model.elementCount(e))", color: DS.elementColor(e))
            }
            NavigationLink(value: Route.elementPick(element == "全部" ? "金" : element)) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(DS.ink2)
                    .frame(width: 30, height: 29)
                    .background(Capsule().fill(DS.card))
                    .overlay(Capsule().stroke(DS.line2, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }

    private func elementChip(_ value: String, label: String, color: Color) -> some View {
        let active = element == value
        return Button {
            element = value
        } label: {
            Text(label)
                .font(.system(size: 10.5, weight: active ? .semibold : .regular))
                .foregroundStyle(active ? .white : color)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, 3)
                .frame(maxWidth: .infinity)
                .frame(height: 29)
                .background(Capsule().fill(active ? color : DS.card))
                .overlay(Capsule().stroke(active ? color : DS.line2, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    // MARK: 来源

    private var catRow: some View {
        HStack(spacing: 8) {
            chipLabel("来源")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    catChip("全部", count: model.names.count)
                    ForEach(ZemLogic.catOptions, id: \.self) { c in
                        catChip(c, count: model.catCount(c))
                    }
                }
                .padding(.vertical, 1)
            }
        }
    }

    private func catChip(_ value: String, count: Int) -> some View {
        let active = cat == value
        return Button {
            cat = value
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } label: {
            HStack(spacing: 3) {
                Text(value)
                Text("\(count)")
                    .font(.system(size: 9))
                    .opacity(0.65)
            }
            .font(.system(size: 11.5, weight: active ? .semibold : .regular))
            .foregroundStyle(active ? .white : DS.ink2)
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(Capsule().fill(active ? DS.accent : DS.card))
            .overlay(Capsule().stroke(active ? DS.accent : DS.line2, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    // MARK: 气质

    private var styleRow: some View {
        HStack(spacing: 8) {
            chipLabel("气质")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    styleChip("全部", count: model.names.count)
                    ForEach(ZemLogic.styleOptions, id: \.self) { s in
                        styleChip(s, count: model.styleCount(s))
                    }
                }
                .padding(.vertical, 1)
            }
        }
    }

    private func styleChip(_ value: String, count: Int) -> some View {
        let active = style == value
        return Button {
            style = value
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } label: {
            HStack(spacing: 3) {
                Text(value)
                Text("\(count)")
                    .font(.system(size: 9))
                    .opacity(0.65)
            }
            .font(.system(size: 11.5, weight: active ? .semibold : .regular))
            .foregroundStyle(active ? .white : DS.ink2)
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(Capsule().fill(active ? DS.ink : DS.card))
            .overlay(Capsule().stroke(active ? DS.ink : DS.line2, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func chipLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10.5))
            .foregroundStyle(DS.ink3)
            .frame(width: 26, alignment: .leading)
    }
}

// MARK: - 改姓氏

struct SurnameSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @FocusState private var focused: Bool

    private let common = ["杨", "王", "李", "张", "刘", "陈", "周", "吴", "徐", "孙",
                          "赵", "黄", "林", "何", "高", "马", "罗", "梁", "宋", "郑"]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("改姓氏")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(DS.ink)
                Spacer()
                Button("取消") { dismiss() }
                    .font(.system(size: 13))
                    .foregroundStyle(DS.ink3)
            }
            .padding(.top, 4)

            HStack(spacing: 8) {
                TextField("输入姓氏", text: $text)
                    .font(DS.serif(26, .semibold))
                    .foregroundStyle(DS.ink)
                    .focused($focused)
                    .submitLabel(.done)
                    .onSubmit { save() }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 14)
                    .frame(height: 58)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous).fill(DS.card)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(focused ? DS.accent.opacity(0.55) : DS.line, lineWidth: 1)
                    )
                if !text.isEmpty {
                    Button {
                        text = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(DS.ink3)
                    }
                    .buttonStyle(.plain)
                }
            }

            Text("单姓或复姓都行。名字库里都是双字名，会拼成「\(displayExample)」。")
                .font(.system(size: 11))
                .foregroundStyle(DS.ink3)
                .lineSpacing(3)

            Text("常见姓氏")
                .font(.system(size: 10.5))
                .foregroundStyle(DS.ink3)
                .padding(.top, 2)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 5), spacing: 7) {
                ForEach(common, id: \.self) { s in
                    Button {
                        text = s
                    } label: {
                        Text(s)
                            .font(DS.serif(16, .semibold))
                            .foregroundStyle(text == s ? .white : DS.ink)
                            .frame(maxWidth: .infinity)
                            .frame(height: 38)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(text == s ? DS.accent : DS.card)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(text == s ? DS.accent : DS.line, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer(minLength: 0)

            PrimaryButton(title: "用这个姓氏", icon: "checkmark") { save() }
                .padding(.bottom, 6)
        }
        .padding(.horizontal, 18)
        .padding(.top, 18)
        .background(DS.bg.ignoresSafeArea())
        .presentationDetents([.height(500)])
        .presentationDragIndicator(.visible)
        .onAppear {
            text = model.surname
            focused = true
        }
    }

    private var displayExample: String {
        let s = text.trimmingCharacters(in: .whitespaces)
        return (s.isEmpty ? "杨" : String(s.prefix(2))) + "其琛"
    }

    private func save() {
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !s.isEmpty {
            model.surname = String(s.prefix(2))
        }
        dismiss()
    }
}

// MARK: - 搜名字

struct SearchView: View {
    @EnvironmentObject private var model: AppModel
    @State private var query = ""
    @FocusState private var focused: Bool

    init(initialQuery: String = "") {
        _query = State(initialValue: initialQuery)
    }

    private var results: [NameEntry] {
        model.library(sex: "全部", cat: "全部", style: "全部", element: "全部", query: query)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14))
                        .foregroundStyle(DS.ink3)
                    TextField("名字、拼音、出处、气质", text: $query)
                        .font(.system(size: 13.5))
                        .focused($focused)
                        .submitLabel(.search)
                    if !query.isEmpty {
                        Button {
                            query = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 14))
                                .foregroundStyle(DS.ink3)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 11)
                .frame(height: 40)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous).fill(DS.card)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(focused ? DS.accent.opacity(0.55) : DS.line, lineWidth: 1)
                )

                Button("取消") {
                    focused = false
                }
                .font(.system(size: 13))
                .foregroundStyle(DS.ink2)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 8) {
                    if !query.isEmpty {
                        Text("\(results.count) 个结果")
                            .font(.system(size: 10.5))
                            .foregroundStyle(DS.ink3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 2)
                    }
                    ForEach(results) { entry in
                        NavigationLink(value: Route.detail(entry)) {
                            NameRow(
                                entry: entry,
                                surname: model.surname,
                                showSex: true,
                                favorite: model.isNameFavorite(entry.id),
                                onFav: { model.toggleName(entry.id) }
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    if results.isEmpty {
                        EmptyStateView(
                            icon: "magnifyingglass",
                            title: "没有找到「\(query)」",
                            message: "名字库里有 \(model.names.count) 个名字。试试搜单个字，比如「清」「宁」「玉」，或者搜出处「楚辞」「唐诗」、气质「清雅」。",
                            actionTitle: "清空搜索",
                            action: { query = "" }
                        )
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        .background(DS.bg)
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle("搜名字")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { focused = true }
    }
}

// MARK: - 按五行挑名字

enum ElementPicks {
    static let samples: [String: String] = [
        "金": "钧 铭 锦",
        "木": "松 柏 楠",
        "水": "沐 泽 清",
        "火": "昭 煜 晔",
        "土": "培 岚 岳"
    ]

    static let chars: [String: [(String, String)]] = [
        "金": [("钧", "权衡守正"), ("铭", "铭记初心"), ("锦", "前程似锦"), ("铄", "光明照人"),
               ("琛", "美玉为宝"), ("钰", "珍宝温润"), ("锡", "赐福安康"), ("鉴", "明察自省")],
        "木": [("松", "挺拔坚韧"), ("柏", "岁寒不凋"), ("楠", "沉静贵重"), ("栩", "生动自在"),
               ("芷", "芳洁清雅"), ("蘅", "香草幽远"), ("蓁", "生机繁茂"), ("桐", "清朗秀发")],
        "水": [("沐", "沐浴恩泽"), ("泽", "润泽他人"), ("清", "清亮通透"), ("涵", "涵养深厚"),
               ("溪", "溪声清越"), ("湘", "湘水清灵"), ("润", "温润如玉"), ("淮", "江淮安澜")],
        "火": [("昭", "昭昭明朗"), ("煜", "光而不耀"), ("晔", "明亮坦荡"), ("暄", "温暖和煦"),
               ("曜", "日曜川流"), ("焕", "焕然成章"), ("灼", "灼灼其华"), ("曦", "曦光初上")],
        "土": [("培", "培根固本"), ("岚", "山岚清远"), ("岳", "岳峙渊渟"), ("岑", "依山而静"),
               ("坤", "坤德厚载"), ("峻", "山峻川长"), ("垚", "三土为垚"), ("城", "城府深稳")]
    ]
}

struct ElementPickView: View {
    @EnvironmentObject private var model: AppModel
    @State private var element: String
    @State private var pickedChar: String?

    init(initial: String) {
        _element = State(initialValue: initial)
    }

    private var list: [NameEntry] {
        var all = model.names(in: element)
        if let c = pickedChar {
            all = all.filter { $0.name.contains(c) }
        }
        return all
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 12) {
                intro
                selector

                SectionLabel(title: element + " · 常用字", trailing: "\(model.elementCount(element)) 个名字 · 8 个代表字")
                charGrid
                Text(elementNote)
                    .font(.system(size: 10.5))
                    .foregroundStyle(DS.ink3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)

                SectionLabel(
                    title: element + "行名字",
                    trailing: pickedChar == nil ? "点开看释义" : "含「\(pickedChar!)」· \(list.count) 个",
                    action: pickedChar == nil ? nil : { pickedChar = nil }
                )

                LazyVStack(spacing: 8) {
                    ForEach(list) { entry in
                        NavigationLink(value: Route.detail(entry)) {
                            NameRow(
                                entry: entry,
                                surname: model.surname,
                                favorite: model.isNameFavorite(entry.id),
                                onFav: { model.toggleName(entry.id) }
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 26)
        }
        .background(DS.bg)
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle("按五行挑名字")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var intro: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "info.circle")
                .font(.system(size: 12))
                .foregroundStyle(DS.gold)
                .padding(.top, 1)
            Text("五行不是打分。先看这一盘缺什么，再看这一行常用的字，最后挑读音顺口的——字义和音感，比凑齐五行更重要。")
                .font(.system(size: 11))
                .foregroundStyle(Color(hex: 0x7A6242))
                .lineSpacing(3)
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color(hex: 0xFBF7EE))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Color(hex: 0xEFE4D2), lineWidth: 1)
        )
    }

    private var selector: some View {
        HStack(spacing: 6) {
            ForEach(ZemLogic.elementsOrder, id: \.self) { e in
                Button {
                    element = e
                    pickedChar = nil
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    Text(e)
                        .font(DS.serif(17, .bold))
                        .foregroundStyle(element == e ? .white : DS.ink2)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(element == e ? DS.accent : DS.card)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(element == e ? DS.accent : DS.line2, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var charGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
            ForEach(Array((ElementPicks.chars[element] ?? []).enumerated()), id: \.offset) { _, item in
                Button {
                    pickedChar = item.0
                } label: {
                    VStack(spacing: 3) {
                        Text(item.0)
                            .font(DS.serif(24, .bold))
                            .foregroundStyle(DS.ink)
                        Text(item.1)
                            .font(.system(size: 8.5))
                            .foregroundStyle(DS.ink3)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(pickedChar == item.0 ? DS.elementSoft(element) : DS.card)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .stroke(pickedChar == item.0 ? DS.elementColor(element) : DS.line, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var elementNote: String {
        switch element {
        case "金": return "带金字旁、或字义偏「坚、明、贵」的字，都归在金行。"
        case "木": return "带木字旁、草字头，或字义偏「生长、柔韧」的字，归在木行。"
        case "水": return "带三点水、雨字头，或字义偏「流动、包容」的字，归在水行。"
        case "火": return "带日字旁、火字旁，或字义偏「明亮、温暖」的字，归在火行。"
        default: return "带土字旁、山字旁，或字义偏「厚重、稳定」的字，归在土行。"
        }
    }
}
