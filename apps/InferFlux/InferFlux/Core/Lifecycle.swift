import Foundation

// MARK: - 请求生命周期

struct LifecycleStep: Identifiable {
    let id = UUID()
    let name: String
    let detail: String
    /// 这一步要点亮的节点名，其余压到 24% 透明度
    let focus: Set<String>
}

/// 与原网页 transformer-3d.html 对齐：两层楼（prefill / decode·verify），
/// 每层 13 个子步 = 输入 + 10 个内层 + head + draft，共 26 步。
/// 节点名 P0_* 属于 prefill 楼，P1_* 属于 decode 楼；两楼的 10 个内层是
/// 同一个目标 transformer 层被复用，所以描述相同、楼标不同。
enum LifecycleData {

    static let prefillTokens = (0..<4).map { "T\($0)" }
    static let kvBlocks = (0..<3).map { "KV\($0)" }

    /// 10 个内层子步的名字
    private static let innerNames = [
        "输入投影", "分组共享", "打分 QKᵀ", "Softmax", "加权求和 ×V",
        "输出投影 o_proj", "残差①", "MLP/MoE 上投影", "MLP/MoE 下投影", "残差② → 层输出",
    ]

    /// 10 个内层子步的说明（对齐网页 INNER / XDESC）
    private static let innerDesc = [
        "输入 X 乘 W_Q/W_K/W_V 得到 Q/K/V。GQA 里 Q 有 H_q 个头，K/V 只有 H_kv 个头（H_kv < H_q）。",
        "H_q 个 Query 头分成 H_kv 组，组内所有 Q 头共享同一个 K/V 头——这是 GQA 省显存的关键。",
        "每个 Q 头与所属组的 K 头点积，得到 seq × seq 的分数矩阵，再除以 √d_k。",
        "对分数矩阵按行做 softmax，得到归一化的注意力权重（每行和为 1）。",
        "注意力权重乘组内共享的 V 头，得到每个 Q 头的上下文 context = Σ w·V。",
        "拼接所有 Q 头的 context，乘 W_O（行并行）投回 hidden。TP>1 时各卡部分和经一次 AllReduce。",
        "注意力输出加回输入 X（残差连接），这是 Transformer 层的第一个 add。",
        "稠密 MLP 用 gate_up_proj 升到 inter 再 SiluAndMul；MoE 先过 gate 选 top-k 专家，EP 下经 all-to-all 派发。",
        "down_proj 把 inter 投回 hidden；MoE 下各专家结果按 router 概率加权求和，shared expert 无条件相加。",
        "MLP/MoE 输出加回残差①，得到这一层的输出 hidden。真实模型会堆叠很多这样的层。",
    ]

    static func steps() -> [LifecycleStep] {
        var out: [LifecycleStep] = []

        // ---------- 第 1 层楼：Prefill（整段 prompt 一次并行） ----------
        let f = "P0"
        let floorTag = "（① Prefill）"
        out.append(.init(
            name: "01 · Prompt 输入 → X" + floorTag,
            detail: "一条请求进来：一段 prompt（token id）。先过目标主模型的 embed_tokens（vocab×hidden 查表）变成向量 X，再对整段 prompt 跑一次完整前向（prefill）。此时 KV 缓存为空，draft/MTP 还没登场。",
            focus: Set([f + "_IN", "REQ", "TP"])))
        for i in 0..<10 {
            out.append(.init(
                name: "\(String(format: "%02d", i + 2)) · \(innerNames[i])" + floorTag,
                detail: innerDesc[i],
                focus: Set([f + "_" + String(i), "PREFILL_BASE"] + (i == 2 || i == 3 || i == 4 ? kvBlocks : []))))
        }
        out.append(.init(
            name: "12 · lm_head → 采样出 bonus(金)" + floorTag,
            detail: "层输出还只是 hidden。取最后一个位置的 hidden 过最终 RMSNorm，乘 lm_head（hidden×vocab，与 embed_tokens 共享权重）得到 logits；采样（argmax / top-p）得到第 1 个 token id——这就是 bonus（金色锚点）。",
            focus: Set([f + "_HEAD", "P0_OUT"])))
        out.append(.init(
            name: "13 · draft 起草 → 输出候选块" + floorTag,
            detail: "MTP（物理上只有 1 个 block，权重共享）从金色 bonus 出发递归起草 n-1 个蓝色 draft token，拼成候选块 [金 + 蓝×(n-1)]。这一层楼的候选块会向下流到 Decode 楼作输入。",
            focus: Set([f + "_DRAFT", "P0_OUT", "SPEC"])))

        // ---------- 第 2 层楼：Decode（自循环，逐块验证） ----------
        let g = "P1"
        let floorTag2 = "（② Decode·验证）"
        out.append(.init(
            name: "14 · 上层候选块 → embed → X" + floorTag2,
            detail: "关键联系：上层输出的候选块 [金 bonus, 蓝 draft×(n-1)]（token id）就是这一层的输入。先过 embed_tokens 变成 X，再对整块长度 n 的序列跑一次前向来验证——这正是投机解码的核心：draft 的输出直接当作下一次 forward 的输入。",
            focus: Set([g + "_IN", "TP"])))
        for i in 0..<10 {
            out.append(.init(
                name: "\(String(format: "%02d", i + 15)) · \(innerNames[i])" + floorTag2,
                detail: innerDesc[i],
                focus: Set([g + "_" + String(i), "DECODE_BASE"] + (i == 2 || i == 3 || i == 4 ? kvBlocks : []))))
        }
        out.append(.init(
            name: "25 · 验证 + 接受（bonus=金）" + floorTag2,
            detail: "一次前向覆盖全部 n 个位置。逐位置比对草稿与 target 预测，取连续命中的前缀长度；首个失配处用 target 的预测作 bonus（金）。接受 k 个 → 序列前进 k 个并写进 KV。金色 bonus 又成为下一轮 draft 的锚点。",
            focus: Set([g + "_HEAD", "P1_OUT"] + kvBlocks)))
        out.append(.init(
            name: "26 · draft 起草 → 输出候选块" + floorTag2,
            detail: "MTP 再从 bonus 起草下一块候选 [金 + 蓝×(n-1)]。Decode 楼的输出会回卷到它自己的输入——这个自循环就是 decode 的迭代，直到 EOS 或长度上限。",
            focus: Set([g + "_DRAFT", "P1_OUT", "SPEC"])))

        return out
    }

    /// 每层楼的 13 个节点名（供场景搭建）
    static func nodeNames(floor: Int) -> [String] {
        let f = "P\(floor)"
        return [f + "_IN"] + (0..<10).map { f + "_" + String($0) } + [f + "_HEAD", f + "_DRAFT"]
    }
}
