import SwiftUI

// MARK: - 分组卡

struct ParamCard<Content: View>: View {
    let title: String
    var note: String? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(DS.text2)
                    .textCase(.uppercase)
                    .tracking(0.6)
                Spacer()
                if let note {
                    Text(note)
                        .font(.system(size: 10.5))
                        .foregroundStyle(DS.text3)
                }
            }
            .padding(.bottom, 10)

            VStack(spacing: 12) {
                content()
            }
        }
        .card(padding: 14)
    }
}

// MARK: - 一行：标签 + 右侧控件

struct ParamRow<Trailing: View>: View {
    let label: String
    var hint: String? = nil
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Text(label)
                    .font(.system(size: 13.5))
                    .foregroundStyle(DS.text)
                Spacer(minLength: 8)
                trailing()
            }
            if let hint {
                Text(hint)
                    .font(.system(size: 10.5))
                    .foregroundStyle(DS.text3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - 数值输入

struct NumericField: View {
    @Binding var value: Double
    var width: CGFloat = 86
    var suffix: String? = nil
    var decimals: Int = 0
    var range: ClosedRange<Double> = 0...1_000_000

    @State private var text: String = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 4) {
            TextField("", text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .font(.system(size: 14, weight: .medium, design: .monospaced))
                .foregroundStyle(DS.text)
                .focused($focused)
                .frame(width: width)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous).fill(DS.panel2)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(focused ? DS.accent.opacity(0.6) : DS.line, lineWidth: 1)
                )
                .onAppear { text = display(value) }
                .onChange(of: text) { t in
                    // 允许中途输入 "0." 这种不完整数字
                    guard let d = Double(t.replacingOccurrences(of: ",", with: "")) else { return }
                    value = min(range.upperBound, max(range.lowerBound, d))
                }
                .onChange(of: focused) { f in
                    if !f { text = display(value) }
                }
                .onChange(of: value) { v in
                    if !focused { text = display(v) }
                }

            if let suffix {
                Text(suffix)
                    .font(.system(size: 11.5))
                    .foregroundStyle(DS.text2)
            }
        }
    }

    private func display(_ v: Double) -> String {
        if decimals == 0 { return String(format: "%.0f", v) }
        return String(format: "%.\(decimals)f", v)
    }
}

// MARK: - 分段选择（TP/DP 这类小整数）

struct IntStepper: View {
    @Binding var value: Int
    var range: ClosedRange<Int> = 1...64
    var suffix: String? = nil

    var body: some View {
        HStack(spacing: 0) {
            stepButton("minus") { if value > range.lowerBound { value -= 1 } }
            Text("\(value)\(suffix ?? "")")
                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                .foregroundStyle(DS.text)
                .frame(minWidth: 46)
            stepButton("plus") { if value < range.upperBound { value += 1 } }
        }
        .padding(.vertical, 3)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(DS.panel2)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(DS.line, lineWidth: 1)
        )
    }

    private func stepButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(DS.text2)
                .frame(width: 32, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 选择器

struct MenuPicker<T: Hashable>: View {
    let options: [(T, String)]
    @Binding var selection: T

    private var currentLabel: String {
        options.first { $0.0 == selection }?.1 ?? "—"
    }

    var body: some View {
        Menu {
            ForEach(Array(options.enumerated()), id: \.offset) { _, item in
                Button {
                    selection = item.0
                } label: {
                    if item.0 == selection {
                        Label(item.1, systemImage: "checkmark")
                    } else {
                        Text(item.1)
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Text(currentLabel)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(DS.text)
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(DS.text3)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(DS.panel2)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(DS.line, lineWidth: 1)
            )
        }
    }
}

// MARK: - 滑块

struct SliderRow: View {
    let label: String
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    var step: Double = 0.01
    var display: (Double) -> String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label)
                    .font(.system(size: 13.5))
                    .foregroundStyle(DS.text)
                Spacer()
                Text(display(value))
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundStyle(DS.accent)
            }
            Slider(value: $value, in: range, step: step)
                .tint(DS.accent)
                .frame(height: 18)
        }
    }
}

// MARK: - 键盘收起

struct KeyboardDoneBar: ViewModifier {
    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") { UIApplication.shared.endEditing() }
                    .fontWeight(.medium)
            }
        }
    }
}

extension View {
    func keyboardDoneBar() -> some View { modifier(KeyboardDoneBar()) }
}
