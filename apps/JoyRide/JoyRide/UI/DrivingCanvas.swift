import SwiftUI

/// 俯视场景绘制：草地、道路、车道虚线、路旁景物、玩家车与障碍。
/// 纯 Canvas 绘制，无贴图。sceneOffset 用于把场景整体向下滚动。
struct DrivingCanvas: View {
    let snapshot: GameSnapshot
    let time: Double

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let theme = snapshot.theme

            // 1. 地面
            context.fill(Path(CGRect(x: 0, y: 0, width: w, height: h)),
                         with: .color(DS.color(theme.groundRGB)))

            // 2. 道路（略带透视：上方窄、下方宽）
            let roadTopHalf = w * 0.29
            let roadBottomHalf = w * 0.36
            var road = Path()
            road.move(to: CGPoint(x: w / 2 - roadTopHalf, y: 0))
            road.addLine(to: CGPoint(x: w / 2 + roadTopHalf, y: 0))
            road.addLine(to: CGPoint(x: w / 2 + roadBottomHalf, y: h))
            road.addLine(to: CGPoint(x: w / 2 - roadBottomHalf, y: h))
            road.closeSubpath()
            context.fill(road, with: .color(DS.color(theme.roadRGB)))

            // 3. 路肩白线
            context.stroke(road, with: .color(Color.white.opacity(0.45)), lineWidth: 3)

            // 4. 车道中线（虚线，随时间滚动）
            let dashH: CGFloat = 26
            let gapH: CGFloat = 22
            let period = dashH + gapH
            let offset = CGFloat(time.truncatingRemainder(dividingBy: Double(period)))
            var y = -period + offset
            while y < h {
                let t = y / h
                let half = roadTopHalf + (roadBottomHalf - roadTopHalf) * t
                let dashW: CGFloat = 3
                let rect = CGRect(x: w / 2 - dashW / 2, y: y, width: dashW, height: dashH)
                context.fill(Path(rect), with: .color(Color.white.opacity(0.65)))
                // 中线粗一点无妨，路宽靠半宽体现
                _ = half
                y += period
            }

            // 5. 障碍与景物
            for ob in snapshot.obstacles {
                let px = w * ob.x
                let py = h * ob.y
                // 越靠下（越近）画得越大
                let scale = 0.72 + 0.5 * CGFloat(max(0, min(1, ob.y)))
                let ow = w * CGFloat(ob.width) * scale
                let oh = h * CGFloat(ob.height) * scale
                let rect = CGRect(x: px - ow / 2, y: py - oh / 2, width: ow, height: oh)
                drawObstacle(ob, in: rect, context: context, theme: theme)
            }

            // 6. 玩家车（固定在屏幕 62% 高度，横向随转向移动）
            let carW = w * 0.13
            let carH = h * 0.095
            let cx = w * snapshot.carX
            let cy = h * 0.62
            drawPlayerCar(center: CGPoint(x: cx, y: cy),
                          size: CGSize(width: carW, height: carH),
                          angle: snapshot.carAngle,
                          context: context)
        }
    }

    private func drawObstacle(_ ob: Obstacle, in rect: CGRect,
                              context: GraphicsContext, theme: Theme) {
        switch ob.kind {
        case .tree:
            // 树冠 + 树干
            let trunk = CGRect(x: rect.midX - rect.width * 0.08,
                               y: rect.midY,
                               width: rect.width * 0.16,
                               height: rect.height * 0.28)
            context.fill(Path(roundedRect: trunk, cornerRadius: 2),
                         with: .color(Color.brown.opacity(0.85)))
            let crown = CGRect(x: rect.minX, y: rect.minY,
                               width: rect.width, height: rect.height * 0.8)
            context.fill(Path(ellipseIn: crown), with: .color(DS.color(theme.treeRGB)))
            context.stroke(Path(ellipseIn: crown), with: .color(Color.black.opacity(0.15)), lineWidth: 1)

        case .shop:
            let body = Path(roundedRect: rect, cornerRadius: 6)
            context.fill(body, with: .color(DS.color(theme.shopRGB)))
            context.stroke(body, with: .color(Color.black.opacity(0.2)), lineWidth: 1)
            // 招牌窗户
            let win = CGRect(x: rect.minX + rect.width * 0.12,
                             y: rect.minY + rect.height * 0.18,
                             width: rect.width * 0.76,
                             height: rect.height * 0.34)
            context.fill(Path(roundedRect: win, cornerRadius: 3),
                         with: .color(Color.white.opacity(theme.isNight ? 0.75 : 0.5)))

        case .car:
            let body = Path(roundedRect: rect, cornerRadius: rect.width * 0.28)
            context.fill(body, with: .color(ob.vx >= 0 ? Color(red: 0.35, green: 0.66, blue: 1.0)
                                                      : Color(red: 1.0, green: 0.82, blue: 0.35)))
            context.stroke(body, with: .color(Color.black.opacity(0.25)), lineWidth: 1)
            let win = CGRect(x: rect.minX + rect.width * 0.16,
                             y: rect.minY + rect.height * 0.24,
                             width: rect.width * 0.68,
                             height: rect.height * 0.3)
            context.fill(Path(roundedRect: win, cornerRadius: 3),
                         with: .color(Color(red: 0.15, green: 0.25, blue: 0.32)))
        }
    }

    private func drawPlayerCar(center: CGPoint, size: CGSize, angle: Double,
                               context: GraphicsContext) {
        // 用 CGAffineTransform 把车身 Path 变换到目标位置与角度，避开 context.transform（iOS 16 只读）
        var transform = CGAffineTransform.identity
        transform = transform.translatedBy(x: center.x, y: center.y)
        transform = transform.rotated(by: CGFloat(angle) * .pi / 180)

        let rect = CGRect(x: -size.width / 2, y: -size.height / 2,
                          width: size.width, height: size.height)

        // 车身
        let body = Path(roundedRect: rect, cornerRadius: size.width * 0.28).applying(transform)
        context.fill(body, with: .color(Color(red: 1.0, green: 0.36, blue: 0.30)))
        context.stroke(body, with: .color(Color.white.opacity(0.5)), lineWidth: 1.5)

        // 车窗
        let win = CGRect(x: rect.minX + size.width * 0.15,
                         y: rect.minY + size.height * 0.22,
                         width: size.width * 0.70,
                         height: size.height * 0.30)
        context.fill(Path(roundedRect: win, cornerRadius: 3).applying(transform),
                     with: .color(Color(red: 0.15, green: 0.25, blue: 0.32)))

        // 车头灯
        let lw = size.width * 0.18
        let lh = size.height * 0.07
        context.fill(Path(ellipseIn: CGRect(x: rect.minX + size.width * 0.12, y: rect.minY + size.height * 0.04,
                                            width: lw, height: lh)).applying(transform),
                     with: .color(Color(red: 1.0, green: 0.95, blue: 0.7)))
        context.fill(Path(ellipseIn: CGRect(x: rect.maxX - size.width * 0.12 - lw, y: rect.minY + size.height * 0.04,
                                            width: lw, height: lh)).applying(transform),
                     with: .color(Color(red: 1.0, green: 0.95, blue: 0.7)))
    }
}
