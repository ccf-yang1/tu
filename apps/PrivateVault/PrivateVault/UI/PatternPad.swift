import SwiftUI
import UIKit

/// 3×3 图案输入。手指拖动连线，松手即提交。
struct PatternPad: View {
    @Binding var points: [Int]
    var errorFlash: Bool = false
    var onComplete: ([Int]) -> Void

    @State private var finger: CGPoint? = nil
    @State private var pulse = false

    private let hitRadiusRatio: CGFloat = 0.115

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let cell = side / 3

            ZStack {
                lines(cell: cell)
                dots(cell: cell)
            }
            .frame(width: side, height: side)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        finger = v.location
                        if let idx = hit(v.location, cell: cell), !points.contains(idx) {
                            points.append(idx)
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        }
                    }
                    .onEnded { _ in finish() }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    // MARK: 几何

    private func center(_ index: Int, cell: CGFloat) -> CGPoint {
        let col = CGFloat(index % 3)
        let row = CGFloat(index / 3)
        return CGPoint(x: cell * (col + 0.5), y: cell * (row + 0.5))
    }

    private func hit(_ p: CGPoint, cell: CGFloat) -> Int? {
        let r = cell * hitRadiusRatio * 1.7
        var best: (Int, CGFloat)?
        for i in 0..<9 {
            let c = center(i, cell: cell)
            let d = hypot(p.x - c.x, p.y - c.y)
            if d < r, best == nil || d < best!.1 { best = (i, d) }
        }
        return best?.0
    }

    // MARK: 绘制

    private func lines(cell: CGFloat) -> some View {
        Path { path in
            guard !points.isEmpty else { return }
            var pts = points.map { center($0, cell: cell) }
            if let f = finger { pts.append(f) }
            guard let first = pts.first else { return }
            path.move(to: first)
            for p in pts.dropFirst() { path.addLine(to: p) }
        }
        .stroke(errorFlash ? PV.red : PV.gold,
                style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
        .shadow(color: (errorFlash ? PV.red : PV.gold).opacity(0.45), radius: 5)
    }

    private func dots(cell: CGFloat) -> some View {
        ForEach(0..<9, id: \.self) { i in
            let selected = points.contains(i)
            ZStack {
                Circle()
                    .fill(selected ? (errorFlash ? PV.red : PV.gold) : PV.s2)
                    .frame(width: cell * 0.30, height: cell * 0.30)
                    .overlay(
                        Circle().stroke(selected ? Color.clear : PV.line2, lineWidth: 1)
                    )
                if selected {
                    Circle()
                        .fill(PV.bg.opacity(0.9))
                        .frame(width: cell * 0.10, height: cell * 0.10)
                }
            }
            .frame(width: cell * 0.44, height: cell * 0.44)
            .position(center(i, cell: cell))
        }
    }

    private func finish() {
        finger = nil
        let result = points
        if result.count >= PatternCode.minPoints {
            points = []
            onComplete(result)
        } else if !result.isEmpty {
            withAnimation(.easeOut(duration: 0.15)) { points = [] }
        }
    }
}

// MARK: - 预览用（设置页里复用）
struct PatternSetupPad: View {
    @Binding var points: [Int]
    var onCommit: ([Int]) -> Void

    var body: some View {
        PatternPad(points: $points) { pts in
            onCommit(pts)
        }
    }
}
