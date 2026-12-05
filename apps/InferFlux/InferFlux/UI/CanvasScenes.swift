import SwiftUI
import Combine

// 四个页面共用同一个 Canvas 透视引擎；这里只负责把各自的业务数据变成 3D 图元。

private let fluxPlayClock = Timer.publish(every: 2.8, on: .main, in: .common).autoconnect()
private let gpuPalette: [UInt32] = [0x4ea1ff, 0xf0a44a, 0x57d977, 0xc678dd, 0xe5484d, 0x39c5cf, 0xe0b341, 0xff8fab]

// MARK: - 集合通信

struct CollectiveCanvasView: View {
    @ObservedObject var model: CollectiveModel
    var mode: FluxViewMode = .perspective3D

    private var frames: [CollectiveFrame] { CollectiveData.frames(model.op, n: model.n) }
    private var current: CollectiveFrame? {
        frames.indices.contains(model.step) ? frames[model.step] : frames.first
    }

    var body: some View {
        Canvas3D(cubes: makeCubes(), labels: makeLabels(), lines: makeLines(),
                 defaultYaw: 0.14, defaultPitch: 0.26, fieldOfView: 42, mode: mode)
        .onReceive(fluxPlayClock) { _ in
            guard model.playing, !frames.isEmpty else { return }
            if model.step < frames.count - 1 {
                model.step += 1
            } else {
                model.step = 0
            }
        }
    }

    private func makeCubes() -> [Cube3D] {
        guard let frame = current else { return [] }
        let n = model.n
        var result: [Cube3D] = []
        for g in 0..<n {
            for k in 0..<n {
                let x = (Double(g) - Double(n - 1) / 2) * 2.35
                let y = (Double(n - 1) / 2 - Double(k)) * 1.42
                let origins = frame.buf[g][k]
                let color: UInt32
                if let origins, origins.count == 1 {
                    color = gpuPalette[origins[0] % 8]
                } else if let origins, origins.count >= n {
                    color = 0x39c5cf
                } else if origins != nil {
                    color = 0xe0a341
                } else {
                    color = 0x344258
                }
                result.append(FluxScene.cube("c\(g)_\(k)", x, y, 0,
                                             sx: 0.78, sy: 0.78, sz: 0.78,
                                             color: color, opacity: origins == nil ? 0.34 : 1))
            }
        }
        return result
    }

    private func makeLabels() -> [Label3D] {
        let n = model.n
        let top = (Double(n - 1) / 2) * 1.42 + 1.30
        return (0..<n).map { g in
            FluxScene.label("gpu\(g)", "GPU \(g)",
                            (Double(g) - Double(n - 1) / 2) * 2.35, top,
                            color: gpuPalette[g % 8], size: 11)
        }
    }

    private func makeLines() -> [Line3D] {
        guard let frame = current else { return [] }
        let n = model.n
        return frame.flows.prefix(48).enumerated().map { item in
            let f = item.element
            let x1 = (Double(f.from) - Double(n - 1) / 2) * 2.35
            let x2 = (Double(f.to) - Double(n - 1) / 2) * 2.35
            let y = (Double(n - 1) / 2 - Double(f.row)) * 1.42
            return FluxScene.line("flow\(item.offset)", V3(x: x1, y: y, z: 0.1),
                                  V3(x: x2, y: y, z: 0.1), color: 0x86b8ee,
                                  opacity: 0.34, width: 0.8)
        }
    }
}

// MARK: - Attention

struct AttentionCanvasView: View {
    @ObservedObject var model: AttentionModel
    var mode: FluxViewMode = .perspective3D

    private let xs: [Double] = [-12.0, -9.4, -6.8, -4.2, -1.6, 0.8, 3.2, 5.8, 8.4, 10.8, 13.2, 15.6]
    private var steps: [AttentionStep] { AttentionData.steps(model.mode) }
    private var focus: Set<String> {
        steps.indices.contains(model.step) ? steps[model.step].focus : []
    }
    private func alpha(_ name: String) -> Double { focus.contains(name) ? 1 : 0.24 }

    var body: some View {
        Canvas3D(cubes: makeCubes(), labels: makeLabels(), lines: makeLines(),
                 defaultYaw: 0.08, defaultPitch: 0.22, fieldOfView: 40, mode: mode)
        .onReceive(fluxPlayClock) { _ in
            guard model.playing, !steps.isEmpty else { return }
            model.step = model.step < steps.count - 1 ? model.step + 1 : 0
        }
    }

