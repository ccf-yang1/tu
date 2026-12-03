import SwiftUI

struct OverviewScreen: View {
    @Binding var tab: Int
    @EnvironmentObject private var app: AppModel

    private var today: Date { Date().startOfDay }

    private var overdue: [Item] {
        app.doc.items
            .filter { $0.kind == .supply && !$0.isBought }
            .filter { app.doc.date(for: $0).startOfDay < today }
            .sorted { app.doc.date(for: $0) < app.doc.date(for: $1) }
    }

    private var upcoming: [Item] {
        app.doc.items
            .filter { $0.kind == .supply && !$0.isBought }
            .filter {
                let d = app.doc.date(for: $0).startOfDay
                return d >= today && d <= today.adding(days: 7)
            }
            .sorted { app.doc.date(for: $0) < app.doc.date(for: $1) }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                header

                HStack(spacing: 12) {
                    sideCard(.mom)
                    sideCard(.baby)
                }

                if !overdue.isEmpty {
                    overdueCard
                }

                upcomingCard

                categoryCard(.mom)
                categoryCard(.baby)

                Color.clear.frame(height: 24)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
        .background(PV.bg.ignoresSafeArea())
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("概览")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundColor(PV.text)
                Text("还差多少、先买什么")
                    .font(.system(size: 11.5))
                    .foregroundColor(PV.text3)
            }
            Spacer()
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

    // MARK: 双进度

    private func sideCard(_ side: Side) -> some View {
        let total = app.doc.supplyCount(of: side)
        let bought = app.doc.boughtCount(of: side)
        let pending = app.doc.pendingCount(of: side)
        let ratio = app.progress(side)

        return Button {
            tab = side == .mom ? 0 : 1
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Circle().fill(PV.tint(side)).frame(width: 7, height: 7)
                    Text(side == .mom ? "妈妈" : "宝宝")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(PV.text2)
                    Spacer()
                    Text("\(Int((ratio * 100).rounded()))%")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(PV.tint(side))
                }

                ZStack {
                    ProgressRing(progress: ratio, size: 76, lineWidth: 7, tint: PV.tint(side))
                    VStack(spacing: 0) {
                        Text("\(bought)")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(PV.text)
                        Text("共 \(total)")
                            .font(.system(size: 9.5))
                            .foregroundColor(PV.text3)
                    }
                }
                .frame(maxWidth: .infinity)

                Text(pending == 0 ? "都买齐了" : "还差 \(pending) 件")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(pending == 0 ? PV.ok : PV.text2)
                    .frame(maxWidth: .infinity)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous).fill(PV.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(PV.line, lineWidth: 0.8)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: 逾期

    private var overdueCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundColor(PV.danger)
                Text("已经到时间还没买")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(PV.text)
                Spacer()
                Text("\(overdue.count) 件")
                    .font(.system(size: 11.5))
                    .foregroundColor(PV.danger)
            }

            VStack(spacing: 0) {
                let shown = Array(overdue.prefix(4))
                ForEach(shown) { item in
                    smallRow(item)
                    if item.id != shown.last?.id {
                        Rectangle().fill(PV.line).frame(height: 0.7).padding(.leading, 2)
                    }
                }
            }

            if overdue.count > 4 {
                Text("还有 \(overdue.count - 4) 件，去清单里看全部")
                    .font(.system(size: 11))
                    .foregroundColor(PV.text3)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(PV.dangerSoft.opacity(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(PV.danger.opacity(0.16), lineWidth: 1)
        )
    }

    // MARK: 未来 7 天

    private var upcomingCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Text("未来 7 天要买")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(PV.text)
                Spacer()
                Text("\(upcoming.count) 件")
                    .font(.system(size: 11.5))
                    .foregroundColor(PV.text3)
            }

            if upcoming.isEmpty {
                Text("这 7 天没有到期的物资，可以歇一歇。")
                    .font(.system(size: 12))
                    .foregroundColor(PV.text3)
                    .padding(.vertical, 6)
            } else {
                VStack(spacing: 0) {
                    let shown = Array(upcoming.prefix(5))
                    ForEach(shown) { item in
                        smallRow(item)
                        if item.id != shown.last?.id {
                            Rectangle().fill(PV.line).frame(height: 0.7).padding(.leading, 2)
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(PV.card))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(PV.line, lineWidth: 0.8))
    }

    private func smallRow(_ item: Item) -> some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 5)
                .fill(PV.tint(item.side))
                .frame(width: 3, height: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(PV.text)
                    .lineLimit(1)
                Text("\(app.categoryName(item.categoryID)) · \(item.quantityText)")
                    .font(.system(size: 10.5))
                    .foregroundColor(PV.text3)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Text(Fmt.relative(app.doc.date(for: item)))
                .font(.system(size: 11))
                .foregroundColor(PV.text3)
        }
        .padding(.vertical, 7)
    }

    // MARK: 分类完成度

    private func categoryCard(_ side: Side) -> some View {
        let cats = app.categories(side).compactMap { c -> (Category, Int, Int)? in
            let all = app.doc.items.filter { $0.categoryID == c.id && $0.kind == .supply }
            guard !all.isEmpty else { return nil }
            let bought = all.filter { $0.isBought }.count
            return (c, bought, all.count)
        }
        .filter { $0.1 < $0.2 }
        .sorted { ($0.2 - $0.1) > ($1.2 - $1.1) }

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Circle().fill(PV.tint(side)).frame(width: 6, height: 6)
                Text("\(side == .mom ? "妈妈" : "宝宝")分类完成度")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(PV.text)
                Spacer()
                Text("\(app.doc.boughtCount(of: side))/\(app.doc.supplyCount(of: side))")
                    .font(.system(size: 11))
                    .foregroundColor(PV.text3)
            }

            if cats.isEmpty {
                Text("这一类都买齐了")
                    .font(.system(size: 12))
                    .foregroundColor(PV.ok)
                    .padding(.vertical, 4)
            } else {
                let shown = Array(cats.prefix(6))
                ForEach(shown.indices, id: \.self) { index in
                    let (cat, bought, total) = shown[index]
                    HStack(spacing: 10) {
                        Image(systemName: cat.icon)
                            .font(.system(size: 11))
                            .foregroundColor(Color(hex: cat.tintHex))
                            .frame(width: 18)
                        Text(cat.name)
                            .font(.system(size: 12))
                            .foregroundColor(PV.text2)
                            .frame(width: 72, alignment: .leading)
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(PV.card2).frame(height: 6)
                                Capsule()
                                    .fill(Color(hex: cat.tintHex))
                                    .frame(width: max(4, geo.size.width * CGFloat(bought) / CGFloat(max(1, total))),
                                           height: 6)
                            }
                            .frame(height: 12)
                        }
                        .frame(height: 12)
                        Text("\(total - bought)")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(PV.text3)
                            .frame(width: 22, alignment: .trailing)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(PV.card))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(PV.line, lineWidth: 0.8))
    }
}
