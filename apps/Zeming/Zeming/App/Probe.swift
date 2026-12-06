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

    /// 截图用：模型没按 JSON 返回时的原话
    static let mockRaw = """
    好的，我按您的提示词为「杨」姓宝宝取名。这一盘是丁未年、壬寅月、己卯日、己巳时，日主己土偏强，金数为 0，所以优先补金，其次补水。

    男名：
    1. 杨其琛（qí chēn）——「憬彼淮夷，来献其琛」，「琛」为珍宝，属金，补得直接，与「杨」连读开口响亮。
    2. 杨清越（qīng yuè）——苏轼《石钟山记》「南声函胡，北音清越」，清字带水，越字有向上的劲。
    3. 杨知远（zhī yuǎn）——诸葛亮《诫子书》「非宁静无以致远」，火土相生，稳住偏强的己土。

    女名：
    4. 杨静姝（jìng shū）——「静女其姝，俟我于城隅」，双金补金，字面干净。
    5. 杨汀兰（tīng lán）——「岸芷汀兰，郁郁青青」，汀字带水，兰字属木，水生木、木疏土。
    6. 杨曦月（xī yuè）——曦光月色，一火一水，冷暖相济；属四时意象，没有原句。

    说明：以上名字的五行按字义粗判，出处请再核对一遍。如果您希望更偏「书卷气」或更偏「清冷感」，我可以再出一组。
    """
}