    private func matrix(_ id: String, _ index: Int, rows: Int, cols: Int,
                        color: UInt32, y: Double = 0) -> [Cube3D] {
        FluxScene.matrix(id, x: xs[index], y: y, rows: rows, cols: cols,
                         color: color, opacity: alpha(id), cell: 0.38, gap: 0.05)
    }

    private func makeCubes() -> [Cube3D] {
        let hkv = model.mode.kvHeads(qHeads: 4)
        var out: [Cube3D] = []
        out += matrix("X", 0, rows: 4, cols: 4, color: 0x8b98a9)
        out += matrix("WQ", 1, rows: 4, cols: 4, color: 0x3e78bd)
        out += matrix("WK", 2, rows: 4, cols: hkv, color: 0xc48739)
        out += matrix("WV", 3, rows: 4, cols: hkv, color: 0x3f9860)

        for i in 0..<4 {
            out.append(FluxScene.cube("Q\(i)", xs[4], (1.5 - Double(i)) * 0.60, 0,
                                      sx: 0.48, sy: 0.44, sz: 0.44,
                                      color: 0x4ea1ff, opacity: alpha("Q\(i)")))
            out.append(FluxScene.cube("C\(i)", xs[9], (1.5 - Double(i)) * 0.60, 0,
                                      sx: 0.48, sy: 0.44, sz: 0.44,
                                      color: 0x9b87df, opacity: alpha("C\(i)")))
        }
        for i in 0..<hkv {
            let y = (Double(hkv - 1) / 2 - Double(i)) * 0.60
            out.append(FluxScene.cube("K\(i)", xs[5], y, 0, sx: 0.48, sy: 0.44, sz: 0.44,
                                      color: 0xf0a44a, opacity: alpha("K\(i)")))
            out.append(FluxScene.cube("V\(i)", xs[6], y, 0, sx: 0.48, sy: 0.44, sz: 0.44,
                                      color: 0x57d977, opacity: alpha("V\(i)")))
        }

        for r in 0..<4 {
            for c in 0..<4 {
                let x = xs[7] + (Double(c) - 1.5) * 0.40
                let z = (Double(r) - 1.5) * 0.40
                let h = r == c ? 0.58 : 0.26
                out.append(FluxScene.cube("SCORE_\(r)_\(c)", x, h * 0.25, z,
                                          sx: 0.34, sy: h, sz: 0.34,
                                          color: 0xe5484d, opacity: alpha("SCORE")))
                out.append(FluxScene.cube("PROB_\(r)_\(c)", xs[8] + (Double(c) - 1.5) * 0.40,
                                          h * 0.25, z, sx: 0.34, sy: h, sz: 0.34,
                                          color: 0xc678dd, opacity: alpha("PROB")))
            }
        }

        out += matrix("WO", 10, rows: 4, cols: 4, color: 0x3a9398)
        out += matrix("OUT", 11, rows: 4, cols: 4, color: 0x39c5cf)
        out += matrix("RES1", 11, rows: 4, cols: 4, color: 0xe0b341, y: -2.6)
        out += matrix("RES2", 1, rows: 4, cols: 4, color: 0x39c5cf, y: -5.0)
        out.append(FluxScene.cube("MUP", 12.0, -5.0, 0, sx: 1.7, sy: 1.2, sz: 1.7,
                                  color: 0x3f9860, opacity: alpha("MUP")))
        out.append(FluxScene.cube("MINTER", 8.4, -5.0, 0, sx: 1.7, sy: 1.2, sz: 1.7,
                                  color: 0x57d977, opacity: alpha("MINTER")))
        out.append(FluxScene.cube("MDN", 4.8, -5.0, 0, sx: 1.7, sy: 1.2, sz: 1.7,
                                  color: 0x3a9398, opacity: alpha("MDN")))
        return out
    }

