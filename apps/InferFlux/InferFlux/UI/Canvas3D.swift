import SwiftUI

// MARK: - 轻量 3D 场景数据

struct V3 {
    var x: Double
    var y: Double
    var z: Double

    init(_ x: Double, _ y: Double, _ z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }

    init(x: Double, y: Double, z: Double) {
        self.init(x, y, z)
    }

    static func + (_ a: V3, _ b: V3) -> V3 { V3(a.x + b.x, a.y + b.y, a.z + b.z) }
    static func - (_ a: V3, _ b: V3) -> V3 { V3(a.x - b.x, a.y - b.y, a.z - b.z) }
    static func * (_ a: V3, _ s: Double) -> V3 { V3(a.x * s, a.y * s, a.z * s) }
    func dot(_ b: V3) -> Double { x * b.x + y * b.y + z * b.z }
    func cross(_ b: V3) -> V3 {
        V3(y * b.z - z * b.y, z * b.x - x * b.z, x * b.y - y * b.x)
    }
    func length() -> Double { (x * x + y * y + z * z).squareRoot() }
    func normalized() -> V3 {
        let l = max(0.000001, length())
        return self * (1 / l)
    }
}

struct Cube3D: Identifiable {
    let id: String
    var center: V3
    var size: V3
    var color: UInt32
    var opacity: Double = 1
}

struct Label3D: Identifiable {
    let id: String
    var position: V3
    var text: String
    var color: UInt32 = 0xb4bfce
    var opacity: Double = 1
    var size: Double = 11
}

struct Line3D: Identifiable {
    let id: String
    var from: V3
    var to: V3
    var color: UInt32
    var opacity: Double = 0.5
    var width: Double = 1
}

/// 不依赖 SceneKit / Metal 的原生 3D 透视画布。
///
/// 这里直接做顶点投影、面片排序、透视缩放和面片着色。它不是预绘图片，
/// 所有方块都保留独立的 3D 坐标，拖动和双指缩放会改变真实相机参数。
/// 选择 Canvas 而非 SCNView 的原因：避免部分真机 / Release 环境下 SceneKit
/// 只清屏不产帧，导致 UI 正常但 3D 区域全黑。
struct Canvas3D: View {
    var cubes: [Cube3D]
    var labels: [Label3D] = []
    var lines: [Line3D] = []
    var defaultYaw: Double = 0.18
    var defaultPitch: Double = 0.30
    var fieldOfView: Double = 42
    var autoFrame: Bool = true

    @State private var yaw: Double
    @State private var pitch: Double
    @State private var zoom: CGFloat = 1
    @GestureState private var drag: CGSize = .zero
    @GestureState private var pinch: CGFloat = 1

    init(cubes: [Cube3D], labels: [Label3D] = [], lines: [Line3D] = [],
         defaultYaw: Double = 0.18, defaultPitch: Double = 0.30,
         fieldOfView: Double = 42) {
        self.cubes = cubes
        self.labels = labels
        self.lines = lines
        self.defaultYaw = defaultYaw
        self.defaultPitch = defaultPitch
        self.fieldOfView = fieldOfView
        _yaw = State(initialValue: defaultYaw)
        _pitch = State(initialValue: defaultPitch)
    }

