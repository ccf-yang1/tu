import Foundation

// MARK: - 输出吞吐（decode）

struct OutputParams : Codable, Equatable {
    var gpuKey = "h200"
    var modelKey = "mimo_v25"
    var tp = 1
    var dp = 1
    var ep = 1
    var numD = 1
    var mbu = 0.6
    var mfu = 0.4
    var inputLen = 4096.0
    var outputLen = 256.0
    var batch = 32
    var kvFrac = 0.8
    var mtpK = 0
    var acceptRate = 0.7
    var acceptLenObs = 0.0
    var obsTpot = 0.0
    var obsOut = 0.0
}

struct OutputResult {
    var bw = 0.0
    var peak = 0.0
    var weightBytes = 0.0
    var mtpHeadBytes = 0.0
    var gemmMemBytes = 0.0
    var cell = 0.0
    var avgCtx = 0.0
    var kvBytesPerReq = 0.0
    var kvBytes = 0.0
    var bytesPerStep = 0.0
    var gemmMemMs = 0.0
    var gemmCompMs = 0.0
    var gemmMs = 0.0
    var attnMemMs = 0.0
    var attnCompMs = 0.0
    var attnMs = 0.0
    var stepMs = 0.0
    var computeBound = false
    var tpotMs = 0.0
    var perInstThput = 0.0
    var decodeSlots = 0
    var outThput = 0.0
    var kneeBatch = 0.0
    var kvBudgetGB = 0.0
    var maxTok = 0.0
    var maxBatch = 0.0
    var B = 0
    var q = 1
    var tokPerStep = 0.0
    var mbuObs = Double.nan
    var mbuObsOut = Double.nan
    var obsStepFromOut = Double.nan
    var activeParams = 0.0
    var acceptLen = 1.0
    var acceptLenTheory = 1.0
    var mtpK = 0
    var acceptRate = 0.0
}

enum OutputCalc {