    private func makeLabels() -> [Label3D] {
        let hkv = model.mode.kvHeads(qHeads: 4)
        var out: [Label3D] = [
            FluxScene.label("lX", "输入 X", xs[0], 1.35, opacity: alpha("X")),
            FluxScene.label("lWQ", "W_Q", xs[1], 1.35, opacity: alpha("WQ")),
            FluxScene.label("lWK", "W_K", xs[2], 1.35, opacity: alpha("WK")),
            FluxScene.label("lWV", "W_V", xs[3], 1.35, opacity: alpha("WV")),
            FluxScene.label("lQ", "Q ×4", xs[4], 1.75, opacity: alpha("Q0")),
            FluxScene.label("lK", "K ×\(hkv)", xs[5], 1.25, opacity: alpha("K0")),
            FluxScene.label("lV", "V ×\(hkv)", xs[6], 1.25, opacity: alpha("V0")),
            FluxScene.label("lSCORE", "QKᵀ", xs[7], 0.95, opacity: alpha("SCORE")),
            FluxScene.label("lPROB", "softmax", xs[8], 0.95, opacity: alpha("PROB")),
            FluxScene.label("lC", "context ×4", xs[9], 1.75, opacity: alpha("C0")),
            FluxScene.label("lWO", "W_O", xs[10], 1.35, opacity: alpha("WO")),
            FluxScene.label("lOUT", "输出", xs[11], 1.35, opacity: alpha("OUT")),
            FluxScene.label("lRES1", "残差①", xs[11], -1.45, opacity: alpha("RES1")),
            FluxScene.label("lMUP", "gate_up", 12.0, -4.1, opacity: alpha("MUP")),
            FluxScene.label("lMINTER", "SiluAndMul", 8.4, -4.1, opacity: alpha("MINTER"), size: 10),
            FluxScene.label("lMDN", "down", 4.8, -4.1, opacity: alpha("MDN")),
            FluxScene.label("lRES2", "残差② / 层输出", xs[1], -3.85, opacity: alpha("RES2")),
            FluxScene.label("lTP", "TP\(model.tp)", -12.0, -5.5, color: 0x86b8ee),
        ]
        return out
    }

    private func makeLines() -> [Line3D] {
        let hkv = model.mode.kvHeads(qHeads: 4)
        var out: [Line3D] = []
        for q in 0..<4 {
            let kv = AttentionData.groupOf(qIndex: q, mode: model.mode)
            let qy = (1.5 - Double(q)) * 0.60
            let ky = (Double(hkv - 1) / 2 - Double(kv)) * 0.60
            out.append(FluxScene.line("qk\(q)", V3(x: xs[4] + 0.25, y: qy, z: 0),
                                      V3(x: xs[5] - 0.25, y: ky, z: 0),
                                      color: 0xf0a44a, opacity: 0.55))
            out.append(FluxScene.line("qv\(q)", V3(x: xs[4] + 0.25, y: qy, z: 0),
                                      V3(x: xs[6] - 0.25, y: ky, z: 0),
                                      color: 0x57d977, opacity: 0.40))
        }
        let pairs: [(Double, Double, Double, Double)] = [
            (xs[10], 0, xs[11], 0), (xs[11], 0, xs[11], -2.6),
            (xs[11], -2.6, 12.0, -5.0), (12.0, -5.0, 8.4, -5.0),
            (8.4, -5.0, 4.8, -5.0), (4.8, -5.0, xs[1], -5.0),
        ]
        for (i, p) in pairs.enumerated() {
            out.append(FluxScene.line("flow\(i)", V3(x: p.0, y: p.1, z: 0),
                                      V3(x: p.2, y: p.3, z: 0),
                                      color: 0x748399, opacity: 0.45))
        }
        return out
    }
}

// MARK: - 请求生命周期

struct LifecycleCanvasView: View {
    @ObservedObject var model: LifecycleModel
    var mode: FluxViewMode = .perspective3D
    private var steps: [LifecycleStep] { LifecycleData.steps() }
    private var focus: Set<String> {
        steps.indices.contains(model.step) ? steps[model.step].focus : []
    }
    private func alpha(_ name: String) -> Double { focus.contains(name) ? 1 : 0.28 }

    var body: some View {
        Canvas3D(cubes: makeCubes(), labels: makeLabels(), lines: makeLines(),
                 defaultYaw: 0.10, defaultPitch: 0.24, fieldOfView: 42, mode: mode)
        .onReceive(fluxPlayClock) { _ in
            guard model.playing, !steps.isEmpty else { return }
            model.step = model.step < steps.count - 1 ? model.step + 1 : 0
        }
    }