    private var effectiveYaw: Double { yaw - Double(drag.width) * 0.008 }
    private var effectivePitch: Double { min(1.25, max(-0.15, pitch + Double(drag.height) * 0.006)) }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let camera = Camera(target: sceneCenter,
                                yaw: effectiveYaw,
                                pitch: effectivePitch,
                                distance: fittedDistance(in: size) / Double(zoom * pinch),
                                fov: fieldOfView,
                                size: size)
            ZStack {
                Canvas { context, _ in
                    guard !cubes.isEmpty, size.width > 2, size.height > 2 else { return }
                    // 先画连线，再画面片。
                    for line in lines {
                        let a = camera.project(line.from)
                        let b = camera.project(line.to)
                        guard a.z > camera.near, b.z > camera.near else { continue }
                        var p = Path()
                        p.move(to: CGPoint(x: a.x, y: a.y))
                        p.addLine(to: CGPoint(x: b.x, y: b.y))
                        context.stroke(p, with: .color(uiColor(line.color).opacity(line.opacity)),
                                       lineWidth: line.width)
                    }

                    var faces: [RenderFace] = []
                    for cube in cubes {
                        faces.append(contentsOf: camera.faces(for: cube))
                    }
                    faces.sort { $0.depth < $1.depth }

                    for face in faces {
                        var path = Path()
                        path.move(to: face.points[0])
                        for point in face.points.dropFirst() { path.addLine(to: point) }
                        path.closeSubpath()
                        let op = cubeOpacity(face.cubeID)
                        context.fill(path, with: .color(face.color.opacity(op)))
                        // 更亮的面边线：暗背景下立体轮廓清楚。
                        context.stroke(path, with: .color(Color.white.opacity(0.22 * op)),
                                       lineWidth: 0.7)
                    }
                }

                // 文字用 SwiftUI 原生 Text 覆盖绘制，兼容 iOS 16 且始终清晰。
                // 加半透明底色，避免压在方块上时看不清；字号随距离放大。
                ForEach(labels) { label in
                    let p = camera.project(label.position)
                    if p.z > camera.near {
                        let scale = Double(size.height) / (2 * tan(fieldOfView * .pi / 360)) / p.z
                        let fs = min(20, max(label.size, label.size * scale / 26))
                        Text(label.text)
                            .font(.system(size: fs, weight: .semibold, design: .rounded))
                            .foregroundStyle(uiColor(label.color))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(
                                Capsule().fill(Color.black.opacity(0.55))
                            )
                            .opacity(label.opacity)
                            .position(x: p.x, y: p.y)
                            .allowsHitTesting(false)
                    }
                }
            }
            .contentShape(Rectangle())
            .gesture(
                SimultaneousGesture(
                    DragGesture(minimumDistance: 1)
                        .onEnded { value in
                            yaw -= Double(value.translation.width) * 0.008
                            pitch = min(1.25, max(-0.15, pitch + Double(value.translation.height) * 0.006))
                        },
                    MagnificationGesture(minimumScaleDelta: 0.01)
                        .onEnded { value in
                            zoom = min(3.5, max(0.45, zoom * value))
                        }
                )
            )
            .onTapGesture(count: 2) {
                yaw = defaultYaw
                pitch = defaultPitch
                zoom = 1
            }
            .accessibilityLabel("可拖动旋转、双指缩放的 3D 示意图")
        }
    }

    private var sceneCenter: V3 {
        guard !cubes.isEmpty else { return V3(x: 0, y: 0, z: 0) }
        var lo = cubes[0].center - cubes[0].size * 0.5
        var hi = cubes[0].center + cubes[0].size * 0.5
        for cube in cubes.dropFirst() {
            let a = cube.center - cube.size * 0.5
            let b = cube.center + cube.size * 0.5
            lo = V3(x: min(lo.x, a.x), y: min(lo.y, a.y), z: min(lo.z, a.z))
            hi = V3(x: max(hi.x, b.x), y: max(hi.y, b.y), z: max(hi.z, b.z))
        }
        return (lo + hi) * 0.5
    }

    private var sceneRadius: Double {
        guard !cubes.isEmpty else { return 1 }
        let c = sceneCenter
        return cubes.map { cube -> Double in
            let h = cube.size * 0.5
            let dx = abs(cube.center.x - c.x) + h.x
            let dy = abs(cube.center.y - c.y) + h.y
            let dz = abs(cube.center.z - c.z) + h.z
            return (dx * dx + dy * dy + dz * dz).squareRoot()
        }.max() ?? 1
    }

    /// 逐顶点投影求“刚好装下所有图元”的最小相机距离。
    ///
    /// 旧实现用外接球（sceneRadius / sin(fov/2)），对 Attention 这种
    /// 横向很长、纵向很扁的场景会把相机拉得很远，画面只剩中间一小条。
    /// 这里把每个立方体顶点（以及标签锚点）投到相机右/上轴，直接解出
    /// 满足水平、垂直都不出界的最小距离，长条场景会被放大填满画面。
    private func fittedDistance(in size: CGSize) -> Double {
        guard autoFrame, size.width > 1, size.height > 1, !cubes.isEmpty else { return 30 }
        let aspect = Double(size.width / size.height)
        let tanV = tan(fieldOfView * .pi / 360)

        // 固定用初始视角取景：拖动旋转时距离不跳变。
        let cp = cos(defaultYaw), sp = sin(defaultYaw)
        let dirToCamera = V3(x: cp * sin(defaultYaw), y: sp, z: cp * cos(defaultYaw))
        let forward = dirToCamera * -1
        let right = forward.cross(V3(x: 0, y: 1, z: 0)).normalized()
        let up = right.cross(forward).normalized()

        let c = sceneCenter
        var need: Double = 0
        func account(_ p: V3) {
            let ax = abs(p.dot(right))
            let ay = abs(p.dot(up))
            let depth = p.dot(forward)
            need = max(need,
                       ax / (aspect * tanV) - depth,
                       ay / tanV - depth)
        }

        for cube in cubes {
            let h = cube.size * 0.5
            for sx in [-1.0, 1.0] {
                for sy in [-1.0, 1.0] {
                    for sz in [-1.0, 1.0] {
                        let v = cube.center + V3(x: h.x * sx, y: h.y * sy, z: h.z * sz)
                        account(v - c)
                    }
                }
            }
        }
        // 标签也要进画面（含一点文字宽度余量）。
        for label in labels {
            account(label.position - c)
        }
        return max(3.5, need * 1.12)
    }

    private func cubeOpacity(_ id: String) -> Double {
        cubes.first(where: { $0.id == id })?.opacity ?? 1
    }

    private func uiColor(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 0xff) / 255,
              green: Double((hex >> 8) & 0xff) / 255,
              blue: Double(hex & 0xff) / 255)
    }
}

