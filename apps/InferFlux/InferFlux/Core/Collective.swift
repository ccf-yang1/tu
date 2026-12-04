import Foundation

// MARK: - 集合通信

enum CollectiveOp: String, CaseIterable, Identifiable {
    case allreduce
    case allgather
    case reducescatter
    case broadcast
    case alltoall

    var id: String { rawValue }

    var title: String {
        switch self {
        case .allreduce: return "AllReduce 全归约"
        case .allgather: return "AllGather 全收集"
        case .reducescatter: return "ReduceScatter 归约散射"
        case .broadcast: return "Broadcast 广播"
        case .alltoall: return "All-to-All 全交换"
        }
    }

    var short: String {
        switch self {
        case .allreduce: return "AllReduce"
        case .allgather: return "AllGather"
        case .reducescatter: return "ReduceScatter"
        case .broadcast: return "Broadcast"
        case .alltoall: return "All-to-All"
        }
    }

    /// 用到的图例项（归约类才需要「部分/完整求和」）
    var usesReduction: Bool {
        self == .allreduce || self == .reducescatter
    }
}

struct CollectiveFlow: Identifiable {
    let id = UUID()
    let from: Int
    let to: Int
    let row: Int
    let origins: [Int]
}

struct CollectiveFrame: Identifiable {
    let id = UUID()
    let name: String
    let detail: String
    /// buf[g][k]：第 g 张卡的 k 号槽里有哪些来源的数据；nil 表示空槽
    let buf: [[[Int]?]]
    let flows: [CollectiveFlow]
}

enum CollectiveData {

    /// 生成某个操作的分帧。结构与网页版 genFrames 逐条对应。
    static func frames(_ op: CollectiveOp, n: Int) -> [CollectiveFrame] {
        let N = max(2, min(8, n))
        let all = Array(0..<N)
        let R = Array(0..<N)

        func build(_ name: String,
                   _ detail: String,
                   _ cell: (Int, Int) -> [Int]?,
                   _ flows: [CollectiveFlow] = []) -> CollectiveFrame {
            var buf: [[[Int]?]] = []
            for g in 0..<N {
                var row: [[Int]?] = []
                for k in 0..<N { row.append(cell(g, k)) }
                buf.append(row)
            }
            return CollectiveFrame(name: name, detail: detail, buf: buf, flows: flows)
        }

        switch op {
        case .allgather:
            return [
                build("初始状态",
                      "每张卡只持有自己的分块（第 g 块）。",
                      { g, k in k == g ? [g] : nil }),
                build("AllGather",
                      "每张卡把自己的分块发给所有其他卡；结束后人人持有全部分块。",
                      { _, k in [k] },
                      R.flatMap { src in
                          R.filter { $0 != src }.map {
                              CollectiveFlow(from: src, to: $0, row: src, origins: [src])
                          }
                      }),
            ]

        case .reducescatter:
            return [
                build("初始状态",
                      "每张卡都持有全部分块的一份局部值（按本卡着色）。",
                      { g, _ in [g] }),
                build("ReduceScatter",
                      "对每个分块求和，结果只落在负责它的那张卡上（第 g 块 → GPU g）。",
                      { g, k in k == g ? all : nil },
                      R.flatMap { dst in
                          R.filter { $0 != dst }.map {
                              CollectiveFlow(from: $0, to: dst, row: dst, origins: [$0])
                          }
                      }),
            ]

        case .allreduce:
            return [
                build("初始状态",
                      "每张卡持有全部分块的局部值。AllReduce = ReduceScatter + AllGather 两个阶段。",
                      { g, _ in [g] }),
                build("阶段 1 · ReduceScatter",
                      "先做 ReduceScatter：每个分块求和，结果落在各自负责的卡上。",
                      { g, k in k == g ? all : nil },
                      R.flatMap { dst in
                          R.filter { $0 != dst }.map {
                              CollectiveFlow(from: $0, to: dst, row: dst, origins: [$0])
                          }
                      }),
                build("阶段 2 · AllGather",
                      "再把已求和的分块广播回所有卡，人人得到完整的归约结果。",
                      { _, _ in all },
                      R.flatMap { src in
                          R.filter { $0 != src }.map {
                              CollectiveFlow(from: src, to: $0, row: src, origins: all)
                          }
                      }),
            ]

        case .broadcast:
            return [
                build("初始状态",
                      "只有根卡（GPU 0）持有数据。",
                      { g, _ in g == 0 ? [0] : nil }),
                build("Broadcast",
                      "根卡把数据复制到所有其他卡。",
                      { _, _ in [0] },
                      R.filter { $0 != 0 }.flatMap { dst in
                          R.map { CollectiveFlow(from: 0, to: dst, row: $0, origins: [0]) }
                      }),
            ]

        case .alltoall:
            return [
                build("初始状态",
                      "每张卡的缓冲区里，第 k 槽是发往 GPU k 的数据（整列同色 = 本卡）。",
                      { g, _ in [g] }),
                build("All-to-All",
                      "转置交换：GPU g 的第 k 槽换成 GPU k 发来的数据。每列从单色变为彩色。",
                      { _, k in [k] },
                      R.flatMap { g in
                          R.filter { $0 != g }.map {
                              CollectiveFlow(from: $0, to: g, row: $0, origins: [$0])
                          }
                      }),
            ]
        }
    }
}