    /// 每层楼一条 13 节点的流水线，颜色按算子类型区分。
    private static let nodeColors: [UInt32] = [
        0x4ea1ff,  // IN · embed
        0x8f7fd8,  // 0 投影
        0xc678dd,  // 1 分组
        0xe5484d,  // 2 QKᵀ
        0xc678dd,  // 3 softmax
        0x57d977,  // 4 ×V
        0x39c5cf,  // 5 o_proj
        0xe0b341,  // 6 残差①
        0x57d977,  // 7 up
        0x3f9860,  // 8 down
        0xe0b341,  // 9 残差②
        0xf0a44a,  // HEAD · lm_head
        0xff8fab,  // DRAFT
    ]
    private static let nodeLabels = [
        "embed", "QKV", "分组", "QKᵀ", "softmax", "×V", "o_proj",
        "残差①", "up", "down", "残差②", "lm_head", "draft",
    ]

    private func makeCubes() -> [Cube3D] {
        var out: [Cube3D] = []
        let spacing = 1.82
        let baseX = -10.5

        // 两楼底托
        out.append(FluxScene.cube("PREFILL_BASE", 0.0, 2.05, 0, sx: 25.0, sy: 0.16, sz: 4.2,
                                  color: 0x2b405e, opacity: alpha("PREFILL_BASE")))
        out.append(FluxScene.cube("DECODE_BASE", 0.0, -3.05, 0, sx: 25.0, sy: 0.16, sz: 4.2,
                                  color: 0x2b405e, opacity: alpha("DECODE_BASE")))

        for floor in 0..<2 {
            let f = "P\(floor)"
            let y = floor == 0 ? 3.35 : -1.75
            let names = LifecycleData.nodeNames(floor: floor)
            for (i, name) in names.enumerated() {
                out.append(FluxScene.cube(name, baseX + Double(i) * spacing, y, 0,
                                          sx: 1.36, sy: 0.98, sz: 0.86,
                                          color: Self.nodeColors[i], opacity: alpha(name)))
            }
            // 候选块 [金 + 蓝×3]
            let outX = baseX + 13.0 * spacing + 0.8
            out.append(FluxScene.cube("\(f)_OUT", outX, y, 0, sx: 2.2, sy: 0.7, sz: 0.9,
                                      color: 0xe0b341, opacity: alpha("\(f)_OUT")))
            for k in 0..<3 {
                out.append(FluxScene.cube("\(f)_OUT_D\(k)", outX - 0.75 + Double(k) * 0.75,
                                          y - 0.55, 0, sx: 0.42, sy: 0.3, sz: 0.42,
                                          color: 0x4ea1ff, opacity: alpha("\(f)_OUT")))
            }
        }

        // 左侧请求 / TP
        out.append(FluxScene.cube("REQ", -14.2, 3.35, 0, sx: 1.0, sy: 1.0, sz: 1.0,
                                  color: 0xe0b341, opacity: alpha("REQ")))
        out.append(FluxScene.cube("TP", -14.2, -1.75, 0, sx: 1.6, sy: 0.6, sz: 1.0,
                                  color: 0x4ea1ff, opacity: alpha("TP")))

        // KV 缓存塔（右侧，随上下文增长）
        for i in 0..<LifecycleData.kvBlocks.count {
            let height = 1.3 + Double(i) * 0.9
            out.append(FluxScene.cube("KV\(i)", 13.6, 0.9 + height / 2, 0,
                                      sx: 0.82, sy: height, sz: 0.82,
                                      color: 0x8f7fd8, opacity: alpha("KV\(i)")))
        }

        // 投机解码标记
        out.append(FluxScene.cube("SPEC", 15.6, -3.05, 0, sx: 2.4, sy: 0.44, sz: 0.9,
                                  color: 0xc678dd, opacity: alpha("SPEC")))
        return out
    }

    private func makeLabels() -> [Label3D] {
        var out: [Label3D] = [
            FluxScene.label("prefill", "① Prefill · 整段并行", -4.0, 4.35,
                            opacity: alpha("PREFILL_BASE"), size: 12),
            FluxScene.label("decode", "② Decode · 逐块验证自循环", -3.0, -0.75,
                            opacity: alpha("DECODE_BASE"), size: 12),
            FluxScene.label("req", "请求", -14.2, 4.2, opacity: alpha("REQ")),
            FluxScene.label("tp", "TP", -14.2, -0.8, opacity: alpha("TP")),
            FluxScene.label("kv", "KV 缓存", 13.6, 4.5, opacity: alpha("KV0")),
            FluxScene.label("spec", "投机解码", 15.6, -3.75, opacity: alpha("SPEC"), size: 10),
        ]
        let spacing = 1.82
        let baseX = -10.5
        for floor in 0..<2 {
            let f = "P\(floor)"
            let y = floor == 0 ? 3.35 : -1.75
            for (i, text) in Self.nodeLabels.enumerated() {
                out.append(FluxScene.label("\(f)_l\(i)", text,
                                           baseX + Double(i) * spacing, y + 0.82,
                                           color: Self.nodeColors[i],
                                           opacity: alpha(LifecycleData.nodeNames(floor: floor)[i]),
                                           size: 9))
            }
            out.append(FluxScene.label("\(f)_lo", "候选块", baseX + 13.0 * spacing + 0.8,
                                       y + 0.85, opacity: alpha("\(f)_OUT"), size: 10))
        }
        return out
    }

