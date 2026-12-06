import SwiftUI

struct LibraryView: View {
    @EnvironmentObject private var model: AppModel
    @State private var sex = "全部"
    @State private var element = "全部"

    private var list: [NameEntry] {
        model.library(sex: sex, element: element, query: "")
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 12) {
                NavigationLink(value: Route.search("")) {
                    HStack(spacing: 7) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 14))
                            .foregroundStyle(DS.ink3)
                        Text("搜名字、拼音、出处或用意")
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

                sexSegment
                elementChips
                elementCatalog

                SectionLabel(
                    title: element == "全部" ? "全部名字" : element + "行名字",
                    trailing: "\(list.count) 个" + (element == "全部" ? " · 五行各 16" : "")
                )

                LazyVStack(spacing: 8) {
                    ForEach(list) { entry in
                        NavigationLink(value: Route.detail(entry)) {
                            NameRow(
                                entry: entry,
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
                        icon: "magnifyingglass",
                        title: "没有找到",
                        message: "换个五行看看，或者清空筛选。",
                        actionTitle: "清空筛选",
                        action: {
                            sex = "全部"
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
    }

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

    private var elementChips: some View {
        HStack(spacing: 6) {
            chip("全部", label: "全部五行", color: DS.accent)
            ForEach(ZemLogic.elementsOrder, id: \.self) { e in
                chip(e, label: "\(e) \(model.elementCount(e))", color: DS.elementColor(e))
            }
        }
    }

    private func chip(_ value: String, label: String, color: Color) -> some View {
        let active = element == value
        return Button {
            element = value
        } label: {
            Text(label)
                .font(.system(size: 10.5, weight: active ? .semibold : .regular))
                .foregroundStyle(active ? .white : color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity)
                .frame(height: 29)
                .background(
                    Capsule().fill(active ? color : DS.card)
                )
                .overlay(
                    Capsule().stroke(active ? color : DS.line2, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private var elementCatalog: some View {
        NavigationLink(value: Route.elementPick("金")) {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Text("按五行挑名字")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(DS.ink)
                    Spacer()
                    Text("每一行适合用什么字")
                        .font(.system(size: 10))
                        .foregroundStyle(DS.ink3)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(DS.ink3)
                }
                HStack(spacing: 6) {
                    ForEach(ZemLogic.elementsOrder, id: \.self) { e in
                        VStack(spacing: 3) {
                            Text(e)
                                .font(DS.serif(16, .bold))
                                .foregroundStyle(DS.elementColor(e))
                            Text(ElementPicks.samples[e] ?? "")
                                .font(.system(size: 8))
                                .foregroundStyle(DS.ink3)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color(hex: 0xFCFAF5))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(Color(hex: 0xF0E7D9), lineWidth: 1)
                        )
                    }
                }
            }
            .card(padding: 12)
        }
        .buttonStyle(.plain)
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
        model.library(sex: "全部", element: "全部", query: query)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14))
                        .foregroundStyle(DS.ink3)
                    TextField("名字、拼音、出处或用意", text: $query)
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
                            message: "名字库里只有 \(model.names.count) 个名字。试试搜单个字，比如「清」「宁」「玉」，或者按五行筛。",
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
