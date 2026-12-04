import Foundation

// MARK: - 注意力模式

enum AttentionMode: String, CaseIterable, Identifiable {
    case mha
    case gqa
    case mqa

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mha: return "MHA"
        case .gqa: return "GQA"
        case .mqa: return "MQA"
        }
    }

    var full: String {
        switch self {
        case .mha: return "多头注意力"
        case .gqa: return "分组查询注意力"
        case .mqa: return "多查询注意力"
        }
    }

    /// 给定 Q 头数，返回 KV 头数
    func kvHeads(qHeads: Int) -> Int {
        switch self {
        case .mha: return qHeads
        case .gqa: return max(1, qHeads / 2)
        case .mqa: return 1
        }
    }

    var note: String {
        switch self {
        case .mha:
            return "每个 Q 头对应独立的 K/V 头，没有共享——最经典，也最耗显存。"
        case .gqa:
            return "Q 头分组，每组共享一个 K/V 头——显存与效果之间的折中，现在的主流。"
        case .mqa:
            return "所有 Q 头共享唯一的 K/V 头——显存最省，表达力也最受限。"
        }
    }
}

// MARK: - 步骤

struct AttentionStep: Identifiable {
    let id = UUID()
    let name: String
    let detail: String
    /// 该步要点亮（而非变暗）的节点名
    let focus: Set<String>
}

enum AttentionData {

    static func steps(_ mode: AttentionMode) -> [AttentionStep] {
        [
            .init(name: "1 · 输入投影",
                  detail: "输入 X（seq × d_model）乘 W_Q / W_K / W_V 得到 Q / K / V。\(mode == .mha ? "MHA 里 H_kv = H_q，三个权重一样宽。" : mode == .gqa ? "GQA 里 H_kv < H_q，W_K/W_V 比 W_Q 窄。" : "MQA 里 H_kv = 1，W_K/W_V 只有一列头宽。")",
                  focus: Set(["X", "WQ", "WK", "WV"] + qNames + kNames(mode) + vNames(mode))),

            .init(name: "2 · 分组共享",
                  detail: "\(mode.note)图中连线表示每个 Q 头去哪儿取 K/V。",
                  focus: Set(qNames + kNames(mode) + vNames(mode))),

            .init(name: "3 · 打分 QKᵀ",
                  detail: "每个 Q 头与所属组的 K 头做点积，得到 seq × seq 的分数矩阵，再除以 √d_k。",
                  focus: Set(qNames + kNames(mode) + ["SCORE"])),

            .init(name: "4 · Softmax",
                  detail: "对分数矩阵按行归一化，每行权重和为 1。格子的高度就是这个位置的注意力权重。",
                  focus: ["PROB"]),

            .init(name: "5 · 加权求和 ×V",
                  detail: "权重乘组内共享的 V 头，得到每个 Q 头的上下文向量 context = Σ w·V。",
                  focus: Set(["PROB"] + vNames(mode) + ctxNames)),

            .init(name: "6 · 输出投影 o_proj",
                  detail: "拼接所有 Q 头的 context，乘 W_O 投回 hidden。TP>1 时各卡部分和要经一次 AllReduce。",
                  focus: Set(ctxNames + ["WO", "OUT"])),

            .init(name: "7 · 残差①",
                  detail: "注意力输出加回输入 X。这是 Transformer 层的第一个 add。",
                  focus: ["OUT", "X", "RES1"]),

            .init(name: "8 · MLP / MoE · 上投影",
                  detail: "稠密 MLP 用 gate_up_proj 把 hidden 升到 inter，SiluAndMul 做 silu(gate)·up；MoE 则先过 gate 选 top-k 专家。",
                  focus: ["RES1", "MUP", "MINTER"]),

            .init(name: "9 · MLP / MoE · 下投影",
                  detail: "down_proj 把 inter 投回 hidden；MoE 下各专家结果按 router 概率加权求和，shared expert 无条件相加。",
                  focus: ["MINTER", "MDN"]),

            .init(name: "10 · 残差② → 层输出",
                  detail: "MLP / MoE 输出加回残差①，得到这一层的输出。真实模型会堆叠很多这样的层。",
                  focus: ["MDN", "RES1", "RES2"]),
        ]
    }

    static let qNames = (0..<4).map { "Q\($0)" }
    static let ctxNames = (0..<4).map { "C\($0)" }

    static func kNames(_ mode: AttentionMode) -> [String] {
        (0..<mode.kvHeads(qHeads: 4)).map { "K\($0)" }
    }

    static func vNames(_ mode: AttentionMode) -> [String] {
        (0..<mode.kvHeads(qHeads: 4)).map { "V\($0)" }
    }

    /// Q 头 → 所属 KV 头的映射
    static func groupOf(qIndex: Int, mode: AttentionMode) -> Int {
        let hkv = mode.kvHeads(qHeads: 4)
        return qIndex / max(1, 4 / hkv)
    }
}