    private func makeLines() -> [Line3D] {
        var out: [Line3D] = []
        let spacing = 1.82
        let baseX = -10.5
        for floor in 0..<2 {
            let y = floor == 0 ? 3.35 : -1.75
            for i in 0..<12 {
                out.append(FluxScene.line("\(floor)_e\(i)",
                                          V3(x: baseX + Double(i) * spacing + 0.7, y: y, z: 0),
                                          V3(x: baseX + Double(i + 1) * spacing - 0.7, y: y, z: 0),
                                          color: 0x748399, opacity: 0.4))
            }
            // 流水线 → 候选块
            out.append(FluxScene.line("\(floor)_toout", V3(x: baseX + 12 * spacing + 0.7, y: y, z: 0),
                                      V3(x: baseX + 13 * spacing - 0.3, y: y, z: 0),
                                      color: 0xe0b341, opacity: 0.55))
        }
        // Prefill 候选块 → Decode 输入（向下流）
        out.append(FluxScene.line("p2d", V3(x: baseX + 13 * spacing + 0.8, y: 2.6, z: 0),
                                  V3(x: -14.2, y: -1.2, z: 0), color: 0xe0b341, opacity: 0.5))
        // Decode 自循环
        out.append(FluxScene.line("loop", V3(x: baseX + 13 * spacing + 0.8, y: -2.4, z: 0),
                                  V3(x: -14.2, y: -2.4, z: 0), color: 0xc678dd, opacity: 0.45))
        return out
    }
}

// MARK: - 模型结构

struct StructureCanvasView: View {
    @ObservedObject var model: StructureModel
    var mode: FluxViewMode = .perspective3D
    private var steps: [StructureStep] { StructureData.steps() }
    private var focus: Set<String> {
        steps.indices.contains(model.step) ? steps[model.step].focus : []
    }
    private func alpha(_ name: String) -> Double { focus.contains(name) ? 1 : 0.30 }

    var body: some View {
        Canvas3D(cubes: makeCubes(), labels: makeLabels(), lines: makeLines(),
                 defaultYaw: 0.16, defaultPitch: 0.24, fieldOfView: 42, mode: mode)
        .onReceive(fluxPlayClock) { _ in
            guard model.playing, !steps.isEmpty else { return }
            model.step = model.step < steps.count - 1 ? model.step + 1 : 0
        }
    }

