import SwiftUI

/// 点「AI 取名」后先选时刻：现在（点开始那一秒），或自己指定一个时间。
/// 下面实时排出四柱与宜补，选错了当场能看出来。
struct AITimeChooserSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var kind: AIMomentKind = .now
    @State private var now = Date()
    @State private var custom = Date()
    @State private var ready = false

    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var picked: Date { kind.isNow ? now : custom }
    private var row: BaziRow { model.momentRow(at: picked) }
    /// 预置的 44 天排盘表里有没有这一格
    private var isBundled: Bool { model.row(at: picked) != nil }

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    modeRow
                    timeCard
                    previewCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 2)
                .padding(.bottom, 10)
            }

            footer
        }
        .background(DS.bg)
        .onAppear {
            guard !ready else { return }
            ready = true
            kind = model.aiMomentKind
            custom = BaziCalc.clampToSupported(model.aiFixedDate)
            now = Date()
        }
        .onReceive(tick) { date in
            if kind.isNow { now = date }
        }
    }

    // MARK: 头

    private var header: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                Text("用哪一刻取名")
                    .font(DS.serif(23, .bold))
                    .foregroundStyle(DS.ink)
                Text("八字随时辰变。可以取现在，也可以填一个确定的出生时间。")
                    .font(.system(size: 11.5))
                    .foregroundStyle(DS.ink2)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(DS.ink2)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(DS.card))
                    .overlay(Circle().stroke(DS.line, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 18)
        .padding(.top, 18)
        .padding(.bottom, 14)
    }

    // MARK: 现在 / 指定

    private var modeRow: some View {
        HStack(spacing: 9) {
            modeCard(.now, icon: "clock.arrow.circlepath", title: "现在", subtitle: "点开始那一秒")
            modeCard(.fixed, icon: "calendar", title: "指定时间", subtitle: "自己填年月日时")
        }
    }

    private func modeCard(_ target: AIMomentKind, icon: String, title: String, subtitle: String) -> some View {
        let on = kind == target
        return Button {
            UISelectionFeedbackGenerator().selectionChanged()
            withAnimation(.easeOut(duration: 0.16)) {
                kind = target
                if target.isNow { now = Date() }
            }
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    Image(systemName: icon)
                        .font(.system(size: 12, weight: .medium))
                    Text(title)
                        .font(.system(size: 13.5, weight: .semibold))
                    Spacer(minLength: 0)
                    if on {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12))
                    }
                }
                .foregroundStyle(on ? DS.accent : DS.ink2)

                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(on ? DS.accent.opacity(0.78) : DS.ink3)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(on ? DS.accentSoft : DS.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(on ? DS.accent.opacity(0.4) : DS.line, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: 时间

    private var timeCard: some View {
        Group {
            if kind.isNow {
                nowView
            } else {
                fixedView
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 17, style: .continuous).fill(DS.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 17, style: .continuous).stroke(DS.line, lineWidth: 1)
        )
    }

    private var nowView: some View {
        VStack(spacing: 7) {
            Text(dateLine(now))
                .font(.system(size: 11.5))
                .foregroundStyle(DS.ink2)
            Text(clockLine(now))
                .font(.system(size: 40, weight: .semibold, design: .rounded))
                .foregroundStyle(DS.ink)
                .monospacedDigit()
                .tracking(1.5)
            HStack(spacing: 5) {
                Image(systemName: "hand.tap")
                    .font(.system(size: 9.5))
                Text("按下「开始取名」时取那一秒，不用手动对时")
                    .font(.system(size: 10))
            }
            .foregroundStyle(DS.ink3)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 5)
    }

    private var fixedView: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text("日期")
                    .font(.system(size: 12.5))
                    .foregroundStyle(DS.ink2)
                    .frame(width: 34, alignment: .leading)
                DatePicker("", selection: $custom, in: BaziCalc.supportedStart...BaziCalc.supportedEnd,
                           displayedComponents: .date)
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .environment(\.locale, Locale(identifier: "zh_CN"))
                    .environment(\.timeZone, BaziCalc.cal.timeZone)
                    .tint(DS.accent)
                Spacer(minLength: 0)
            }
            .frame(height: 42)

            Divider().overlay(DS.line)

            HStack(spacing: 10) {
                Text("时间")
                    .font(.system(size: 12.5))
                    .foregroundStyle(DS.ink2)
                    .frame(width: 34, alignment: .leading)
                DatePicker("", selection: $custom, in: BaziCalc.supportedStart...BaziCalc.supportedEnd,
                           displayedComponents: .hourAndMinute)
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .environment(\.locale, Locale(identifier: "zh_CN"))
                    .environment(\.timeZone, BaziCalc.cal.timeZone)
                    .tint(DS.accent)
                Spacer(minLength: 0)
            }
            .frame(height: 42)

            Divider().overlay(DS.line)

            HStack(spacing: 6) {
                Text("范围")
                    .font(.system(size: 10))
                    .foregroundStyle(DS.ink3)
                Text("2019–2036 年（节气表覆盖）")
                    .font(.system(size: 10))
                    .foregroundStyle(DS.ink3)
                Spacer(minLength: 0)
                Text("\(row.week) · \(row.shichen)")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(DS.accent)
            }
            .padding(.top, 8)

            Text("所有时间都按北京时间（UTC+8）")
                .font(.system(size: 9.5))
                .foregroundStyle(DS.ink3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 3)
        }
    }

    // MARK: 排盘预览

    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Text("这一时刻的四柱")
                    .font(.system(size: 10.5))
                    .foregroundStyle(DS.ink2)
                Spacer(minLength: 0)
                if !isBundled {
                    SoftTag(text: "本机推算")
                }
                SoftTag(text: kind.isNow ? "现在" : "指定",
                        color: DS.accent, bg: DS.accentSoft)
            }

            Text(row.bazi)
                .font(DS.serif(20, .semibold))
                .foregroundStyle(DS.ink)
                .tracking(1.5)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            HStack(spacing: 6) {
                SoftTag(text: "日主 \(row.dayMaster) \(row.strength)")
                SoftTag(text: "宜补 \(row.direction)", color: DS.accent, bg: DS.accentSoft)
                Spacer(minLength: 0)
                Text("真太阳时 \(trueClock) · \(row.shichen)")
                    .font(.system(size: 10))
                    .foregroundStyle(DS.ink3)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0xFFFDF9), Color(hex: 0xFBF3E6)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color(hex: 0xEFE2D1), lineWidth: 1)
        )
    }

    // MARK: 底部

    private var footer: some View {
        VStack(spacing: 8) {
            Button {
                let moment = kind.isNow ? Date() : custom
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                model.pickAITime(moment, kind: kind)
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 14, weight: .semibold))
                    Text(kind.isNow ? "用这一刻取名" : "用这个时间取名")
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

            Text(kind.isNow
                 ? "按下后把那一秒的八字发出去；重新打开会沿用这次的选择"
                 : "按 \(shortMoment(custom)) 这一格排盘，同一时辰内的分钟不改变四柱")
                .font(.system(size: 9.5))
                .foregroundStyle(DS.ink3)
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .padding(.horizontal, 16)
        .padding(.top, 9)
        .padding(.bottom, 8)
        .background(
            DS.bg.opacity(0.98)
                .overlay(alignment: .top) { Divider().overlay(DS.line) }
        )
    }

    // MARK: 格式

    private var trueClock: String {
        let parts = row.trueTime.split(separator: " ")
        return parts.last.map(String.init) ?? row.trueTime
    }

    private func dateLine(_ date: Date) -> String {
        let c = BaziCalc.cal.dateComponents([.year, .month, .day, .weekday], from: date)
        let weekdays = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        let w = weekdays[max(0, min(6, (c.weekday ?? 1) - 1))]
        return "\(c.year ?? 0) 年 \(c.month ?? 1) 月 \(c.day ?? 1) 日 · \(w)"
    }

    private func clockLine(_ date: Date) -> String {
        let c = BaziCalc.cal.dateComponents([.hour, .minute, .second], from: date)
        return String(format: "%02d:%02d:%02d", c.hour ?? 0, c.minute ?? 0, c.second ?? 0)
    }

    private func shortMoment(_ date: Date) -> String {
        let c = BaziCalc.cal.dateComponents([.month, .day, .hour, .minute], from: date)
        return String(format: "%d 月 %d 日 %02d:%02d", c.month ?? 1, c.day ?? 1, c.hour ?? 0, c.minute ?? 0)
    }
}
