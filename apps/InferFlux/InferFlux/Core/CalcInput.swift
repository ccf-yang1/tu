import Foundation

// MARK: - 输入吞吐（prefill）

struct InputParams : Codable, Equatable {
    var gpuKey = "h200"
    var modelKey = "mimo_v25"
    var tp = 1
    var dp = 1
    var ep = 1
    var numP = 1
    var mfu = 0.4
    var inputLen = 4096.0
    var hitRate = 0.9
    var chunkSize = 8192.0
    var kvFrac = 0.8
    /// nil 表示跟随模型预设的 SWA 窗口；0 表示关闭窗口（SWA 层也看全上下文）
    var swaWindow: Double? = nil
    var obsThput = 0.0
}

struct InputResult {
    var prefillTokPerSec = 0.0
    var gemmMs = 0.0
    var attnMs = 0.0
    var attnMsFull = 0.0
    var attnMsSwa = 0.0
    var prefillMs = 0.0
    var computeThput = 0.0
    var inputThput = 0.0
    var slots = 0
    var kvBudgetGB = 0.0
    var cell = 0.0
    var maxTok = 0.0
    var maxReq = 0.0
    var uncached = 0.0
    var cached = 0.0
    var avgCtx = 0.0
    var swaCtx = 0.0
    var swaWindow = 0.0
    var fullLayers = 0
    var swaLayers = 0
    var mfuGemm = Double.nan
    var mfuTotal = Double.nan
    var util = Double.nan
    var peak = 0.0
    var activeParams = 0.0
    var attnFlopsPerTokTok = 0.0
}

enum InputCalc {

    static func compute(_ p: InputParams) -> InputResult {
        let gpu = GPUPreset.named(p.gpuKey)
        let m = ModelPreset.named(p.modelKey)
        let tp = Double(max(1, p.tp))
        let dp = Double(max(1, p.dp))
        let ep = Double(max(1, p.ep))
        let numP = Double(max(1, p.numP))

        var r = InputResult()
        let peak = gpu.tflops * 1e12 * tp
        let activeParams = m.activeB * 1e9
        let inputLen = max(1, p.inputLen)
        let hit = min(1, max(0, p.hitRate))
        let uncached = inputLen * (1 - hit)
        let cached = inputLen * hit

        // GEMM：2N FLOPs / token
        let prefillTokPerSec = peak * p.mfu / (2 * activeParams)
        let gemmMs = uncached / prefillTokPerSec * 1000

        // Attention：全注意力层看整段前缀，SWA 层按窗口封顶
        let fullLayers = m.hybrid ? m.fullLayers : m.layers
        let swaLayers = m.hybrid ? (m.layers - m.fullLayers) : 0
        let swaWindow = p.swaWindow ?? Double(m.swaWindow ?? 0)

        let flopsPerLayerTokTok = 4.0 * Double(m.qHeads) * Double(m.headDim)
        let attnMsCoefFull = flopsPerLayerTokTok * Double(fullLayers) / (peak * p.mfu) * 1000
        let attnMsCoefSwa = flopsPerLayerTokTok * Double(swaLayers) / (peak * p.mfu) * 1000
        let avgCtx = cached + uncached / 2
        let swaCtx = swaWindow > 0 ? min(swaWindow, avgCtx) : avgCtx
        let attnMsFull = attnMsCoefFull * uncached * avgCtx
        let attnMsSwa = attnMsCoefSwa * uncached * swaCtx
        let attnMs = attnMsFull + attnMsSwa

        let prefillMs = gemmMs + attnMs
        let slots = Int(numP * dp)
        let computeThput = uncached / max(1e-9, prefillMs / 1000) * Double(slots)
        let inputThput = computeThput / max(1e-9, 1 - hit)

        // 显存：TP 切权重 + EP 切专家，每卡腾出 HBM 给 KV
        let kvBudgetGB = gpu.hbm * tp * ep * p.kvFrac
        let cell = m.cellSize
        let maxTok = kvBudgetGB * pow(2.0, 30.0) / cell
        let maxReq = maxTok / inputLen

        r.prefillTokPerSec = prefillTokPerSec
        r.gemmMs = gemmMs
        r.attnMs = attnMs
        r.attnMsFull = attnMsFull
        r.attnMsSwa = attnMsSwa
        r.prefillMs = prefillMs
        r.computeThput = computeThput
        r.inputThput = inputThput
        r.slots = slots
        r.kvBudgetGB = kvBudgetGB
        r.cell = cell
        r.maxTok = maxTok
        r.maxReq = maxReq
        r.uncached = uncached
        r.cached = cached
        r.avgCtx = avgCtx
        r.swaCtx = swaCtx
        r.swaWindow = swaWindow
        r.fullLayers = fullLayers
        r.swaLayers = swaLayers
        r.peak = peak
        r.activeParams = activeParams
        r.attnFlopsPerTokTok = flopsPerLayerTokTok * Double(fullLayers)

        if p.obsThput > 0 {
            let obsUncached = p.obsThput * (1 - hit) / Double(max(1, slots))
            r.mfuGemm = 2 * activeParams * obsUncached / peak
            let totalFlopsPerTok = 2 * activeParams + r.attnFlopsPerTokTok * avgCtx
            r.mfuTotal = totalFlopsPerTok * obsUncached / peak
            r.util = p.obsThput / max(1e-9, inputThput)
        }
        return r
    }

    /// 吞吐随输入长度的变化，用于画曲线。固定其余参数，只扫 inputLen。
    static func curve(_ p: InputParams, points: Int = 40) -> [(x: Double, y: Double)] {
        var out: [(Double, Double)] = []
        let lo = max(64.0, p.inputLen * 0.05)
        let hi = p.inputLen * 2.0
        guard points > 1, hi > lo else { return out }
        for i in 0..<points {
            let t = Double(i) / Double(points - 1)
            let len = lo * pow(hi / lo, t)   // 对数分布，短上下文不至于挤在一起
            var q = p
            q.inputLen = len
            let r = compute(q)
            out.append((x: len, y: r.inputThput))
        }
        return out
    }
}
