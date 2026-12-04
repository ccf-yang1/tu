import SwiftUI
import Combine

// 四个页面共用同一个 Canvas 透视引擎；这里只负责把各自的业务数据变成 3D 图元。

private let fluxPlayClock = Timer.publish(every: 2.8, on: .main, in: .common).autoconnect()
private let gpuPalette: [UInt32] = [0x4ea1ff, 0xf0a44a, 0x57d977, 0xc678dd, 0xe5484d, 0x39c5cf, 0xe0b341, 0xff8fab]

// MARK: - 集合通信

struct CollectiveCanvasView: View {
    @ObservedObject var model: CollectiveModel

    private var frames: [CollectiveFrame] { CollectiveData.frames(model.op, n: model.n) }
    private var current: CollectiveFrame? {
        frames.indices.contains(model.step) ? frames[model.step] : frames.first
    }

    var body: some View {
        Canvas3D(cubes: makeCubes(), labels: makeLabels(), lines: makeLines(),
                 defaultYaw: 0.14, defaultPitch: 0.26, fieldOfView: 42)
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

    private let xs: [Double] = [-12.0, -9.4, -6.8, -4.2, -1.6, 0.8, 3.2, 5.8, 8.4, 10.8, 13.2, 15.6]
    private var steps: [AttentionStep] { AttentionData.steps(model.mode) }
    private var focus: Set<String> {
        steps.indices.contains(model.step) ? steps[model.step].focus : []
    }
    private func alpha(_ name: String) -> Double { focus.contains(name) ? 1 : 0.24 }

    var body: some View {
        Canvas3D(cubes: makeCubes(), labels: makeLabels(), lines: makeLines(),
                 defaultYaw: 0.08, defaultPitch: 0.22, fieldOfView: 40)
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
        out.append(contentsOf: (0..<hkv).map { i in
            FluxScene.label("lk\(i)", "K\(i)", xs[5], -0.85, color: 0xf0a44a,
                            opacity: alpha("K\(i)"), size: 9)
        })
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
    private var steps: [LifecycleStep] { LifecycleData.steps() }
    private var focus: Set<String> {
        steps.indices.contains(model.step) ? steps[model.step].focus : []
    }
    private func alpha(_ name: String) -> Double { focus.contains(name) ? 1 : 0.28 }

    var body: some View {
        Canvas3D(cubes: makeCubes(), labels: makeLabels(), lines: makeLines(),
                 defaultYaw: 0.10, defaultPitch: 0.24, fieldOfView: 42)
        .onReceive(fluxPlayClock) { _ in
            guard model.playing, !steps.isEmpty else { return }
            model.step = model.step < steps.count - 1 ? model.step + 1 : 0
        }
    }

    private func makeCubes() -> [Cube3D] {
        var out: [Cube3D] = [
            FluxScene.cube("PREFILL", 0.4, 3.15, 0, sx: 15.6, sy: 0.22, sz: 5.0,
                           color: 0x2b405e, opacity: alpha("PREFILL")),
            FluxScene.cube("DECODE", 0.4, -3.15, 0, sx: 15.6, sy: 0.22, sz: 5.0,
                           color: 0x2b405e, opacity: alpha("DECODE")),
            FluxScene.cube("REQ", -8.1, 1.0, 0, sx: 0.9, sy: 0.9, sz: 0.9,
                           color: 0xe0b341, opacity: alpha("REQ")),
            FluxScene.cube("TP", -8.1, -0.4, 0, sx: 1.5, sy: 0.55, sz: 1.0,
                           color: 0x4ea1ff, opacity: alpha("TP")),
            FluxScene.cube("ATTN_P", -0.7, 4.05, 0, sx: 1.45, sy: 1.45, sz: 1.45,
                           color: 0xc678dd, opacity: alpha("ATTN_P")),
            FluxScene.cube("OUT_P", 1.9, 4.05, 0, sx: 0.95, sy: 0.95, sz: 0.95,
                           color: 0x39c5cf, opacity: alpha("OUT_P")),
            FluxScene.cube("TOK_D", -6.0, -2.3, 0, sx: 0.82, sy: 0.82, sz: 0.82,
                           color: 0x4ea1ff, opacity: alpha("TOK_D")),
            FluxScene.cube("ATTN_D", -3.4, -2.3, 0, sx: 1.15, sy: 1.15, sz: 1.15,
                           color: 0xc678dd, opacity: alpha("ATTN_D")),
            FluxScene.cube("MOE", -0.5, -2.3, 0, sx: 1.35, sy: 1.35, sz: 1.35,
                           color: 0x57d977, opacity: alpha("MOE")),
            FluxScene.cube("OUT_D", 5.2, -2.3, 0, sx: 0.9, sy: 0.9, sz: 0.9,
                           color: 0x39c5cf, opacity: alpha("OUT_D")),
            FluxScene.cube("EP", 1.0, -4.25, 0, sx: 1.8, sy: 0.45, sz: 0.9,
                           color: 0xf0a44a, opacity: alpha("EP")),
            FluxScene.cube("SPEC", 5.4, -4.25, 0, sx: 2.0, sy: 0.45, sz: 0.9,
                           color: 0xc678dd, opacity: alpha("SPEC")),
        ]
        for (i, token) in LifecycleData.prefillTokens.enumerated() {
            out.append(FluxScene.cube(token, -6.0 + Double(i) * 1.15, 4.05, 0,
                                      sx: 0.78, sy: 0.78, sz: 0.78,
                                      color: 0x4ea1ff, opacity: alpha(token)))
        }
        for i in 0..<8 {
            for j in 0..<2 {
                out.append(FluxScene.cube("EXPERTS_\(i)_\(j)", 1.35 + Double(i) * 0.28,
                                          -2.05 + Double(j) * 0.28, 0,
                                          sx: 0.22, sy: 0.22, sz: 0.22,
                                          color: 0x57d977, opacity: alpha("EXPERTS")))
            }
        }
        for i in 0..<LifecycleData.kvBlocks.count {
            let height = 1.4 + Double(i) * 1.05
            out.append(FluxScene.cube("KV\(i)", 7.9, -1.7 + height / 2, 0,
                                      sx: 0.9, sy: height, sz: 0.9,
                                      color: 0x39c5cf, opacity: alpha("KV\(i)")))
        }
        return out
    }

    private func makeLabels() -> [Label3D] {
        [
            FluxScene.label("prefill", "PREFILL · 整段并行", -4.2, 5.25, opacity: alpha("PREFILL"), size: 12),
            FluxScene.label("decode", "DECODE · 逐 token", -4.2, -1.35, opacity: alpha("DECODE"), size: 12),
            FluxScene.label("req", "请求", -8.1, 1.85, opacity: alpha("REQ")),
            FluxScene.label("tp", "TP", -8.1, -1.0, opacity: alpha("TP")),
            FluxScene.label("attnP", "Attention", -0.7, 5.25, opacity: alpha("ATTN_P")),
            FluxScene.label("outP", "首 token", 1.9, 5.25, opacity: alpha("OUT_P")),
            FluxScene.label("tokD", "1 token", -6.0, -1.35, opacity: alpha("TOK_D")),
            FluxScene.label("moe", "MoE top-8", -0.5, -1.35, opacity: alpha("MOE")),
            FluxScene.label("kv", "KV 缓存", 8.2, 4.0, opacity: alpha("KV0")),
            FluxScene.label("ep", "EP · All-to-All", 1.0, -4.9, opacity: alpha("EP"), size: 10),
            FluxScene.label("spec", "投机解码", 5.4, -4.9, opacity: alpha("SPEC"), size: 10),
        ]
    }

    private func makeLines() -> [Line3D] {
        [
            FluxScene.line("a", V3(x: -8.1, y: 0.5, z: 0), V3(x: -8.1, y: -0.1, z: 0), color: 0xe0b341),
            FluxScene.line("b", V3(x: -7.5, y: -0.4, z: 0), V3(x: -6.4, y: 3.9, z: 0), color: 0x4ea1ff),
            FluxScene.line("c", V3(x: -6.0, y: -2.3, z: 0), V3(x: -4.0, y: -2.3, z: 0), color: 0x4ea1ff),
            FluxScene.line("d", V3(x: -2.8, y: -2.3, z: 0), V3(x: -1.2, y: -2.3, z: 0), color: 0xc678dd),
            FluxScene.line("e", V3(x: 0.2, y: -2.3, z: 0), V3(x: 4.7, y: -2.3, z: 0), color: 0x57d977),
            FluxScene.line("f", V3(x: 5.7, y: -2.3, z: 0), V3(x: 7.4, y: -0.2, z: 0), color: 0x39c5cf),
        ]
    }
}

// MARK: - 模型结构

struct StructureCanvasView: View {
    @ObservedObject var model: StructureModel
    private var steps: [StructureStep] { StructureData.steps() }
    private var focus: Set<String> {
        steps.indices.contains(model.step) ? steps[model.step].focus : []
    }
    private func alpha(_ name: String) -> Double { focus.contains(name) ? 1 : 0.30 }

    var body: some View {
        Canvas3D(cubes: makeCubes(), labels: makeLabels(), lines: makeLines(),
                 defaultYaw: 0.16, defaultPitch: 0.24, fieldOfView: 42)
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
            FluxScene.cube("OUT", -3.4, 4.05, 0, sx: 2.1, sy: 0.26, sz: 2.1,
                           color: 0x39c5cf, opacity: alpha("STEM")),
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
        out.append(FluxScene.cube("TP", -0.7, 3.0, 0, sx: 1.1, sy: 0.4, sz: 0.8,
                                  color: 0x4ea1ff, opacity: alpha("TP")))
        out.append(FluxScene.cube("EP", 0.7, 3.0, 0, sx: 1.1, sy: 0.4, sz: 0.8,
                                  color: 0xf0a44a, opacity: alpha("EP")))
        out.append(FluxScene.cube("DP", 2.1, 3.0, 0, sx: 1.1, sy: 0.4, sz: 0.8,
                                  color: 0x57d977, opacity: alpha("DP")))
        return out
    }

    private func makeLabels() -> [Label3D] {
        [
            FluxScene.label("stem", "48 层主干", -3.4, 4.75, opacity: alpha("STEM"), size: 12),
            FluxScene.label("full", "9 层全注意力", -3.4, 2.75, color: 0x72b4ff,
                            opacity: alpha("STEM"), size: 10),
            FluxScene.label("emb", "embedding", -3.4, -4.75, opacity: alpha("EMB")),
            FluxScene.label("moe", "256 专家 · top-8", 2.65, 2.0, opacity: alpha("MOE"), size: 12),
            FluxScene.label("tp", "TP", -0.7, 3.55, color: 0x72b4ff, opacity: alpha("TP"), size: 10),
            FluxScene.label("ep", "EP", 0.7, 3.55, color: 0xf0a44a, opacity: alpha("EP"), size: 10),
            FluxScene.label("dp", "DP", 2.1, 3.55, color: 0x57d977, opacity: alpha("DP"), size: 10),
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