    private func makeCubes() -> [Cube3D] {
        let full = Set(StructureData.fullAttentionIndices)
        var out: [Cube3D] = [
            FluxScene.cube("EMB", -3.4, -3.95, 0, sx: 2.9, sy: 0.30, sz: 2.9,
                           color: 0xe0b341, opacity: alpha("EMB")),
            // 输出头（顶部）：hidden → lm_head → logits → 采样 token
            FluxScene.cube("OUT", -3.4, 4.05, 0, sx: 2.1, sy: 0.26, sz: 2.1,
                           color: 0x39c5cf, opacity: alpha("OUT")),
            FluxScene.cube("HEAD", -3.4, 4.85, 0, sx: 1.5, sy: 0.55, sz: 1.5,
                           color: 0x39c5cf, opacity: alpha("HEAD")),
            // MTP 草稿头（输出头右侧）：借末层 hidden 起草候选 token
            FluxScene.cube("MTP", -1.1, 4.85, 0, sx: 1.3, sy: 0.55, sz: 1.3,
                           color: 0xff8fab, opacity: alpha("MTP")),
        ]
        for i in 0..<StructureData.layers {
            out.append(FluxScene.cube("L\(i)", -3.4, -3.75 + Double(i) * 0.152, 0,
                                      sx: 2.5, sy: 0.105, sz: 2.5,
                                      color: full.contains(i) ? 0x4ea1ff : 0x3b5f8f,
                                      opacity: alpha("L\(i)")))
        }
        for r in 0..<8 {
            for c in 0..<8 {
                let index = r * 8 + c
                let picked = Set([1, 7, 19, 33, 48, 76, 129, 201]).contains(index)
                let visible = !focus.contains("MOE") && !focus.contains("EXPERTS") || picked
                out.append(FluxScene.cube("EXP\(r)_\(c)", 1.0 + Double(c) * 0.47,
                                          -2.1 + Double(r) * 0.47, 0,
                                          sx: 0.40, sy: 0.40, sz: 0.40,
                                          color: picked ? 0x62d984 : 0x3e8057,
                                          opacity: alpha("MOE") * (visible ? 1 : 0.38)))
            }
        }
        let gpuColors: [UInt32] = [0x4ea1ff, 0xf0a44a, 0x57d977, 0xc678dd,
                                   0xe5484d, 0x39c5cf, 0xe0b341, 0xff8fab]
        for i in 0..<8 {
            let col = i % 4, row = i / 4
            let name = "GPU\(i)"
            out.append(FluxScene.cube(name, 0.7 + Double(col) * 1.1,
                                      -4.3 + Double(row) * 1.05, 1.4,
                                      sx: 0.9, sy: 0.78, sz: 0.75,
                                      color: gpuColors[i], opacity: alpha(name)))
        }
        // 集合通信（TP/EP/DP 的底座），与三个并行维度一起点亮
        out.append(FluxScene.cube("COMM", 0.7, 3.0, 0, sx: 4.6, sy: 0.62, sz: 0.9,
                                  color: 0x2b405e, opacity: alpha("COMM")))
        out.append(FluxScene.cube("TP", -0.7, 3.0, 0.1, sx: 1.1, sy: 0.4, sz: 0.8,
                                  color: 0x4ea1ff, opacity: alpha("TP")))
        out.append(FluxScene.cube("EP", 0.7, 3.0, 0.1, sx: 1.1, sy: 0.4, sz: 0.8,
                                  color: 0xf0a44a, opacity: alpha("EP")))
        out.append(FluxScene.cube("DP", 2.1, 3.0, 0.1, sx: 1.1, sy: 0.4, sz: 0.8,
                                  color: 0x57d977, opacity: alpha("DP")))
        return out
    }

    private func makeLabels() -> [Label3D] {
        [
            FluxScene.label("head", "lm_head → token", -3.4, 5.6, color: 0x39c5cf,
                            opacity: alpha("HEAD"), size: 10),
            FluxScene.label("mtp", "MTP 草稿头", -1.1, 5.6, color: 0xff8fab,
                            opacity: alpha("MTP"), size: 10),
            FluxScene.label("stem", "48 层主干", -3.4, 4.15, opacity: alpha("STEM"), size: 11),
            FluxScene.label("full", "9 层全注意力", -3.4, 2.75, color: 0x72b4ff,
                            opacity: alpha("STEM"), size: 10),
            FluxScene.label("emb", "嵌入 + 多模态", -3.4, -4.75, opacity: alpha("EMB"), size: 10),
            FluxScene.label("moe", "256 专家 · top-8", 2.65, 2.0, opacity: alpha("MOE"), size: 12),
            FluxScene.label("comm", "集合通信", 0.7, 3.6, color: 0x86b8ee,
                            opacity: alpha("COMM"), size: 10),
            FluxScene.label("tp", "TP", -0.7, 3.0, color: 0x72b4ff, opacity: alpha("TP"), size: 9),
            FluxScene.label("ep", "EP", 0.7, 3.0, color: 0xf0a44a, opacity: alpha("EP"), size: 9),
            FluxScene.label("dp", "DP", 2.1, 3.0, color: 0x57d977, opacity: alpha("DP"), size: 9),
            FluxScene.label("deploy", "8 卡部署", 2.35, -5.1, opacity: alpha("GPU0"), size: 11),
        ]
    }

    private func makeLines() -> [Line3D] {
        [
            FluxScene.line("l1", V3(x: -3.4, y: -3.7, z: 0), V3(x: -3.4, y: 3.8, z: 0),
                           color: 0x72b4ff, opacity: 0.30),
            FluxScene.line("l2", V3(x: -2.1, y: 0, z: 0), V3(x: 0.6, y: 0, z: 0),
                           color: 0x748399, opacity: 0.45),
            FluxScene.line("l3", V3(x: 2.5, y: -2.2, z: 0), V3(x: 2.5, y: -3.8, z: 1.4),
                           color: 0x748399, opacity: 0.40),
        ]
    }
}
