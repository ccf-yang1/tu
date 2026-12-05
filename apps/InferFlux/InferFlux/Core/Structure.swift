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

    /// 对齐原网页 model-structure-3d.html：从整机总览逐级展开到各组件。
    static func steps() -> [StructureStep] {
        [
            .init(name: "1 · 整机结构总览",
                  detail: "一个 Decoder-only 大模型：token 先查嵌入表，进入 48 层主干逐层变换，末端接输出头出 logits；每层 FFN 用 MoE，整机切到 8 张卡部署。后面每一克会逐级展开这些部件。",
                  focus: Set(["EMB", "STEM", "OUT", "HEAD", "MTP"] + layerNames()
                             + ["MOE", "COMM", "TP", "EP", "DP"] + (0..<8).map { "GPU\($0)" })),

            .init(name: "2 · 输入嵌入 + 多模态合流",
                  detail: "token id 过 embed_tokens（vocab×hidden 查表）变成 hidden 向量；图像经 ViT 切成 patch、音频经 tokenizer 前端，都投影到同一 hidden 空间后合流，一起送进主干。左下发光底座就是嵌入层。",
                  focus: Set(["EMB", "STEM"])),

            .init(name: "3 · 48 层主干",
                  detail: "层塔从下往上叠 48 层，每一层都是「注意力 + FFN」加两次残差。塔越高，串行延迟越大——这是自回归生成慢的根源之一。",
                  focus: Set(layerNames() + ["STEM"])),

            .init(name: "4 · 混合注意力",
                  detail: "只有 9 层做完整注意力（亮蓝，每 5 层一个），其余 39 层是滑动窗口注意力（暗蓝，只看最近 128 个 token）。这就是 128K 长上下文还能压住 KV 显存的原因。",
                  focus: Set(fullAttentionIndices.map { "L\($0)" } + ["STEM"])),

            .init(name: "5 · MoE 专家",
                  detail: "每层 FFN 是 256 个专家里选 top-8，每 token 只激活约 3% 的参数——参数量大但计算量小。右侧网格一格代表 4 个专家，亮起的是被选中的那些。",
                  focus: Set(["MOE", "STEM"])),

            .init(name: "6 · 集合通信",
                  detail: "张量并行 TP 把注意力/专家权重切到多卡，层内要 AllReduce；专家并行 EP 把 256 专家分散到各卡，token 经 All-to-All dispatch/combine。DP 则复制多份吃并发。",
                  focus: Set(["COMM", "TP", "EP", "DP", "STEM"])),

            .init(name: "7 · MTP 草稿头",
                  detail: "投机解码的草稿头（nextn）：物理上只有 1 个 block，EAGLE 下按 num_steps 递归、权重共享。它借主干末层 hidden 起草多个候选 token，让目标模型一次前向并行校验，减少串行步数。",
                  focus: Set(["MTP", "STEM", "HEAD"])),

            .init(name: "8 · 输出头",
                  detail: "主干末层的 hidden 过最终 RMSNorm，再乘 lm_head（hidden×vocab，与 embed_tokens 权重 tying）得到 logits；采样（argmax / top-p）出下一个 token。lm_head 正是输入侧 embed_tokens 的逆运算。",
                  focus: Set(["HEAD", "OUT", "STEM"])),

            .init(name: "9 · 8 卡部署拓扑",
                  detail: "整模型切到 8 张卡：TP 切注意力与专家权重，EP 把专家分散到各卡，DP 复制多份吃并发。右下角 8 个机箱就是一次部署的拓扑，不同并行维度用不同颜色标出。",
                  focus: Set(["MOE", "COMM", "TP", "EP", "DP"] + (0..<8).map { "GPU\($0)" })),
        ]
    }
}
