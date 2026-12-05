import Foundation

// MARK: - 硬件

struct GPUPreset: Identifiable, Hashable {
    let key: String
    let label: String
    let hbm: Double          // GB
    let tflops: Double       // BF16 稠密算力
    let bwTBs: Double        // HBM 带宽 TB/s

    var id: String { key }

    static let all: [GPUPreset] = [
        .init(key: "a100_80g", label: "A100 80G", hbm: 80,  tflops: 312,  bwTBs: 2.0),
        .init(key: "h100",     label: "H100 80G", hbm: 80,  tflops: 990,  bwTBs: 3.35),
        .init(key: "h200",     label: "H200 141G", hbm: 141, tflops: 990,  bwTBs: 4.8),
        .init(key: "b200",     label: "B200 192G", hbm: 192, tflops: 2250, bwTBs: 8.0),
        .init(key: "b300",     label: "B300 288G", hbm: 288, tflops: 2250, bwTBs: 8.0),
        .init(key: "mi300x",   label: "MI300X 192G", hbm: 192, tflops: 1300, bwTBs: 5.3),
    ]

    static func named(_ key: String) -> GPUPreset {
        all.first { $0.key == key } ?? all[2]
    }
}

// MARK: - 模型

struct ModelPreset: Identifiable, Hashable {
    let key: String
    let label: String
    let activeB: Double       // 激活参数量（十亿）
    let layers: Int
    let fullLayers: Int       // hybrid 模型里做全注意力的层数
    let kvHeads: Int
    let qHeads: Int
    let headDim: Int
    let dtypeBytes: Double
    let hybrid: Bool
    let mla: Bool
    let swaWindow: Int?
    let kvLoraRank: Int?
    let qkRope: Int?

    var id: String { key }

    /// 每 token 的 KV 字节数。hybrid 只算全注意力层（SWA 层受窗口限制，不随上下文增长）。
    var cellSize: Double {
        if mla {
            return Double((kvLoraRank ?? 512) + (qkRope ?? 64)) * Double(layers) * dtypeBytes
        }
        let grow = hybrid ? fullLayers : layers
        return Double(grow) * Double(kvHeads) * Double(headDim) * dtypeBytes * 2
    }

    static let all: [ModelPreset] = [
        .init(key: "mimo_v25", label: "MiMo-V2.5 (hybrid)", activeB: 15.4, layers: 48,
              fullLayers: 9, kvHeads: 4, qHeads: 32, headDim: 192, dtypeBytes: 2,
              hybrid: true, mla: false, swaWindow: 128, kvLoraRank: nil, qkRope: nil),
        .init(key: "mimo_v25_pro", label: "MiMo-V2.5-Pro (hybrid)", activeB: 44.5, layers: 70,
              fullLayers: 10, kvHeads: 8, qHeads: 48, headDim: 192, dtypeBytes: 2,
              hybrid: true, mla: false, swaWindow: 128, kvLoraRank: nil, qkRope: nil),
        .init(key: "llama8b", label: "Llama-3-8B (GQA)", activeB: 8, layers: 32,
              fullLayers: 32, kvHeads: 8, qHeads: 32, headDim: 128, dtypeBytes: 2,
              hybrid: false, mla: false, swaWindow: nil, kvLoraRank: nil, qkRope: nil),
        .init(key: "llama70b", label: "Llama-3-70B (GQA)", activeB: 70, layers: 80,
              fullLayers: 80, kvHeads: 8, qHeads: 64, headDim: 128, dtypeBytes: 2,
              hybrid: false, mla: false, swaWindow: nil, kvLoraRank: nil, qkRope: nil),
        .init(key: "qwen32b", label: "Qwen-32B (GQA)", activeB: 32, layers: 64,
              fullLayers: 64, kvHeads: 8, qHeads: 40, headDim: 128, dtypeBytes: 2,
              hybrid: false, mla: false, swaWindow: nil, kvLoraRank: nil, qkRope: nil),
        .init(key: "deepseekv3", label: "DeepSeek-V3 (MLA)", activeB: 37, layers: 61,
              fullLayers: 61, kvHeads: 1, qHeads: 128, headDim: 576, dtypeBytes: 2,
              hybrid: false, mla: true, swaWindow: nil, kvLoraRank: 512, qkRope: 64),
    ]

    static func named(_ key: String) -> ModelPreset {
        all.first { $0.key == key } ?? all[0]
    }
}

// MARK: - 页面目录

struct Feature: Identifiable, Hashable {
    enum Group: String, CaseIterable {
        case serving = "服务模拟"
        case capacity = "容量计算"
        case structure = "结构可视化"
    }

    enum Status: Hashable {
        case ready
        case planned
    }

    let id: String
    let title: String
    let subtitle: String
    let symbol: String       // SF Symbol
    let group: Group
    let tags: [String]
    let status: Status
    let tint: UInt32

    static let all: [Feature] = [
        .init(id: "pd", title: "PD 分离模拟器",
              subtitle: "忠实还原 SGLang 的请求生命周期：请求扇出、chunked prefill、KV 传输、握手门控，实时联动 TTFT / TPOT / 吞吐 / 排队 / KV 利用率。",
              symbol: "arrow.triangle.branch", group: .serving,
              tags: ["推理服务", "SGLang"], status: .planned, tint: 0xf0a44a),

        .init(id: "calc-input", title: "输入吞吐计算器",
              subtitle: "按模型、GPU、TP/DP/EP、输入长度与缓存命中率推算 prefill 吞吐与显存可行性，也能由实测反推 MFU。",
              symbol: "square.grid.3x3.topleft.filled", group: .capacity,
              tags: ["Roofline", "MFU"], status: .ready, tint: 0x4ea1ff),

        .init(id: "calc-output", title: "输出吞吐计算器",
              subtitle: "推算 decode 吞吐与 TPOT，给出权重/KV 带宽瓶颈拐点、MTP 摊薄后的有效延时，并可由实测反推 MBU。",
              symbol: "chart.line.uptrend.xyaxis", group: .capacity,
              tags: ["TPOT", "MBU"], status: .ready, tint: 0x39c5cf),

        .init(id: "collective", title: "GPU 集合通信",
              subtitle: "AllReduce / AllGather / ReduceScatter / Broadcast / All-to-All 分步演示，数据块按来源 GPU 着色；2D 平面俯视、3D 立体可切换。",
              symbol: "circle.grid.cross", group: .structure,
              tags: ["分布式", "NCCL"], status: .ready, tint: 0x57d977),

        .init(id: "attention", title: "Attention",
              subtitle: "把 Q/K/V、分组共享、打分矩阵与加权求和逐步摊开，看清 GQA 到底省在哪里；2D 平面 / 3D 立体一键切换。",
              symbol: "square.stack.3d.up", group: .structure,
              tags: ["GQA", "MHA/MQA"], status: .ready, tint: 0xc678dd),

        .init(id: "transformer", title: "请求生命周期",
              subtitle: "完整 26 步：Prefill 与 Decode 各 13 子步，含 KV 缓存、MoE 路由与投机解码；从上往下的 2D 平面流程图。",
              symbol: "building.2", group: .structure,
              tags: ["投机", "MoE", "TP/EP/DP"], status: .ready, tint: 0x4ea1ff),

        .init(id: "structure", title: "模型结构",
              subtitle: "整机总览逐级展开：48 层主干、混合注意力、256 专家 MoE、集合通信、MTP 草稿头、输出头到 8 卡部署；2D 平面 / 3D 立体。",
              symbol: "cube.transparent", group: .structure,
              tags: ["MiMo-V2.5", "MoE"], status: .ready, tint: 0xf0a44a),
    ]
}
