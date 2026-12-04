import Foundation

// MARK: - 请求生命周期

struct LifecycleStep: Identifiable {
    let id = UUID()
    let name: String
    let detail: String
    /// 这一步要点亮的节点名，其余压到 24% 透明度
    let focus: Set<String>
}

enum LifecycleData {

    static let prefillTokens = (0..<4).map { "T\($0)" }
    static let kvBlocks = (0..<3).map { "KV\($0)" }

    static func steps() -> [LifecycleStep] {
        [
            .init(name: "1 · 请求到达",
                  detail: "一条新请求进到调度器，按 TP 拆成同样的输入发给每张卡。此时 KV 缓存是空的，下层 Decode 还没开始。",
                  focus: Set(["REQ", "TP"])),

            .init(name: "2 · Prefill 并行",
                  detail: "整个 prompt 的 4 个 token 一次性并行算完——这是 Prefill 阶段算力利用率高的原因。上层四个 token 同时点亮。",
                  focus: Set(prefillTokens + ["ATTN_P", "PREFILL"])),

            .init(name: "3 · 首 token + 写 KV",
                  detail: "Prefill 结束产出第一个 token，同时把每层的 K/V 写进缓存。缓存从这一刻开始随上下文增长。",
                  focus: Set(["ATTN_P", "OUT_P"] + kvBlocks + ["PREFILL"])),

            .init(name: "4 · Decode 循环",
                  detail: "之后每次只处理 1 个 token，却要把全部历史 KV 读一遍——所以 Decode 是显存带宽瓶颈，不是算力瓶颈。下层单 token 循环点亮。",
                  focus: Set(["DECODE", "TOK_D", "ATTN_D"] + kvBlocks)),

            .init(name: "5 · MoE 路由",
                  detail: "每层 FFN 换成 MoE：gate 从 256 个专家里选 top-8，token 被派到对应专家上算。EP 让专家分散在不同卡上，需要 All-to-All 交换。",
                  focus: Set(["DECODE", "MOE", "EXPERTS", "EP"])),

            .init(name: "6 · 输出 + 投机解码",
                  detail: "新 token 追加进 KV，循环继续，直到 EOS 或长度上限。开启投机解码后，一次前向先草拟多个 token 再并行校验，循环次数明显变少。",
                  focus: Set(["OUT_D", "OUT_P"] + kvBlocks + ["SPEC"])),
        ]
    }
}
