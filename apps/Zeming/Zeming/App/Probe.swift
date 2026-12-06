import Foundation

/// 仅用于 CI 截图验证：`-probe <page>` 直接落到指定页。
enum Probe {
    static var target: String? {
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-probe"), i + 1 < args.count {
            return args[i + 1]
        }
        return nil
    }

    /// 截图用：不联网，直接构造一份 AI 面板
    static var mockAI: AIResult {
        let names: [AIName] = [
            AIName(name: "其琛", pinyin: "qí chēn", gender: "男", main: "金", elements: ["木", "金"],
                   meaning: "珍贵、内敛、有分量",
                   source: "《诗经·鲁颂·泮水》", quote: "憬彼淮夷，来献其琛",
                   reason: "这一盘金数为 0，琛属金，补得直接又不生硬；与「杨」连读开口音，响亮。"),
            AIName(name: "清越", pinyin: "qīng yuè", gender: "男", main: "水", elements: ["水", "土"],
                   meaning: "清亮、通透、有锐气",
                   source: "苏轼《石钟山记》", quote: "南声函胡，北音清越",
                   reason: "水只有 1 个，清字补水；越字带一点向上的劲，配己土日主不闷。"),
            AIName(name: "知远", pinyin: "zhī yuǎn", gender: "男", main: "火", elements: ["火", "土"],
                   meaning: "智慧、长远、沉静",
                   source: "诸葛亮《诫子书》", quote: "非宁静无以致远",
                   reason: "火土相生，稳住偏强的己土；读音一平一仄，收得住。"),
            AIName(name: "静姝", pinyin: "jìng shū", gender: "女", main: "金", elements: ["金", "金"],
                   meaning: "安静、秀气、有教养",
                   source: "《诗经·邶风·静女》", quote: "静女其姝，俟我于城隅",
                   reason: "双金补金，字面干净；「姝」不常见但好认，不会一叫三个人回头。"),
            AIName(name: "汀兰", pinyin: "tīng lán", gender: "女", main: "水", elements: ["水", "木"],
                   meaning: "水岸兰香，清雅自持",
                   source: "范仲淹《岳阳楼记》", quote: "岸芷汀兰，郁郁青青",
                   reason: "汀字带水，兰字属木；水生木、木疏土，正好化开这一盘偏厚的土。"),
            AIName(name: "曦月", pinyin: "xī yuè", gender: "女", main: "火", elements: ["火", "水"],
                   meaning: "曦光月色，清暖相济",
                   source: "四时意象", quote: "",
                   reason: "一火一水，冷暖相济；意象类没有原句，胜在画面轻，适合日常叫。")
        ]
        return AIResult(
            id: "ai-mock",
            createdAt: Date(),
            surname: "杨",
            date: "2027-03-01",
            week: "周一",
            time: "10:00",
            trueTime: "2027-03-01 09:53",
            shichen: "巳时",
            bazi: "丁未 壬寅 己卯 己巳",
            dayMaster: "己土",
            strength: "偏强",
            counts: "木2 火2 土3 金0 水1",
            direction: "金水",
            summary: "金水偏弱，走「金声水润」一路：字要清、要润，不要压字，也不要为了补五行把名字写拗口。",
            names: names,
            model: "MiniMax-M3.1-Flash",
            tapStamp: "2027-03-01 10:07:23",
            raw: """
            {"summary":"金水偏弱，走「金声水润」一路：字要清、要润，不要压字，也不要为了补五行把名字写拗口。","names":[{"name":"其琛","pinyin":"qí chēn","gender":"男","elements":["木","金"],"main":"金","meaning":"珍贵、内敛、有分量","source":"《诗经·鲁颂·泮水》","quote":"憬彼淮夷，来献其琛","reason":"这一盘金数为 0，琛属金，补得直接又不生硬；与「杨」连读开口音，响亮。"}]}
            """
        )
    }

    /// 截图用：模型只写了思考过程、被输出上限截断时的原话
    static let mockRaw = """
    We need produce JSON only, 4 names, first male male female female. Need carefully verify sources and quotes. Bazi given: 丁未 壬寅 己卯 己巳, day master 己土, 偏强, 金 0 水 1, 宜补金水.

    Male candidates: 知白（知其白，守其黑，道德经）— 白 usually metal, 知 maybe polyphonic? avoid. 秉钧（秉国之钧，四方是维，诗经·小雅）— 钧 is metal, usable. 钦明（钦明文思安安，尚书·尧典）— 钦 is metal. 修远（路漫漫其修远兮）— 远 has yuǎn/yuàn, avoid. 日新（苟日新，日日新）— 新 is metal, but 日 might read as fire.

    Female candidates: 新雨（空山新雨后）— 新 metal, 雨 water, natural. 清嘉（重湖叠巘清嘉）— 清 water, 嘉 wood. 洵美（洵美且异）— 洵 water, 美 water. 锦书（云中谁寄锦书来）— 锦 metal.

    Need each at least one metal or water. Need reasons <=45 chars. Need summary <=40. Check tones with surname Yang: 杨秉钧 2-3-1 okay, 杨钦明 2-1-2 okay, 杨新雨 2-1-3 okay, 杨清嘉 2-1-1 slightly flat. Need check whether 「修竹」is a common phrase and whether 竹 is wood—wait, the output must be valid JSON, and I still need to verify
    """
}
