import SwiftUI

struct PulseBookView: View {
    @EnvironmentObject private var model: AppModel

    @State private var query = ""
    @State private var selectedGroup: String?
    @State private var selectedTags: Set<String> = []
    @State private var onlyFavorites = false
    @State private var showAllTags = false

    private var engine: SearchEngine? { model.engine }

    /// 高频入口，避免一上来铺 34 个标签。
    private let quickTags = ["感冒", "咳嗽", "发热", "咽痛", "头痛", "头晕",
                             "乏力", "怕冷", "心悸", "胸闷", "失眠", "胃胀",
                             "腹泻", "便秘", "痛经", "焦虑"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                header
                searchField
                groupChips

                if !onlyFavorites && query.isEmpty {
                    quickTagSection
                }

                if !selectedTags.isEmpty {
                    selectedTagBar
                }

                content
            }
            .padding(.horizontal, DS.pad)
            .padding(.bottom, 24)
        }
        .background(DS.paper)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(for: Pulse.self) { pulse in
            PulseDetailView(pulse: pulse)
        }
        .sheet(isPresented: $showAllTags) {
            TagPickerSheet(groups: model.data?.meta.tagGroups ?? [],
                           selected: selectedTags) { tag in
                toggle(tag)
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    // MARK: 顶部

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text(onlyFavorites ? "我的收藏" : "脉象大全")
                    .font(.serifTitle(26))
                    .foregroundStyle(DS.ink)
                Text(onlyFavorites ? "只显示加过书签的脉" : "28 脉 · 点进去看主病与调养")
                    .font(.system(size: 11))
                    .foregroundStyle(DS.ink3)
            }
            Spacer()
            Button {
                onlyFavorites.toggle()
                if onlyFavorites { query = ""; selectedTags = []; selectedGroup = nil }
            } label: {
                Image(systemName: onlyFavorites ? "bookmark.fill" : "bookmark")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(onlyFavorites ? DS.cinnabar : DS.ink2)
                    .padding(6)
            }
        }
        .padding(.top, 8)
    }

    private var searchField: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(DS.ink3)
            TextField("搜脉名、病名或症状，如「感冒」", text: $query)
                .font(.system(size: 12))
                .foregroundStyle(DS.ink)
                .submitLabel(.search)
                .autocorrectionDisabled()
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(DS.ink3.opacity(0.7))
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(DS.card)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(DS.line, lineWidth: 1)
        )
    }

    private var groupChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                TagChip(text: "全部", selected: selectedGroup == nil) {
                    selectedGroup = nil
                }
                ForEach(model.data?.groups ?? []) { group in
                    TagChip(text: group.name, selected: selectedGroup == group.id) {
                        selectedGroup = (selectedGroup == group.id) ? nil : group.id
                    }
                }
            }
            .padding(.vertical, 1)
        }
    }

    private var quickTagSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("常见病 · 按标签找")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DS.ink)
                Text("口语也能搜")
                    .font(.system(size: 9.5))
                    .foregroundStyle(DS.ink3)
                Spacer()
                Button {
                    showAllTags = true
                } label: {
                    Text("全部 34 个 ›")
                        .font(.system(size: 9.5))
                        .foregroundStyle(DS.cinnabar)
                }
            }

            FlowLayout(spacing: 7, lineSpacing: 7) {
                ForEach(quickTagList, id: \.self) { tag in
                    TagChip(text: display(tag), selected: selectedTags.contains(tag)) {
                        toggle(tag)
                    }
                }
            }
        }
        .padding(.top, 2)
    }

    private var quickTagList: [String] {
        if let all = model.engine?.commonTagList, !all.isEmpty {
            return quickTags.filter { all.contains($0) }
        }
        return quickTags
    }

    private var selectedTagBar: some View {
        HStack(spacing: 7) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(selectedTags).sorted(), id: \.self) { tag in
                        TagChip(text: display(tag), selected: true, showsClose: true) {
                            toggle(tag)
                        }
                    }
                }
            }
            Button("清除") {
                selectedTags.removeAll()
            }
            .font(.system(size: 10))
            .foregroundStyle(DS.cinnabar)
        }
    }

    // MARK: 内容

    @ViewBuilder
    private var content: some View {
        if onlyFavorites {
            favoritesContent
        } else if !query.trimmingCharacters(in: .whitespaces).isEmpty {
            searchContent
        } else {
            browseContent
        }
    }

    private var searchContent: some View {
        let hits = engine?.search(query, limit: 6) ?? []
        return VStack(alignment: .leading, spacing: 8) {
            if hits.isEmpty {
                emptySearch
            } else {
                HStack {
                    Text("\(hits.count) 条相关脉象")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(DS.ink)
                    Spacer()
                    Text("按匹配度排序").font(.system(size: 9.5)).foregroundStyle(DS.ink3)
                }
                .padding(.top, 2)

                ForEach(hits) { hit in
                    NavigationLink(value: hit.pulse) {
                        PulseRow(hit: hit, showReason: true, favorite: model.isFavorite(hit.pulse))
                    }
                    .buttonStyle(.plain)
                }

                NoteBox(text: "结果只是「可能相关」，最多显示 6 条。真正的判断要结合症状、舌象与面诊。")
                    .padding(.top, 2)
            }
        }
    }

    private var browseContent: some View {
        let hits = engine?.filter(group: selectedGroup, tags: selectedTags) ?? []
        return VStack(alignment: .leading, spacing: 8) {
            if !selectedTags.isEmpty || selectedGroup != nil {
                HStack {
                    Text(resultTitle(hits.count))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(DS.ink)
                    Spacer()
                    Text("按相关度排序").font(.system(size: 9.5)).foregroundStyle(DS.ink3)
                }
                .padding(.top, 2)
            }

            if hits.isEmpty {
                emptyFilter
            } else if selectedTags.isEmpty && selectedGroup == nil {
                groupedList(hits)
            } else {
                ForEach(hits) { hit in
                    NavigationLink(value: hit.pulse) {
                        PulseRow(hit: hit, showReason: true, favorite: model.isFavorite(hit.pulse))
                    }
                    .buttonStyle(.plain)
                }
                if !selectedTags.isEmpty {
                    NoteBox(text: "标签是叠加关系：再点一个，范围更小；点上面的 × 可以取消。")
                        .padding(.top, 2)
                }
            }
        }
    }

    private func groupedList(_ hits: [SearchHit]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(model.data?.groups ?? []) { group in
                let rows = hits.filter { $0.pulse.group == group.id }
                if !rows.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(group.name.uppercased())
                                .font(.system(size: 11, weight: .semibold))
                                .tracking(2)
                                .foregroundStyle(DS.ink)
                            Text(group.desc)
                                .font(.system(size: 9))
                                .foregroundStyle(DS.ink3)
                            Spacer()
                            Text("\(rows.count) 脉")
                                .font(.system(size: 9))
                                .foregroundStyle(DS.ink3)
                        }
                        .padding(.horizontal, 2)

                        ForEach(rows) { hit in
                            NavigationLink(value: hit.pulse) {
                                PulseRow(hit: hit, favorite: model.isFavorite(hit.pulse))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.top, 4)
                }
            }
        }
    }

    private var favoritesContent: some View {
        let favorites = (engine?.filter(group: nil, tags: []) ?? [])
            .filter { model.favorites.contains($0.pulse.id) }
        return VStack(alignment: .leading, spacing: 8) {
            if favorites.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "bookmark")
                        .font(.system(size: 26, weight: .light))
                        .foregroundStyle(DS.ink3)
                    Text("还没有收藏")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(DS.ink)
                    Text("在脉象详情页点右上角书签，就会出现在这里。")
                        .font(.system(size: 10.5))
                        .foregroundStyle(DS.ink3)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 46)
            } else {
                ForEach(favorites) { hit in
                    NavigationLink(value: hit.pulse) {
                        PulseRow(hit: hit, favorite: true)
                    }
                    .buttonStyle(.plain)
                }
                Text("收藏只存在本机，卸载 App 会一起清空。")
                    .font(.system(size: 9))
                    .foregroundStyle(DS.ink3)
                    .padding(.top, 2)
            }
        }
    }

    // MARK: 空态

    private var emptySearch: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 24, weight: .light))
                    .foregroundStyle(DS.ink3)
                Text("没有找到「\(query)」对应的脉象")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DS.ink)
                    .multilineTextAlignment(.center)
                Text("试试更口语的词，或直接点一个常见病。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(DS.ink3)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 26)

            Text("换这些词试试").font(.system(size: 11, weight: .semibold)).foregroundStyle(DS.ink)
            FlowLayout(spacing: 7, lineSpacing: 7) {
                ForEach(["普通感冒", "拉肚子", "睡不着", "头晕", "乏力", "心慌", "怕冷"], id: \.self) { word in
                    TagChip(text: word) { query = word }
                }
            }
            Text("「普通感冒」按「感冒」搜，「拉肚子」按「腹泻」搜，「睡不着」按「失眠」搜。")
                .font(.system(size: 9))
                .foregroundStyle(DS.ink3)
        }
    }

    private var emptyFilter: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(spacing: 8) {
                Image(systemName: "line.3.horizontal.decrease.circle")
                    .font(.system(size: 24, weight: .light))
                    .foregroundStyle(DS.ink3)
                Text("没有同时符合的脉象")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DS.ink)
                Text("标签叠得太多，去掉一个再试。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(DS.ink3)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 24)

            if let first = selectedTags.sorted().first {
                Button {
                    toggle(first)
                } label: {
                    Text("先去掉「\(display(first))」")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(DS.cinnabar)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(DS.card)
                        .clipShape(RoundedRectangle(cornerRadius: DS.radiusM, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: DS.radiusM, style: .continuous)
                                .stroke(DS.line, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: 工具

    private func toggle(_ tag: String) {
        if selectedTags.contains(tag) {
            selectedTags.remove(tag)
        } else {
            selectedTags.insert(tag)
        }
    }

    /// 标签数据里是「心悸」，界面上更常说「心慌」。
    private func display(_ tag: String) -> String {
        tag == "心悸" ? "心慌" : tag
    }

    private func resultTitle(_ count: Int) -> String {
        var parts: [String] = []
        if let group = selectedGroup, let name = model.data?.groups.first(where: { $0.id == group })?.name {
            parts.append(name)
        }
        parts.append(contentsOf: selectedTags.sorted().map(display))
        return parts.joined(separator: " + ") + " · \(count) 条脉象"
    }
}

// MARK: - 全部病症标签

private struct TagPickerSheet: View {
    let groups: [TagGroup]
    let selected: Set<String>
    let onToggle: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("点选病名或症状，可以叠加。标签越少，结果越宽。")
                        .font(.system(size: 10.5))
                        .foregroundStyle(DS.ink3)

                    ForEach(groups) { group in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(group.name)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(DS.ink)
                                Text(group.desc)
                                    .font(.system(size: 9))
                                    .foregroundStyle(DS.ink3)
                            }
                            FlowLayout(spacing: 7, lineSpacing: 7) {
                                ForEach(group.tags, id: \.self) { tag in
                                    TagChip(text: tag == "心悸" ? "心慌" : tag,
                                            selected: selected.contains(tag)) {
                                        onToggle(tag)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(18)
            }
            .background(DS.paper)
            .navigationTitle("常见病标签")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .foregroundStyle(DS.cinnabar)
                }
            }
        }
    }
}
