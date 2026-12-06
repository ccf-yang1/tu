import SwiftUI

// MARK: - 选日期

struct DatePickerSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            sheetHeader(title: "选择出生日期", subtitle: "\(model.dayCount) 天 · 每格 10 分钟") {
                dismiss()
            }

            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 0) {
                    ForEach(model.dates, id: \.self) { date in
                        dateRow(date)
                        Divider().overlay(DS.line).padding(.leading, 16)
                    }
                }
                .padding(.bottom, 24)
            }
        }
        .background(DS.bg)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func dateRow(_ date: String) -> some View {
        let selected = date == model.selectedDate
        let row = model.rows(on: date).first
        return Button {
            model.selectedDate = date
            if let first = model.rows(on: date).first, model.selectedTime > (model.rows(on: date).last?.time ?? "23:50") {
                model.selectedTime = first.time
            }
            dismiss()
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(dayLabel(date))
                        .font(.system(size: 14.5, weight: selected ? .semibold : .regular))
                        .foregroundStyle(DS.ink)
                    Text(row?.week ?? "")
                        .font(.system(size: 10))
                        .foregroundStyle(DS.ink3)
                }
                .frame(width: 82, alignment: .leading)

                ElementTag(text: model.dayDirection(date), element: firstElement(model.dayDirection(date)))

                Spacer()

                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(DS.accent)
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 52)
            .background(selected ? DS.accentSoft : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func dayLabel(_ date: String) -> String {
        let p = date.split(separator: "-")
        guard p.count == 3 else { return date }
        let m = Int(p[1]) ?? 0
        let d = Int(p[2]) ?? 0
        return "\(m) 月 \(d) 日"
    }

    private func firstElement(_ direction: String) -> String {
        for ch in direction {
            let s = String(ch)
            if ZemLogic.elementsOrder.contains(s) { return s }
        }
        return "土"
    }
}

// MARK: - 选时辰

struct TimePickerSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var heat: [String: Int] = [:]
    @State private var maxHeat: Int = 1

    private let shichen = ["子时", "丑时", "寅时", "卯时", "辰时", "巳时",
                           "午时", "未时", "申时", "酉时", "戌时", "亥时"]
    private let ranges = ["23:00–00:59", "01:00–02:59", "03:00–04:59", "05:00–06:59",
                          "07:00–08:59", "09:00–10:59", "11:00–12:59", "13:00–14:59",
                          "15:00–16:59", "17:00–18:59", "19:00–20:59", "21:00–22:59"]
    private let minutes = ["00", "10", "20", "30", "40", "50"]

    var body: some View {
        VStack(spacing: 0) {
            sheetHeader(title: "选择出生时间", subtitle: currentText) {
                dismiss()
            }

            ScrollView(showsIndicators: false) {
                VStack(spacing: 10) {
                    ForEach(0..<12, id: \.self) { i in
                        hourBlock(i)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 6)
                .padding(.bottom, 46)
            }
        }
        .background(DS.bg)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear(perform: computeHeat)
    }

    private var currentText: String {
        guard let r = model.currentRow else { return model.selectedTime }
        return r.slot + " · " + r.shichen
    }

    private func computeHeat() {
        var out: [String: Int] = [:]
        var mx = 1
        for r in model.rows(on: model.selectedDate) {
            let n = model.matchCount(wanted: r.wanted, sex: "男")
                + model.matchCount(wanted: r.wanted, sex: "女")
            out[r.time] = n
            mx = max(mx, n)
        }
        heat = out
        maxHeat = mx
    }

    private func hourBlock(_ i: Int) -> some View {
        VStack(spacing: 5) {
            HStack(spacing: 6) {
                Text(shichen[i])
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(DS.ink)
                Text(ranges[i])
                    .font(.system(size: 9))
                    .foregroundStyle(DS.ink3)
                Spacer()
                if isCurrentBlock(i) {
                    Text("当前")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(DS.accent)
                        .padding(.horizontal, 5)
                        .frame(height: 15)
                        .background(Capsule().fill(DS.accentSoft))
                }
            }
            ForEach(0..<2, id: \.self) { half in
                HStack(spacing: 5) {
                    Text(String(format: "%02d", (23 + i * 2 + half) % 24))
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(DS.ink3)
                        .frame(width: 18, alignment: .trailing)
                    HStack(spacing: 4) {
                        ForEach(minutes, id: \.self) { m in
                            cell(i: i, half: half, minute: m)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(DS.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(DS.line, lineWidth: 1)
        )
    }

    private func isCurrentBlock(_ i: Int) -> Bool {
        guard let r = model.currentRow else { return false }
        return r.shichen == shichen[i]
    }

    private func cell(i: Int, half: Int, minute: String) -> some View {
        let hour = (23 + i * 2 + half) % 24
        let time = String(format: "%02d", hour) + ":" + minute
        let selected = time == model.selectedTime
        let value = heat[time] ?? 0
        let level = heatLevel(value)

        return Button {
            model.selectedTime = time
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            dismiss()
        } label: {
            Text(minute)
                .font(.system(size: 10, weight: selected ? .bold : .regular))
                .foregroundStyle(selected ? .white : (level >= 2 ? DS.ink : DS.ink2))
                .frame(maxWidth: .infinity)
                .frame(height: 29)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(selected ? DS.accent : heatColor(level))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(selected ? DS.accent : Color.clear, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private func heatLevel(_ value: Int) -> Int {
        if value <= 0 { return 0 }
        let ratio = Double(value) / Double(max(1, model.names.count))
        if ratio >= 0.55 { return 3 }
        if ratio >= 0.40 { return 2 }
        return 1
    }

    private func heatColor(_ level: Int) -> Color {
        switch level {
        case 3: return Color(hex: 0xD9A186)
        case 2: return Color(hex: 0xEBC7B3)
        case 1: return Color(hex: 0xF8EDE4)
        default: return Color(hex: 0xFBF8F2)
        }
    }
}

// MARK: - 共用表头

struct sheetHeader: View {
    let title: String
    var subtitle: String? = nil
    var onClose: () -> Void

    var body: some View {
        HStack(alignment: .center) {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DS.ink2)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(DS.card))
            }
            .buttonStyle(.plain)

            VStack(spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(DS.ink)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 10.5))
                        .foregroundStyle(DS.ink3)
                }
            }
            .frame(maxWidth: .infinity)

            Color.clear.frame(width: 32, height: 32)
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }
}
