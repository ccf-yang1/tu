import SwiftUI

enum ParamStore {
    static func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    static func save<T: Encodable>(_ value: T, key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}

// MARK: - 输入吞吐

struct CalculatorInputView: View {
    @State private var p: InputParams = ParamStore.load(InputParams.self, key: "calc.input") ?? InputParams()
    @State private var showFormula = false

    private var r: InputResult { InputCalc.compute(p) }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                hero
                chartCard
                hardwareCard
                modelCard
                workloadCard
                breakdownCard
                memoryCard
                reverseCard
                formulaCard
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 30)
        }
        .background(DS.bg.ignoresSafeArea())
        .navigationTitle("输入吞吐")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button("恢复默认参数", role: .destructive) {
                        p = InputParams()
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .foregroundStyle(DS.text2)
                }
            }
        }
        .onChange(of: p) { v in ParamStore.save(v, key: "calc.input") }
        .keyboardDoneBar()
    }

    // MARK: 主结果

    private var hero: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("理论峰值输入吞吐")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(DS.text2)
                .padding(.bottom, 6)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Fmt.k(r.inputThput))
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .foregroundStyle(DS.text)
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text("tok/s")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(DS.text2)
            }

            Text("命中率 \(Int(p.hitRate * 100))% · 输入 \(Fmt.tokens(p.inputLen)) tok · \(p.numP)×DP\(p.dp) 槽并发")
                .font(.system(size: 11))
                .foregroundStyle(DS.text3)
                .padding(.top, 4)

            Divider().overlay(DS.line).padding(.vertical, 12)

            HStack(spacing: 0) {
                miniStat("prefill 单请求", Fmt.ms(r.prefillMs))
                line
                miniStat("单实例上限", Fmt.k(r.prefillTokPerSec) + " t/s")
                line
                miniStat("并发槽", "\(r.slots)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: DS.rM, style: .continuous).fill(DS.panel)
                RoundedRectangle(cornerRadius: DS.rM, style: .continuous)
                    .fill(
                        LinearGradient(colors: [DS.accent.opacity(0.10), .clear],
                                       startPoint: .topTrailing, endPoint: .center)
                    )
            }
        )
        .overlay(
            RoundedRectangle(cornerRadius: DS.rM, style: .continuous)
                .strokeBorder(DS.accent.opacity(0.22), lineWidth: 1)
        )
    }

    private var line: some View {
        Rectangle().fill(DS.line).frame(width: 1, height: 26)
    }

    private func miniStat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 10.5))
                .foregroundStyle(DS.text3)
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundStyle(DS.text)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 曲线

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("吞吐随输入长度变化")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(DS.text)
                Spacer()
                Text("其余参数不变")
                    .font(.system(size: 10.5))
                    .foregroundStyle(DS.text3)
            }
            LineChart(points: InputCalc.curve(p, points: 34),
                      highlightX: p.inputLen,
                      color: DS.accent,
                      height: 128,
                      xLabel: { Fmt.tokens($0) },
                      yLabel: { Fmt.k($0) })
            Text("上下文越长，attention 的 O(ctx) 项越重，吞吐下滑；命中率越快掉，下滑越陡。")
                .font(.system(size: 10.5))
                .foregroundStyle(DS.text3)
                .lineSpacing(2)
        }
        .card(padding: 14)
    }

    // MARK: 硬件

    private var hardwareCard: some View {
        ParamCard(title: "硬件") {
            ParamRow(label: "GPU 型号") {
                MenuPicker(options: GPUPreset.all.map { ($0.key, $0.label) }, selection: $p.gpuKey)
            }
            ParamRow(label: "张量并行 TP") {
                IntStepper(value: $p.tp, range: 1...64)
            }
            ParamRow(label: "数据并行 DP") {
                IntStepper(value: $p.dp, range: 1...64)
            }
            ParamRow(label: "专家并行 EP", hint: "只影响显存预算，不进算力公式") {
                IntStepper(value: $p.ep, range: 1...64)
            }
            ParamRow(label: "Prefill 实例数") {
                IntStepper(value: $p.numP, range: 1...16)
            }
        }
    }

    // MARK: 模型

    private var modelCard: some View {
        ParamCard(title: "模型") {
            ParamRow(label: "模型预设") {
                MenuPicker(options: ModelPreset.all.map { ($0.key, $0.label) }, selection: $p.modelKey)
            }
            SliderRow(label: "MFU", value: $p.mfu, range: 0.05...1, step: 0.01) {
                Fmt.pct($0)
            }
            ParamRow(label: "SWA 窗口", hint: "滑窗层每个 token 能看到的 KV 上限；关闭 = 纯全注意力") {
                MenuPicker(
                    options: [
                        (-1.0, "跟随模型"),
                        (0.0, "关闭"),
                        (128.0, "128"),
                        (512.0, "512"),
                        (1024.0, "1K"),
                        (2048.0, "2K"),
                        (4096.0, "4K"),
                    ],
                    selection: Binding(
                        get: { p.swaWindow ?? -1 },
                        set: { p.swaWindow = $0 < 0 ? nil : $0 }
                    )
                )
            }
        }
    }

    // MARK: 负载

    private var workloadCard: some View {
        ParamCard(title: "负载") {
            ParamRow(label: "输入长度", hint: "单位 token") {
                NumericField(value: $p.inputLen, width: 92, range: 16...4_000_000)
            }
            SliderRow(label: "缓存命中率", value: $p.hitRate, range: 0...0.99, step: 0.01) {
                Fmt.pct($0)
            }
            ParamRow(label: "Chunk Prefill 大小", hint: "影响管线化，本版用总时间近似") {
                MenuPicker(
                    options: [(1024.0, "1K"), (2048.0, "2K"), (4096.0, "4K"),
                              (8192.0, "8K"), (16384.0, "16K"), (32768.0, "32K")],
                    selection: $p.chunkSize
                )
            }
            SliderRow(label: "KV 显存占比", value: $p.kvFrac, range: 0.2...0.95, step: 0.01) {
                Fmt.pct($0)
            }
        }
    }

    // MARK: 分解

    private var breakdownCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("prefill 时间分解")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(DS.text)
                Spacer()
                Text(Fmt.ms(r.prefillMs))
                    .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(DS.green)
            }

            LegendBar(segments: [
                .init(label: "GEMM（权重矩阵乘）", value: r.gemmMs, color: DS.accent),
                .init(label: "Attention（全注意力层）", value: r.attnMsFull, color: DS.cyan),
                .init(label: "Attention（SWA 层）", value: r.attnMsSwa, color: DS.purple),
            ])

            Divider().overlay(DS.line)

            VStack(spacing: 8) {
                MetricRow(label: "uncached token", value: Fmt.k(r.uncached))
                MetricRow(label: "平均上下文", value: Fmt.k(r.avgCtx) + " tok")
                MetricRow(label: "单实例 prefill 上限", value: Fmt.k(r.prefillTokPerSec) + " tok/s")
                MetricRow(label: "计算吞吐（uncached）", value: Fmt.k(r.computeThput) + " tok/s")
            }

            if r.attnMs > r.gemmMs * 0.5 {
                callout("Attention 已占到 prefill 的 \(Fmt.pct(r.attnMs / max(r.prefillMs, 1e-9)))。长上下文场景下，它不再是可忽略项。",
                        tint: DS.amber)
            }
        }
        .card(padding: 14)
    }

    // MARK: 显存

    private var memoryCard: some View {
        let fits = p.inputLen <= r.maxTok
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("显存可行性")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(DS.text)
                Spacer()
                Text(fits ? "装得下" : "超预算")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(fits ? DS.green : DS.red)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill((fits ? DS.green : DS.red).opacity(0.13))
                    )
            }

            HStack(spacing: 0) {
                kvStat("KV 预算", Fmt.gb(r.kvBudgetGB))
                line
                kvStat("每 token", String(format: "%.1f KB", r.cell / 1024))
                line
                kvStat("最大 token", Fmt.k(r.maxTok))
            }

            Text("预算 = HBM \(String(format: "%.0f", GPUPreset.named(p.gpuKey).hbm))G × TP\(p.tp) × EP\(p.ep) × \(Fmt.pct(p.kvFrac))；单请求 \(Fmt.k(p.inputLen)) tok 占 KV 的 \(Fmt.pct(min(1, p.inputLen / max(1, r.maxTok))))。")
                .font(.system(size: 10.5))
                .foregroundStyle(DS.text3)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card(padding: 14)
    }

    private func kvStat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(DS.text3)
            Text(value)
                .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(DS.text)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 反推

    private var reverseCard: some View {
        ParamCard(title: "MFU 反推", note: "可选") {
            ParamRow(label: "实测输入吞吐", hint: "填入线上实测值，反推真实 MFU；留空不反推") {
                NumericField(value: $p.obsThput, width: 96, range: 0...100_000_000)
            }
            if p.obsThput > 0 {
                VStack(spacing: 8) {
                    MetricRow(label: "GEMM MFU", value: Fmt.pct(r.mfuGemm),
                              tint: r.mfuGemm > 1 ? DS.amber : DS.purple)
                    MetricRow(label: "Total MFU（含 attention）", value: Fmt.pct(r.mfuTotal),
                              tint: r.mfuTotal > 1 ? DS.amber : DS.purple)
                    MetricRow(label: "prefill 利用率", value: Fmt.pct(r.util),
                              tint: r.util < 0.5 ? DS.amber : DS.green)
                }
                if r.util < 0.5 {
                    callout("实测只跑到理论峰值的 \(Fmt.pct(r.util))。瓶颈通常不在 prefill GEMM，而在 decode 排队、KV 传输或负载不均。", tint: DS.amber)
                }
                if r.mfuGemm > 1 {
                    callout("GEMM MFU 超过 100%：说明实测吞吐高于纯 GEMM 上限，多半是命中率、并发或 TP 的假设偏低。", tint: DS.red)
                }
            }
        }
    }

    // MARK: 公式

    private var formulaCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { showFormula.toggle() }
            } label: {
                HStack {
                    Text("怎么算出来的")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(DS.text)
                    Spacer()
                    Image(systemName: showFormula ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(DS.text3)
                }
            }
            .buttonStyle(.plain)

            if showFormula {
                VStack(alignment: .leading, spacing: 14) {
                    formulaBlock("① 有效算力", "峰值 × MFU = \(String(format: "%.0f", GPUPreset.named(p.gpuKey).tflops)) TFLOPS × TP\(p.tp) × \(Fmt.pct(p.mfu)) = \(Fmt.num(r.peak * p.mfu / 1e12)) TFLOP/s")
                    formulaBlock("② prefill 上限", "有效算力 ÷ 2N = \(Fmt.num(r.peak * p.mfu / 1e12))T ÷ (2 × \(String(format: "%.1f", ModelPreset.named(p.modelKey).activeB))B) = \(Fmt.k(r.prefillTokPerSec)) tok/s")
                    formulaBlock("③ GEMM 时间", "uncached \(Fmt.k(r.uncached)) ÷ 上限 \(Fmt.k(r.prefillTokPerSec)) = \(Fmt.ms(r.gemmMs))")
                    formulaBlock("④ Attention 时间", "4 × qHeads × headDim × 层数 × uncached × ctx ÷ 有效算力\n全注意力层 \(r.fullLayers) 层用平均上下文，SWA \(r.swaLayers) 层用 min(窗口, ctx)")
                    formulaBlock("⑤ 吞吐", "uncached ÷ prefill 时间 × 槽数 \(r.slots) ÷ (1 − 命中率) = \(Fmt.k(r.inputThput)) tok/s")
                    Text("2N 只算权重矩阵乘。RMSNorm、激活、RoPE 这类非 GEMM 算子受显存带宽约束，开销藏在 MFU 偏低里——这也是实测 MFU 通常只有 0.3~0.5 的原因。")
                        .font(.system(size: 10.5))
                        .foregroundStyle(DS.text3)
                        .lineSpacing(2.5)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 14)
            }
        }
        .card(padding: 14)
    }

    private func formulaBlock(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(DS.accent)
            Text(body)
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(DS.text2)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func callout(_ text: String, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Rectangle()
                .fill(tint)
                .frame(width: 2.5)
                .cornerRadius(2)
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(DS.text2)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 2)
    }
}