// MARK: - 相机与投影

private struct Camera {
    let target: V3
    let yaw: Double
    let pitch: Double
    let distance: Double
    let fov: Double
    let size: CGSize
    let near: Double = 0.1

    var position: V3 {
        let cp = cos(pitch)
        return target + V3(x: distance * cp * sin(yaw),
                           y: distance * sin(pitch),
                           z: distance * cp * cos(yaw))
    }

    private var forward: V3 { (target - position).normalized() }
    private var right: V3 { forward.cross(V3(x: 0, y: 1, z: 0)).normalized() }
    private var up: V3 { right.cross(forward).normalized() }
    private var focal: Double {
        Double(size.height) / (2 * tan(fov * .pi / 360))
    }

    func project(_ point: V3) -> (x: Double, y: Double, z: Double) {
        let rel = point - position
        let z = max(near, rel.dot(forward))
        let scale = focal / z
        return (Double(size.width) / 2 + rel.dot(right) * scale,
                Double(size.height) / 2 - rel.dot(up) * scale,
                rel.dot(forward))
    }

    func faces(for cube: Cube3D) -> [RenderFace] {
        let h = cube.size * 0.5
        let c = cube.center
        let v: [V3] = [
            c + V3(x: -h.x, y: -h.y, z: -h.z),
            c + V3(x:  h.x, y: -h.y, z: -h.z),
            c + V3(x:  h.x, y:  h.y, z: -h.z),
            c + V3(x: -h.x, y:  h.y, z: -h.z),
            c + V3(x: -h.x, y: -h.y, z:  h.z),
            c + V3(x:  h.x, y: -h.y, z:  h.z),
            c + V3(x:  h.x, y:  h.y, z:  h.z),
            c + V3(x: -h.x, y:  h.y, z:  h.z),
        ]
        // 每个面的亮度不同，即使颜色相同也能看清立体方向。
        let indices: [[Int]] = [
            [0, 3, 2, 1], [4, 5, 6, 7],
            [0, 4, 7, 3], [1, 2, 6, 5],
            [0, 1, 5, 4], [3, 7, 6, 2],
        ]
        let shades: [Double] = [0.72, 1.0, 0.88, 0.80, 0.62, 1.0]
        let base = Color(red: Double((cube.color >> 16) & 0xff) / 255,
                         green: Double((cube.color >> 8) & 0xff) / 255,
                         blue: Double(cube.color & 0xff) / 255)
        return indices.enumerated().map { faceIndex, ids in
            let points3 = ids.map { v[$0] }
            let points = points3.map { p -> CGPoint in
                let q = project(p)
                return CGPoint(x: q.x, y: q.y)
            }
            let depth = points3.map { ($0 - position).dot(forward) }.reduce(0, +) / 4
            return RenderFace(points: points,
                              depth: depth,
                              color: base.opacity(shades[faceIndex]),
                              cubeID: cube.id)
        }
    }
}

private struct RenderFace {
    let points: [CGPoint]
    let depth: Double
    let color: Color
    let cubeID: String
}

// MARK: - 场景搭建快捷方法

enum FluxScene {
    static func cube(_ id: String, _ x: Double, _ y: Double, _ z: Double = 0,
                     sx: Double, sy: Double, sz: Double,
                     color: UInt32, opacity: Double = 1) -> Cube3D {
        Cube3D(id: id, center: V3(x: x, y: y, z: z), size: V3(x: sx, y: sy, z: sz),
               color: color, opacity: opacity)
    }

    static func label(_ id: String, _ text: String, _ x: Double, _ y: Double, _ z: Double = 0,
                      color: UInt32 = 0xb4bfce, opacity: Double = 1, size: Double = 11) -> Label3D {
        Label3D(id: id, position: V3(x: x, y: y, z: z), text: text,
                color: color, opacity: opacity, size: size)
    }

    static func line(_ id: String, _ a: V3, _ b: V3, color: UInt32,
                     opacity: Double = 0.55, width: Double = 1) -> Line3D {
        Line3D(id: id, from: a, to: b, color: color, opacity: opacity, width: width)
    }

    static func matrix(_ id: String, x: Double, y: Double = 0, rows: Int, cols: Int,
                       color: UInt32, opacity: Double = 1, cell: Double = 0.40,
                       gap: Double = 0.055) -> [Cube3D] {
        (0..<rows).flatMap { r -> [Cube3D] in
            (0..<cols).map { c in
                cube("\(id)_\(r)_\(c)", x, y + (Double(r) - Double(rows - 1) / 2) * (cell + gap),
                     (Double(c) - Double(cols - 1) / 2) * (cell + gap),
                     sx: cell, sy: cell, sz: cell, color: color, opacity: opacity)
            }
        }
    }
}
