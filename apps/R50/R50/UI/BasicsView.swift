import SwiftUI

/// Tab2 基础摄影知识
struct BasicsView: View {
    @EnvironmentObject private var store: Store
    @State private var cat = "全部"

    private var cats: [String] {
        ["全部"] + store.data.meta.basicCats
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    chipRow
                    ForEach(grouped(), id: \.0) { catName, articles in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(catName).font(.system(size: 13, weight: .bold)).foregroundColor(DS.txt)
                                Text("\(articles.count) 篇").font(.system(size: 10)).foregroundColor(DS.dim)
                                Spacer()
                                Text(catNote(catName)).font(.system(size: 9.5)).foregroundColor(DS.dim)
                            }
                            Card {
                                VStack(spacing: 0) {
                                    ForEach(articles) { a in
                                        NavigationLink(value: a.id) { articleRow(a) }
                                            .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 24)
            }
            .background(DS.bg.ignoresSafeArea())
            .navigationTitle("基础摄影知识")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: String.self) { ArticleView(articleID: $0) }
        }
    }

    private var chipRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(cats, id: \.self) { c in
                    Button { cat = c } label: {
                        Text(c)
                            .font(.system(size: 11, weight: cat == c ? .bold : .regular))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 9)
                                    .fill(cat == c ? DS.red.opacity(0.18) : DS.card2)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 9)
                                    .stroke(cat == c ? DS.red : DS.line, lineWidth: 1)
                            )
                            .foregroundColor(cat == c ? DS.redSoft : DS.sub)
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func grouped() -> [(String, [Article])] {
        let list = store.articles(cat: cat)
        var dict: [String: [Article]] = [:]
        for a in list { dict[a.cat, default: []].append(a) }
        var order = store.data.meta.basicCats.filter { dict[$0] != nil }
        for key in dict.keys where !order.contains(key) { order.append(key) }
        return order.map { ($0, dict[$0]!) }
    }

    private func catNote(_ c: String) -> String {
        switch c {
        case "构图": return "让人站对地方"
        case "用光": return "光是免费的化妆师"
        case "曝光": return "光圈快门怎么调"
        case "色彩": return "白平衡与格式"
        case "对焦抓拍": return "拍人最常用"
        default: return "每篇 2 分钟"
        }
    }

    private func articleRow(_ a: Article) -> some View {
        HStack(spacing: 10) {
            Text(a.icon)
                .font(.system(size: 15))
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 9).fill(DS.card2))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(DS.line, lineWidth: 1))
            VStack(alignment: .leading, spacing: 2) {
                Text(a.title).font(.system(size: 12.5, weight: .bold)).foregroundColor(DS.txt)
                Text(a.body.first ?? "")
                    .font(.system(size: 9.5)).foregroundColor(DS.sub)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold)).foregroundColor(DS.dim)
        }
        .padding(.horizontal, 2)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// 文章详情
struct ArticleView: View {
    @EnvironmentObject private var store: Store
    let articleID: String

    var body: some View {
        Group {
            if let a = store.data.basics.first(where: { $0.id == articleID }) {
                content(a)
            } else {
                Text("文章不存在").foregroundColor(DS.sub)
            }
        }
        .background(DS.bg.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
    }

    private func content(_ a: Article) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ViewfinderCard(
                    tag: "BASICS · \(a.cat)",
                    title: "\(a.icon) \(a.title)",
                    subtitle: "2 分钟读完，马上能用"
                )
                ForEach(Array(a.body.enumerated()), id: \.offset) { i, para in
                    Card {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("\(i + 1)")
                                .font(.system(size: 11, weight: .heavy))
                                .foregroundColor(DS.amber)
                            Text(para)
                                .font(.system(size: 12))
                                .foregroundColor(DS.txt)
                                .lineSpacing(5)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                if let groups = a.groups {
                    ForEach(groups) { g in
                        Card(title: g.title, dot: .green) {
                            VStack(alignment: .leading, spacing: 7) {
                                ForEach(Array(g.items.enumerated()), id: \.offset) { _, item in
                                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                                        Text("·")
                                            .font(.system(size: 12, weight: .heavy))
                                            .foregroundColor(DS.greenSoft)
                                        Text(item)
                                            .font(.system(size: 11.5))
                                            .foregroundColor(DS.txt)
                                            .lineSpacing(3)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }
                        }
                    }
                }
                if let table = a.table {
                    Card(title: "速查表", dot: .amber) {
                        VStack(spacing: 0) {
                            ForEach(Array(table.enumerated()), id: \.offset) { i, row in
                                ArticleTableRow(row: row)
                                if i < table.count - 1 {
                                    Rectangle().fill(DS.line.opacity(0.5)).frame(height: 0.7)
                                }
                            }
                        }
                    }
                }
                Card(title: "关键词", dot: .amber) {
                    FlowChips(tags: a.kw)
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 24)
        }
        .navigationTitle(a.cat)
    }
}


/// 速查表行：左项 / 右值 / 小注
struct ArticleTableRow: View {
    let row: ArticleRow

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(row.k)
                .font(.system(size: 11))
                .foregroundColor(DS.sub)
                .frame(width: 92, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.v)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(DS.amber)
                    .fixedSize(horizontal: false, vertical: true)
                if let n = row.n, !n.isEmpty {
                    Text(n)
                        .font(.system(size: 9.5))
                        .foregroundColor(DS.dim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 7)
    }
}
