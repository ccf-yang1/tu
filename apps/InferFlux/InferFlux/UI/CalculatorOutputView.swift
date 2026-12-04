import SwiftUI

struct CalculatorOutputView: View {
    @State private var p: OutputParams = ParamStore.load(OutputParams.self, key: "calc.output") ?? OutputParams()
    @State private var showFormula = false

    private var r: OutputResult { OutputCalc.compute(p) }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                hero
                chartCard
                hardwareCard
                modelCard
                workloadCard
                mtpCard
                breakdownCard
                rooflineCard
                memoryCard
                reverseCard
                formulaCard
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 30)
        }
        .background(DS.bg.ignoresSafeArea())
        .navigationTitle("输出吞吐")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button("恢复默认参数", role: .destructive) { p = OutputParams() }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .foregroundStyle(DS.text2)
                }
            }
        }
        .onChange(of: p) { v in ParamStore.save(v, key: "calc.output") }
        .keyboardDoneBar()
    }

    // MARK: 主结果

    private var hero: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("全系统输出吞吐")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(DS.text2)
                .padding(.bottom, 6)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Fmt.k(r.outThput))
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .foregroundStyle(DS.text)
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text("tok/s")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(DS.text2)
            }

            HStack(spacing: 7) {
                Text("B \(p.batch)")
                Text("·")
                Text("\(r.decodeSlots) 个实例")
                Text("·")
                Text(r.computeBound ? "算力瓶颈" : "带宽瓶颈")
                    .foregroundStyle(r.computeBound ? DS.amber : DS.green)
                if r.mtpK > 0 {
                    Text("·")
                    Text("MTP k=\(r.mtpK)")
                }
            }
            .font(.system(size: 11))
            .foregroundStyle(DS.text3)
            .padding(.top, 4)

            Divider().overlay(DS.line).padding(.vertical, 12)

            HStack(spacing: 0) {
                miniStat("有效 TPOT", Fmt.ms(r.tpotMs))
                line
                miniStat("step 墙钟", Fmt.ms(r.stepMs))
                line
                miniStat("单实例", Fmt.k(r.perInstThput) + " t/s")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: DS.rM, style: .continuous).fill(DS.panel)
                RoundedRectangle(cornerRadius: DS.rM, style: .continuous)
                    .fill(
                        LinearGradient(colors: [DS.cyan.opacity(0.10), .clear],
                                       startPoint: .topTrailing, endPoint: .center)
                    )
            }
        )
        .overlay(
            RoundedRectangle(cornerRadius: DS.rM, style: .continuous)
                .strokeBorder(DS.cyan.opacity(0.22), lineWidth: 1)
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
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 曲线

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("TPOT 随 batch 变化")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(DS.text)
                Spacer()
                Text("拐点 B≈\(r.kneeBatch >= 1 ? String(format: "%.0f", r.kneeBatch) : "<1")")
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(DS.amber)
            }
            LineChart(points: OutputCalc.tpotCurve(p, points: 32),
                      highlightX: Double(p.batch),
                      color: DS.cyan,
                      height: 128,
                      xLabel: { "B=" + String(format: "%.0f", $0) },
                      yLabel: { Fmt.ms($0) })
            Text("拐点前靠权重摊薄，TPOT 几乎不动；跨过 B* 后每步都要多读一份 KV，TPOT 随 batch 线性上涨。")
                .font(.system(size: 10.5))
                .foregroundStyle(DS.text3)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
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
            ParamRow(label: "专家并行 EP", hint: "只影响显存预算，不进带宽公式") {
                IntStepper(value: $p.ep, range: 1...64)
            }
            ParamRow(label: "Decode 实例数") {
                IntStepper(value: $p.numD, range: 1...16)
            }
        }
    }

    // MARK: 模型

    private var modelCard: some View {
        ParamCard(title: "模型") {
            ParamRow(label: "模型预设") {
                MenuPicker(options: ModelPreset.all.map { ($0.key, $0.label) }, selection: $p.modelKey)
            }
            SliderRow(label: "MBU（带宽利用率）", value: $p.mbu, range: 0.05...1, step: 0.01) {
                Fmt.pct($0)
            }
            SliderRow(label: "MFU（算力利用率）", value: $p.mfu, range: 0.05...1, step: 0.01) {
                Fmt.pct($0)
            }
        }
    }

    // MARK: 负载

    private var workloadCard: some View {
        ParamCard(title: "负载") {
            ParamRow(label: "输入长度", hint: "单位 token") {
                NumericField(value: $p.inputLen, width: 92, range: 16...4_000_000)
            }
            ParamRow(label: "输出长度", hint: "单位 token") {
                NumericField(value: $p.outputLen, width: 92, range: 1...131_072)
            }
            ParamRow(label: "批大小 B") {
                IntStepper(value: $p.batch, range: 1...1024)
            }
            SliderRow(label: "KV 显存占比", value: $p.kvFrac, range: 0.2...0.95, step: 0.01) {
                Fmt.pct($0)
            }
        }
    }

    // MARK: MTP

    private var mtpCard: some View {
        ParamCard(title: "投机解码（MTP）", note: "k=0 表示不启用") {
            ParamRow(label: "草稿位数 k") {
                IntStepper(value: $p.mtpK, range: 0...8)
            }
            if p.mtpK > 0 {
                SliderRow(label: "接受率 α", value: $p.acceptRate, range: 0...1, step: 0.01) {
                    Fmt.pct($0)
                }
                ParamRow(label: "实测 acceptLen", hint: "填了就用实测值覆盖几何链估算") {
                    NumericField(value: $p.acceptLenObs, width: 92, decimals: 2, range: 0...64)
                }
                MetricRow(label: "当前 acceptLen", value: String(format: "%.2f", r.acceptLen),
                          tint: DS.amber)
            }
        }
    }

    // MARK: 分解

    private var breakdownCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("一个 step 的时间")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(DS.text)
                Spacer()
                Text(Fmt.ms(r.stepMs))
                    .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(DS.green)
            }

            LegendBar(segments: [
                .init(label: "GEMM 相", value: r.gemmMs, color: DS.accent),
                .init(label: "Attention 相", value: r.attnMs, color: DS.cyan),
            ])

            Divider().overlay(DS.line)

            VStack(spacing: 9) {
                phaseRow("GEMM 相", mem: r.gemmMemMs, comp: r.gemmCompMs,
                         winner: r.gemmCompMs > r.gemmMemMs ? "算力" : "带宽")
                phaseRow("Attention 相", mem: r.attnMemMs, comp: r.attnCompMs,
                         winner: r.attnCompMs > r.attnMemMs ? "算力" : "带宽")
            }

            VStack(spacing: 8) {
                MetricRow(label: "每步 query 位", value: "\(r.q) × B\(r.B) = \(Fmt.k(r.tokPerStep))")
                MetricRow(label: "每步读字节", value: Fmt.bytes(r.bytesPerStep))
                MetricRow(label: "批 KV 总量", value: Fmt.bytes(r.kvBytes))
            }
        }
        .card(padding: 14)
    }

    private func phaseRow(_ name: String, mem: Double, comp: Double, winner: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(name)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(DS.text2)
                Spacer()
                Text("受限于\(winner)")
                    .font(.system(size: 10))
                    .foregroundStyle(winner == "算力" ? DS.amber : DS.green)
            }
            HStack(spacing: 10) {
                tinyBar("带宽", mem, max(mem, comp), DS.cyan)
                tinyBar("算力", comp, max(mem, comp), DS.accent)
            }
        }
    }

    private func tinyBar(_ label: String, _ value: Double, _ maxValue: Double, _ color: Color) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.system(size: 9.5))
                .foregroundStyle(DS.text3)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(DS.panel3)
                    Capsule()
                        .fill(color)
                        .frame(width: max(2, geo.size.width * CGFloat(min(1, value / max(maxValue, 1e-9)))))
                }
            }
            .frame(height: 5)
            Text(Fmt.ms(value))
                .font(.system(size: 9.5, design: .monospaced))
                .foregroundStyle(DS.text2)
                .frame(width: 52, alignment: .trailing)
        }
    }

    // MARK: Roofline

    private var rooflineCard: some View {
        let kvBound = Double(p.batch) > r.kneeBatch
        return VStack(alignment: .leading, spacing: 11) {
            Text("带宽拐点")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(DS.text)

            HStack(spacing: 0) {
                kvStat("权重字节", Fmt.bytes(r.weightBytes))
                line
                kvStat("单请求 KV", Fmt.bytes(r.kvBytesPerReq))
                line
                kvStat("拐点 B*", r.kneeBatch >= 1 ? String(format: "%.0f", r.kneeBatch) : "<1")
            }

            callout(kvBound
                    ? "当前 B 已越过拐点，处在 KV 瓶颈区：继续加 batch，TPOT 线性上升，单实例吞吐接近饱和。"
                    : "当前 B 在拐点以内，处在权重瓶颈区：TPOT 近乎常数，加 batch 几乎线性提升吞吐。",
                    tint: kvBound ? DS.amber : DS.green)

            Text("长上下文会把 B* 往小推——单请求 KV 变大，更早进入 KV 瓶颈。")
                .font(.system(size: 10.5))
                .foregroundStyle(DS.text3)
        }
        .card(padding: 14)
    }

    private func kvStat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(DS.text3)
            Text(value)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(DS.text)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 显存

    private var memoryCard: some View {
        let fits = Double(p.batch) <= r.maxBatch
        return VStack(alignment: .leading, spacing: 11) {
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
                kvStat("最大批", String(format: "%.0f", r.maxBatch))
                line
                kvStat("每 token", String(format: "%.1f KB", r.cell / 1024))
            }
            if !fits {
                callout("按当前平均上下文，这张卡最多只能容 \(String(format: "%.0f", r.maxBatch)) 个请求，B 要往下调。", tint: DS.red)
            }
        }
        .card(padding: 14)
    }

    // MARK: 反推

    private var reverseCard: some View {
        ParamCard(title: "MBU 反推", note: "可选") {
            ParamRow(label: "实测 TPOT", hint: "单位 ms") {
                NumericField(value: $p.obsTpot, width: 92, decimals: 1, range: 0...100_000)
            }
            ParamRow(label: "实测输出吞吐", hint: "全系统 tok/s") {
                NumericField(value: $p.obsOut, width: 92, range: 0...100_000_000)
            }

            if p.obsTpot > 0 || p.obsOut > 0 {
                Divider().overlay(DS.line)
                if p.obsTpot > 0 {
                    MetricRow(label: "由 TPOT 反推 MBU", value: Fmt.pct(r.mbuObs),
                              tint: r.mbuObs < 0.5 ? DS.amber : DS.green)
                }
                if p.obsOut > 0 {
                    MetricRow(label: "由吞吐反推 MBU", value: Fmt.pct(r.mbuObsOut),
                              tint: r.mbuObsOut < 0.5 ? DS.amber : DS.green)
                    MetricRow(label: "反解 step", value: Fmt.ms(r.obsStepFromOut))
                }
                if p.obsOut > 0 && r.obsStepFromOut > r.stepMs * 2 {
                    callout("反解出的 step 远大于理论值，多半不是带宽没打满，而是平均在跑的 batch 远小于 B（被 prefill 饿着、排队或到达不均）。", tint: DS.amber)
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
                    formulaBlock("① 两相 roofline", "step = GEMM 相 + Attention 相，每相取 max(带宽时间, 算力时间)")
                    formulaBlock("② GEMM 相", "带宽：读权重 \(Fmt.bytes(r.weightBytes)) ÷ (\(String(format: "%.2f", GPUPreset.named(p.gpuKey).bwTBs))TB/s × TP\(p.tp) × MBU) = \(Fmt.ms(r.gemmMemMs))\n算力：2N × \(Fmt.k(r.tokPerStep)) ÷ 峰值 = \(Fmt.ms(r.gemmCompMs))")
                    formulaBlock("③ Attention 相", "带宽：读整批 KV \(Fmt.bytes(r.kvBytes)) = \(Fmt.ms(r.attnMemMs))\n算力：4 × qHeads × headDim × 层数 × ctx × tokPerStep = \(Fmt.ms(r.attnCompMs))")
                    formulaBlock("④ 有效 TPOT", "step \(Fmt.ms(r.stepMs)) ÷ acceptLen \(String(format: "%.2f", r.acceptLen)) = \(Fmt.ms(r.tpotMs))")
                    formulaBlock("⑤ 吞吐", "B × acceptLen ÷ step × 实例数 \(r.decodeSlots) = \(Fmt.k(r.outThput)) tok/s")
                    Text("MTP 每请求带 k+1 个 query 位，KV 只读一遍但算力随 q 放大——大 batch、长上下文、大 k 会把它翻成算力瓶颈。未计入首 token、调度采样与草稿被拒的浪费。")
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
                .foregroundStyle(DS.cyan)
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
