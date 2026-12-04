import SwiftUI

// MARK: - 折线图

/// 轻量折线图：x 轴按对数分布（输入长度/token 数跨度大），y 轴线性。
struct LineChart: View {
    let points: [(x: Double, y: Double)]
    var highlightX: Double? = nil
    var color: Color = DS.accent
    var height: CGFloat = 132
    var xLabel: (Double) -> String = { Fmt.tokens($0) }
    var yLabel: (Double) -> String = { Fmt.k($0) }

    private var yRange: (lo: Double, hi: Double) {
        let ys = points.map { $0.y }.filter { $0.isFinite }
        guard let mn = ys.min(), let mx = ys.max() else { return (0, 1) }
        if mx - mn < 1e-9 { return (mn * 0.9, mn * 1.1 + 1) }
        let pad = (mx - mn) * 0.12
        return (mn - pad, mx + pad)
    }

    private var xRange: (lo: Double, hi: Double) {
        let xs = points.map { $0.x }.filter { $0 > 0 }
        guard let mn = xs.min(), let mx = xs.max(), mx > mn else { return (1, 2) }
        return (log(mn), log(mx))
    }

    var body: some View {
        Canvas { ctx, size in
            guard points.count > 1 else { return }
            let padL: CGFloat = 6, padR: CGFloat = 6, padT: CGFloat = 12, padB: CGFloat = 20
            let w = size.width - padL - padR
            let h = size.height - padT - padB
            guard w > 10, h > 10 else { return }

            let (ylo, yhi) = yRange
            let (xlo, xhi) = xRange

            func px(_ x: Double) -> CGFloat {
                guard xhi > xlo else { return padL }
                let t = (log(max(x, 1e-9)) - xlo) / (xhi - xlo)
                return padL + w * CGFloat(min(1, max(0, t)))
            }
            func py(_ y: Double) -> CGFloat {
                guard yhi > ylo else { return padT + h / 2 }
                let t = (y - ylo) / (yhi - ylo)
                return padT + h * CGFloat(1 - min(1, max(0, t)))
            }

            // 网格
            for i in 0...2 {
                let y = padT + h * CGFloat(i) / 2
                var line = Path()
                line.move(to: CGPoint(x: padL, y: y))
                line.addLine(to: CGPoint(x: size.width - padR, y: y))
                ctx.stroke(line, with: .color(DS.line.opacity(0.55)),
                           style: StrokeStyle(lineWidth: 0.7, dash: [3, 4]))
            }

            // 曲线
            var path = Path()
            for (i, p) in points.enumerated() {
                let pt = CGPoint(x: px(p.x), y: py(p.y))
                if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
            }

            // 面积
            var area = path
            area.addLine(to: CGPoint(x: px(points[points.count - 1].x), y: padT + h))
            area.addLine(to: CGPoint(x: px(points[0].x), y: padT + h))
            area.closeSubpath()
            ctx.fill(area, with: .linearGradient(
                Gradient(colors: [color.opacity(0.26), color.opacity(0.0)]),
                startPoint: CGPoint(x: 0, y: padT),
                endPoint: CGPoint(x: 0, y: padT + h)
            ))

            ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 1.8, lineJoin: .round))

            // 当前点
            if let hx = highlightX, hx > 0 {
                let index = points.enumerated().min { a, b in
                    abs(a.element.x - hx) < abs(b.element.x - hx)
                }?.offset
                if let idx = index {
                    let p = points[idx]
                    let x = px(p.x), y = py(p.y)
                    var vline = Path()
                    vline.move(to: CGPoint(x: x, y: padT))
                    vline.addLine(to: CGPoint(x: x, y: padT + h))
                    ctx.stroke(vline, with: .color(DS.text3.opacity(0.6)),
                               style: StrokeStyle(lineWidth: 0.8, dash: [2, 3]))
                    ctx.fill(Path(ellipseIn: CGRect(x: x - 5.5, y: y - 5.5, width: 11, height: 11)),
                             with: .color(color.opacity(0.22)))
                    ctx.fill(Path(ellipseIn: CGRect(x: x - 3, y: y - 3, width: 6, height: 6)),
                             with: .color(.white))
                }
            }

            // 轴标注
            let maxY = points.map { $0.y }.max() ?? 0
            ctx.draw(
                Text(yLabel(maxY)).font(.system(size: 9)).foregroundColor(DS.text3),
                at: CGPoint(x: padL + 2, y: padT - 3), anchor: .bottomLeading
            )
            let firstX = points.first?.x ?? 0
            let lastX = points.last?.x ?? 0
            ctx.draw(
                Text(xLabel(firstX)).font(.system(size: 9)).foregroundColor(DS.text3),
                at: CGPoint(x: padL, y: size.height - 2), anchor: .bottomLeading
            )
            ctx.draw(
                Text(xLabel(lastX)).font(.system(size: 9)).foregroundColor(DS.text3),
                at: CGPoint(x: size.width - padR, y: size.height - 2), anchor: .bottomTrailing
            )
        }
        .frame(height: height)
    }
}

// MARK: - 堆叠条

struct StackedBar: View {
    struct Segment: Identifiable {
        let id = UUID()
        let label: String
        let value: Double
        let color: Color
    }

    let segments: [Segment]
    var height: CGFloat = 10

    private var total: Double {
        max(1e-9, segments.reduce(0) { $0 + max(0, $1.value) })
    }

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 2) {
                ForEach(segments) { seg in
                    let frac = max(0, seg.value) / total
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(seg.color)
                        .frame(width: max(2, (geo.size.width - CGFloat(segments.count - 1) * 2) * frac))
                }
            }
        }
        .frame(height: height)
    }
}

/// 带图例的堆叠条。
struct LegendBar: View {
    let segments: [StackedBar.Segment]
    var valueText: (Double) -> String = { Fmt.ms($0) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            StackedBar(segments: segments, height: 12)
            VStack(alignment: .leading, spacing: 6) {
                ForEach(segments) { seg in
                    HStack(spacing: 7) {
                        Circle().fill(seg.color).frame(width: 6, height: 6)
                        Text(seg.label)
                            .font(.system(size: 11.5))
                            .foregroundStyle(DS.text2)
                        Spacer()
                        Text(valueText(seg.value))
                            .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(DS.text)
                    }
                }
            }
        }
    }
}