    static func compute(_ p: OutputParams) -> OutputResult {
        let gpu = GPUPreset.named(p.gpuKey)
        let m = ModelPreset.named(p.modelKey)
        let tp = Double(max(1, p.tp))
        let dp = Double(max(1, p.dp))
        let ep = Double(max(1, p.ep))
        let B = Double(max(1, p.batch))

        var r = OutputResult()
        let bw = gpu.bwTBs * 1e12 * tp
        let activeParams = m.activeB * 1e9
        let peak = gpu.tflops * 1e12 * tp
        let cell = m.cellSize
        let avgCtx = max(1, p.inputLen) + max(0, p.outputLen) / 2
        let kvBytesPerReq = avgCtx * cell
        let kvBytes = B * kvBytesPerReq

        // MTP：verify step 内每请求处理 k+1 个 query 位
        let k = max(0, p.mtpK)
        let a = min(1, max(0, p.acceptRate))
        let acceptLenTheory: Double = {
            if k == 0 { return 1 }
            if a >= 1 { return Double(k + 1) }
            return (1 - pow(a, Double(k + 1))) / (1 - a)
        }()
        let acceptLen = p.acceptLenObs >= 1 ? p.acceptLenObs : acceptLenTheory
        let q = Double(k + 1)
        let tokPerStep = B * q

        // MTP 草稿头：每个模块按 1 层 transformer 粗估
        let mtpHeadBytes = Double(k) * (activeParams / Double(m.layers)) * m.dtypeBytes
        let weightBytes = activeParams * m.dtypeBytes
        let gemmMemBytes = weightBytes + mtpHeadBytes
        let bytesPerStep = gemmMemBytes + kvBytes

        // ① GEMM 相 roofline
        let mbu = max(0.01, min(1, p.mbu))
        let mfu = max(0.01, min(1, p.mfu))
        let gemmMemMs = gemmMemBytes / (bw * mbu) * 1000
        let gemmCompMs = 2 * activeParams * tokPerStep / (peak * mfu) * 1000
        let gemmMs = max(gemmMemMs, gemmCompMs)

        // ② Attention 相
        let fullLayers = m.hybrid ? m.fullLayers : m.layers
        let swaLayers = m.hybrid ? (m.layers - m.fullLayers) : 0
        let swaWindow = Double(m.swaWindow ?? 0)
        let swaCtx = swaWindow > 0 ? min(swaWindow, avgCtx) : avgCtx
        let flopsPerLayerTokTok = 4.0 * Double(m.qHeads) * Double(m.headDim)
        let attnFlops = flopsPerLayerTokTok
            * (Double(fullLayers) * avgCtx + Double(swaLayers) * swaCtx)
            * tokPerStep
        let attnMemMs = kvBytes / (bw * mbu) * 1000
        let attnCompMs = attnFlops / (peak * mfu) * 1000
        let attnMs = max(attnMemMs, attnCompMs)

        let stepMs = gemmMs + attnMs
        let computeBound = (gemmCompMs > gemmMemMs) || (attnCompMs > attnMemMs)
        let tpotMs = stepMs / max(0.01, acceptLen)
        let perInstThput = B * acceptLen / max(1e-9, stepMs / 1000)
        let decodeSlots = Int(Double(max(1, p.numD)) * dp)
        let outThput = perInstThput * Double(decodeSlots)

        // roofline 拐点：读权重 == 读 KV
        let kneeBatch = weightBytes / max(1e-9, kvBytesPerReq)

        let kvBudgetGB = gpu.hbm * tp * ep * p.kvFrac
        let maxTok = kvBudgetGB * pow(2.0, 30.0) / cell
        let maxBatch = maxTok / max(1, avgCtx)

        if p.obsTpot > 0 {
            let obsStepMs = p.obsTpot * acceptLen
            let obsBw = bytesPerStep / max(1e-9, obsStepMs / 1000)
            r.mbuObs = obsBw / bw
        }
        if p.obsOut > 0 {
            let perInstObs = p.obsOut / Double(max(1, decodeSlots))
            let obsStepFromOut = B * acceptLen / max(1e-9, perInstObs) * 1000
            let obsBw = bytesPerStep / max(1e-9, obsStepFromOut / 1000)
            r.mbuObsOut = obsBw / bw
            r.obsStepFromOut = obsStepFromOut
        }

        r.bw = bw
        r.peak = peak
        r.weightBytes = weightBytes
        r.mtpHeadBytes = mtpHeadBytes
        r.gemmMemBytes = gemmMemBytes
        r.cell = cell
        r.avgCtx = avgCtx
        r.kvBytesPerReq = kvBytesPerReq
        r.kvBytes = kvBytes
        r.bytesPerStep = bytesPerStep
        r.gemmMemMs = gemmMemMs
        r.gemmCompMs = gemmCompMs
        r.gemmMs = gemmMs
        r.attnMemMs = attnMemMs
        r.attnCompMs = attnCompMs
        r.attnMs = attnMs
        r.stepMs = stepMs
        r.computeBound = computeBound
        r.tpotMs = tpotMs
        r.perInstThput = perInstThput
        r.decodeSlots = decodeSlots
        r.outThput = outThput
        r.kneeBatch = kneeBatch
        r.kvBudgetGB = kvBudgetGB
        r.maxTok = maxTok
        r.maxBatch = maxBatch
        r.B = Int(B)
        r.q = k + 1
        r.tokPerStep = tokPerStep
        r.activeParams = activeParams
        r.acceptLen = acceptLen
        r.acceptLenTheory = acceptLenTheory
        r.mtpK = k
        r.acceptRate = a
        return r
    }

    /// TPOT 随 batch 的变化，用来看拐点。
    static func tpotCurve(_ p: OutputParams, points: Int = 36) -> [(x: Double, y: Double)] {
        var out: [(Double, Double)] = []
        let lo = 1.0
        let hi = Double(max(64, p.batch * 4))
        guard points > 1 else { return out }
        for i in 0..<points {
            let t = Double(i) / Double(points - 1)
            let b = lo * pow(hi / lo, t)
            var q = p
            q.batch = max(1, Int(b.rounded()))
            let r = compute(q)
            out.append((x: Double(q.batch), y: r.tpotMs))
        }
        return out
    }
}
