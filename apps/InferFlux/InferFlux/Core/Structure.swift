import Foundation

// MARK: - 模型结构

struct StructureStep: Identifiable {
    let id = UUID()
    let name: String
    let detail: String
    let focus: Set<String>
}

enum StructureData {
    static let layers = 48
    static let fullAttentionLayers = 9
    static let experts = 256
    static let topK = 8

    /// 48 层里做全注意力的层号：每 5 层一个
    static var fullAttentionIndices: [Int] {
        stride(from: 0, to: layers, by: 5).prefix(fullAttentionLayers).map { $0 }
    }

    static func layerNames() -> [String] { (0..<layers).map { "L\($0)" } }

    static func steps() -> [StructureStep] {
        [
            .init(name: "1 · 嵌入",
                  detail: "token 先查表变成 hidden 向量，再进入 48 层主干。左下方发光的底座就是嵌入层。",
                  focus: Set(["EMB", "STEM"])),

            .init(name: "2 · 48 层主干",
                  detail: "层塔从下往上叠 48 层，每一层都是「注意力 + FFN」加两次残差。塔越高，串行延迟越大。",
                  focus: Set(layerNames() + ["STEM"])),

            .init(name: "3 · 混合注意力",
                  detail: "其中只有 9 层做完整注意力（亮蓝），其余 39 层是滑动窗口注意力（暗蓝，只往前看 128 个 token）。这就是 128K 上下文还能把 KV 压住的原因。",
                  focus: Set(fullAttentionIndices.map { "L\($0)" } + ["STEM"])),

            .init(name: "4 · MoE 路由",
                  detail: "每层 FFN 是 256 个专家里选 top-8，每 token 只激活约 3% 的参数。右侧网格一格代表 4 个专家，亮起的是被选中的那些。",
                  focus: Set(["MOE", "EXPERTS", "STEM"] + fullAttentionIndices.map { "L\($0)" })),

            .init(name: "5 · 8 卡部署",
                  detail: "整模型切到 8 张卡：TP 切注意力与专家权重，EP 把 256 专家分散到各卡，DP 复制多份吃并发。右下角 8 个机箱就是一次部署的拓扑。",
                  focus: Set(["MOE", "TP", "EP", "DP"] + (0..<8).map { "GPU\($0)" })),
        ]
    }
}
