import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showDate = false
    @State private var showTime = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                dueCard
                pickerCard
                previewRow
                resultButton
                aiButton
                candidatesPreview
                Text("五行与强弱按明面八字粗判，不是喜用神结论。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(DS.ink3)
                    .padding(.top, 2)
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 28)
        }
        .background(DS.bg)
        .navigationTitle("择名")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                NavigationLink(value: Route.settings) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 16, weight: .regular))
                        .foregroundStyle(DS.ink2)
                }
            }
        }
        .sheet(isPresented: $showDate) {
            DatePickerSheet()
                .environmentObject(model)
        }
        .sheet(isPresented: $showTime) {
            TimePickerSheet()
                .environmentObject(model)
        }
        .fullScreenCover(isPresented: $model.showAIFlow) {
            if let row = model.aiRow {
                AIFlowView(row: row, tap: model.aiTap ?? Date(), kind: model.aiMomentKind)
                    .environmentObject(model)
            }
        }
        .sheet(isPresented: $model.showAITimeSheet, onDismiss: {
            model.commitAITimePick()
        }) {
            AITimeChooserSheet()
                .environmentObject(model)
                .presentationDetents([.height(600), .large])
                .presentationDragIndicator(.visible)
        }
        .fullScreenCover(item: $model.aiSheet) { result in
            AIFavoriteView(result: result)
                .environmentObject(model)
        }
        .onAppear {
            if Probe.target == "time" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    showTime = true
                }
            }
        }
    }

    // MARK: 预产期

    private var dueCard: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0xFDF3E4), Color(hex: 0xF8E9D6)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(Color(hex: 0xEFE2D1), lineWidth: 1)
                )

            Text("择")
                .font(DS.serif(118, .bold))
                .foregroundStyle(DS.accent.opacity(0.06))
                .offset(x: 250, y: 20)

            VStack(alignment: .leading, spacing: 8) {
                Text("宝宝预产期")
                    .font(.system(size: 11))
                    .foregroundStyle(DS.ink2)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(dueYear).font(DS.serif(20, .semibold)).foregroundStyle(DS.ink)
                    Text("年").font(DS.serif(17, .semibold)).foregroundStyle(DS.ink)
                    Text(dueMonth).font(DS.serif(30, .bold)).foregroundStyle(DS.ink)
                    Text("月").font(DS.serif(17, .semibold)).foregroundStyle(DS.ink)
                    Text(dueDay).font(DS.serif(30, .bold)).foregroundStyle(DS.ink)
                    Text("日").font(DS.serif(17, .semibold)).foregroundStyle(DS.ink)
                    Text("周一")
                        .font(.system(size: 11))
                        .foregroundStyle(DS.ink2)
                        .padding(.leading, 2)
                }
                HStack(spacing: 5) {
                    Text(dueHint)
                        .font(.system(size: 11.5))
                        .foregroundStyle(DS.accent)
                    Text("· 可查 \(model.rangeText) 共 \(model.dayCount) 天")
                        .font(.system(size: 11.5))
                        .foregroundStyle(DS.ink3)
                }
            }
            .padding(16)
        }
        .frame(height: 118)
        .clipped()
    }

    private var dueYear: String { "2027" }
    private var dueMonth: String { "3" }
    private var dueDay: String { "1" }

    private var dueHint: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.timeZone = TimeZone(identifier: "Asia/Shanghai")
        guard let due = f.date(from: "2027-03-01") else { return "" }
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: Date()), to: due).day ?? 0
        if days >= 0 { return "距预产期还有 \(days) 天" }
        return "已过预产期 \(-days) 天"
    }

    // MARK: 日期 / 时间

    private var pickerCard: some View {
        VStack(spacing: 0) {
            Button {
                showDate = true
            } label: {
                HStack(spacing: 11) {
                    iconBox("calendar")
                    VStack(alignment: .leading, spacing: 3) {
                        Text("出生日期")
                            .font(.system(size: 10.5))
                            .foregroundStyle(DS.ink3)
                        Text(model.selectedDate + " · " + (model.currentRow?.week ?? ""))
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(DS.ink)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(DS.ink3)
                }
                .padding(.horizontal, 14)
                .frame(height: 58)
            }
            .buttonStyle(.plain)

            Divider().overlay(DS.line).padding(.leading, 56)

            Button {
                showTime = true
            } label: {
                HStack(spacing: 11) {
                    iconBox("clock")
                    VStack(alignment: .leading, spacing: 3) {
                        Text("出生时间（北京时间，10 分钟一格）")
                            .font(.system(size: 10.5))
                            .foregroundStyle(DS.ink3)
                        Text(model.currentRow?.slot ?? model.selectedTime)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(DS.ink)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(DS.ink3)
                }
                .padding(.horizontal, 14)
                .frame(height: 58)
            }
            .buttonStyle(.plain)
        }
        .background(
            RoundedRectangle(cornerRadius: 17, style: .continuous).fill(DS.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 17, style: .continuous).stroke(DS.line, lineWidth: 1)
        )
    }

    private func iconBox(_ name: String) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color(hex: 0xFBF1E6))
                .frame(width: 30, height: 30)
            Image(systemName: name)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(DS.accent)
        }
    }

    // MARK: 三联预览

    private var previewRow: some View {
        HStack(spacing: 8) {
            previewCell(label: "上海真太阳时", value: trueTimeText, tint: DS.ink)
            previewCell(label: "日主", value: dayMasterText, tint: DS.ink)
            previewCell(label: "宜补", value: model.currentRow?.direction ?? "—", tint: DS.accent)
        }
    }

    private var trueTimeText: String {
        guard let t = model.currentRow?.trueTime else { return "—" }
        let parts = t.split(separator: " ")
        return (parts.last.map(String.init) ?? t) + " " + (model.currentRow?.shichen ?? "")
    }

    private var dayMasterText: String {
        guard let r = model.currentRow else { return "—" }
        return r.dayMaster + " " + r.strength
    }

    private func previewCell(label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.system(size: 9.5))
                .foregroundStyle(DS.ink3)
            Text(value)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous).fill(DS.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(DS.line, lineWidth: 1)
        )
    }

    // MARK: 主按钮

    @ViewBuilder
    private var resultButton: some View {
        if let row = model.currentRow {
            NavigationLink(value: Route.result(row)) {
                HStack(spacing: 7) {
                    Text("查看这一刻的排盘")
                        .font(.system(size: 15, weight: .semibold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(DS.accent)
                )
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: AI 取名

    private var aiButton: some View {
        Button {
            model.presentAITimeChooser()
        } label: {
            HStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(DS.accentSoft)
                        .frame(width: 36, height: 36)
                    Image(systemName: "sparkles")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(DS.accent)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("AI 取名")
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(DS.ink)
                    Text(model.aiConfig.isReady
                         ? "选「现在」或指定时刻，再挑 \(model.aiConfig.count) 个"
                         : "先填一个 API Token，就能用大模型取名")
                        .font(.system(size: 10.5))
                        .foregroundStyle(DS.ink2)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(DS.ink3)
            }
            .padding(.horizontal, 13)
            .frame(height: 62)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous).fill(DS.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(DS.accent.opacity(0.22), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: 候选预览

    private var candidatesPreview: some View {
        VStack(spacing: 8) {
            SectionLabel(
                title: "这一刻的男名候选",
                trailing: "\(model.candidateTotal(sex: "男")) 个",
                action: { model.tab = 1 }
            )
            ForEach(Array(model.candidates(sex: "男").prefix(2))) { entry in
                NavigationLink(value: Route.detail(entry)) {
                    previewNameRow(entry)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func previewNameRow(_ entry: NameEntry) -> some View {
        HStack(spacing: 8) {
            Text(entry.full(model.surname))
                .font(DS.serif(20, .semibold))
                .foregroundStyle(DS.ink)
            Text(entry.py)
                .font(.system(size: 10.5))
                .foregroundStyle(DS.ink3)
            ElementTag(text: entry.elementLabel, element: entry.main)
            Spacer()
            Image(systemName: "heart")
                .font(.system(size: 15))
                .foregroundStyle(DS.ink3)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 17, style: .continuous).fill(DS.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 17, style: .continuous).stroke(DS.line, lineWidth: 1)
        )
    }
}
