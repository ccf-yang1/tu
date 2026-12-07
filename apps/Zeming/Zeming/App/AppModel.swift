import SwiftUI
import Combine

@MainActor
final class AppModel: ObservableObject {
    // 数据
    @Published private(set) var rows: [BaziRow] = []
    @Published private(set) var names: [NameEntry] = []
    @Published private(set) var dates: [String] = []
    @Published private(set) var loadError: String?
    @Published private(set) var version: String = ""

    // 导航
    @Published var tab: Int = 0
    @Published var selectedDate: String = "2027-03-01"
    @Published var selectedTime: String = "10:00"
    /// 递增时排盘 Tab 的导航栈回到首页
    @Published var homePathReset: Int = 0

    // 收藏
    @Published private(set) var favoriteNames: [String] = []
    @Published private(set) var favoriteMoments: [String] = []
    @Published private(set) var favoriteAI: [AIResult] = []

    // AI 取名
    @Published var aiConfig: AIConfig = .fallback
    @Published var aiPrompt: String = AIPrompt.template
    @Published var showAIFlow = false
    @Published var showAITimeSheet = false
    @Published var aiSheet: AIResult?
    /// 上一次用的时间来源与指定时刻，下次打开时沿用
    @Published var aiMomentKind: AIMomentKind = .now
    @Published var aiFixedDate: Date = Date()
    /// 点「AI 取名」那一瞬间的排盘与时刻
    @Published var aiRow: BaziRow?
    @Published var aiTap: Date?
    private var pendingAITime: Date?

    /// 姓氏，可改。默认「杨」。
    @Published var surname: String = "杨" {
        didSet {
            let trimmed = String(surname.prefix(2))
            if trimmed != surname {
                surname = trimmed
                return
            }
            defaults.set(surname, forKey: surnameKey)
        }
    }

    private var rowIndex: [String: BaziRow] = [:]
    private var rowsByDate: [String: [BaziRow]] = [:]
    private var dayDirectionCache: [String: String] = [:]
    private var spanCache: [String: [(date: String, count: Int)]] = [:]
    private let defaults = UserDefaults.standard
    private let favNamesKey = "zeming.fav.names"
    private let favMomentsKey = "zeming.fav.moments"
    private let favAIKey = "zeming.fav.ai"
    private let surnameKey = "zeming.surname"
    private let aiConfigKey = "zeming.ai.config"
    private let aiPromptKey = "zeming.ai.prompt"
    private let aiMomentKindKey = "zeming.ai.momentKind"
    private let aiFixedDateKey = "zeming.ai.fixedDate"

    init() {
        surname = UserDefaults.standard.string(forKey: "zeming.surname") ?? "杨"
        loadFavorites()
        loadAISettings()
        loadData()
    }

    // MARK: 载入

    private func loadData() {
        guard let url = Bundle.main.url(forResource: "zeming", withExtension: "json") else {
            loadError = "包内数据文件缺失（zeming.json）"
            return
        }
        do {
            let data = try Data(contentsOf: url)
            let decoded = try JSONDecoder().decode(ZemData.self, from: data)
            rows = decoded.rows
            names = decoded.names
            version = decoded.version

            var byDate: [String: [BaziRow]] = [:]
            for r in decoded.rows {
                rowIndex[r.id] = r
                byDate[r.date, default: []].append(r)
            }
            for key in byDate.keys {
                byDate[key]?.sort { $0.time < $1.time }
            }
            rowsByDate = byDate
            dates = byDate.keys.sorted()

            if rowIndex[selectedDate + "|" + selectedTime] == nil,
               let first = dates.first {
                selectedDate = first
                selectedTime = byDate[first]?.first?.time ?? "00:00"
            }
        } catch {
            loadError = "数据解析失败：\(error.localizedDescription)"
        }
    }

    // MARK: 当前时刻

    var currentRow: BaziRow? {
        rowIndex[selectedDate + "|" + selectedTime]
    }

    func row(date: String, time: String) -> BaziRow? {
        rowIndex[date + "|" + time]
    }

    /// 点按钮的那一刻：先按 10 分钟格在预置表里找，找不到就本机推算
    func momentRow(at date: Date) -> BaziRow {
        if let hit = row(at: date) { return hit }
        return BaziCalc.row(at: date)
    }

    func row(at date: Date) -> BaziRow? {
        let c = BaziCalc.cal.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let day = String(format: "%04d-%02d-%02d", c.year ?? 2000, c.month ?? 1, c.day ?? 1)
        let minute = ((c.minute ?? 0) / 10) * 10
        let time = String(format: "%02d:%02d", c.hour ?? 0, minute)
        return rowIndex[day + "|" + time]
    }

    /// 首页按钮：先让用户选「现在」还是「指定时间」，不直接开跑
    func presentAITimeChooser() {
        aiFixedDate = BaziCalc.clampToSupported(aiFixedDate)
        showAITimeSheet = true
    }

    /// 选好时刻：记下偏好，收起选择页；真正的排盘放在 onDismiss 之后做
    func pickAITime(_ date: Date, kind: AIMomentKind) {
        let d = BaziCalc.clampToSupported(date)
        aiMomentKind = kind
        if kind == .fixed { aiFixedDate = d }
        defaults.set(kind.rawValue, forKey: aiMomentKindKey)
        if kind == .fixed {
            defaults.set(d.timeIntervalSince1970, forKey: aiFixedDateKey)
        }
        pendingAITime = d
        showAITimeSheet = false
    }

    /// 选择页收起后，再打开取名面板——避免两个弹层同时出现
    func commitAITimePick() {
        guard let date = pendingAITime else { return }
        pendingAITime = nil
        aiTap = date
        aiRow = momentRow(at: date)
        showAIFlow = true
    }

    func rows(on date: String) -> [BaziRow] {
        rowsByDate[date] ?? []
    }

    var dateText: String {
        currentRow?.dayText ?? selectedDate
    }

    var rangeText: String {
        guard let d = dates.first, let l = dates.last else { return "—" }
        return shortDate(d) + " – " + shortDate(l)
    }

    func shortDate(_ d: String) -> String {
        let p = d.split(separator: "-")
        guard p.count == 3, let m = Int(p[1]), let day = Int(p[2]) else { return d }
        return "\(m)/\(day)"
    }

    var dayCount: Int { dates.count }

    // MARK: 日期摘要（当天主推方向）

    func dayDirection(_ date: String) -> String {
        if let c = dayDirectionCache[date] { return c }
        let list = rowsByDate[date] ?? []
        var count: [String: Int] = [:]
        for r in list { count[r.direction, default: 0] += 1 }
        let top = count.max { $0.value < $1.value }?.key ?? "—"
        dayDirectionCache[date] = top
        return top
    }

    // MARK: 名字匹配

    /// 当前这一盘的男女候选（已排序）
    func candidates(sex: String) -> [NameEntry] {
        guard let row = currentRow else { return [] }
        return candidates(for: row, sex: sex)
    }

    /// 指定一盘、指定性别的候选
    func candidates(for row: BaziRow, sex: String) -> [NameEntry] {
        ZemLogic.rank(names.filter { $0.sex == sex }, wanted: row.wanted)
    }

    /// 当前这一盘命中宜补的名字总数
    func candidateTotal(sex: String) -> Int {
        candidates(sex: sex).count
    }

    /// 某个方向能命中的名字数（用于候选页文案）
    func matchCount(wanted: Set<String>, sex: String) -> Int {
        names.filter { $0.sex == sex && $0.hitCount(wanted) > 0 }.count
    }

    // MARK: 适配时段

    /// 名字 → 每天合适的格数（首次计算后缓存）
    func spanDays(for name: NameEntry) -> [(date: String, count: Int)] {
        if let cached = spanCache[name.id] { return cached }
        var per: [String: Int] = [:]
        for r in rows where r.primaryWanted == name.main {
            per[r.date, default: 0] += 1
        }
        let out = dates.map { ($0, per[$0] ?? 0) }
        spanCache[name.id] = out
        return out
    }

    func spanTotal(for name: NameEntry) -> Int {
        spanDays(for: name).reduce(0) { $0 + $1.count }
    }

    func spanTopDays(for name: NameEntry, limit: Int = 8) -> [(date: String, count: Int)] {
        spanDays(for: name).sorted { $0.count > $1.count }.prefix(limit).map { $0 }
    }

    /// 某天里适合这个名字的所有格
    func matchingSlots(for name: NameEntry, date: String) -> [BaziRow] {
        (rowsByDate[date] ?? []).filter { $0.primaryWanted == name.main }
    }

    /// 从详情跳到某天的第一个合适时刻
    func jump(to date: String, name: NameEntry) {
        selectedDate = date
        if let first = matchingSlots(for: name, date: date).first {
            selectedTime = first.time
        }
        tab = 0
        homePathReset += 1
    }

    func jump(to date: String) {
        selectedDate = date
        if let first = rowsByDate[date]?.first {
            selectedTime = first.time
        }
        tab = 0
        homePathReset += 1
    }

    // MARK: 收藏

    func isNameFavorite(_ id: String) -> Bool { favoriteNames.contains(id) }
    func isMomentFavorite(_ id: String) -> Bool { favoriteMoments.contains(id) }

    func toggleName(_ id: String) {
        if let i = favoriteNames.firstIndex(of: id) {
            favoriteNames.remove(at: i)
        } else {
            favoriteNames.append(id)
        }
        defaults.set(favoriteNames, forKey: favNamesKey)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    func toggleMoment(_ id: String) {
        if let i = favoriteMoments.firstIndex(of: id) {
            favoriteMoments.remove(at: i)
        } else {
            favoriteMoments.append(id)
        }
        defaults.set(favoriteMoments, forKey: favMomentsKey)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    var favoriteMomentsSorted: [BaziRow] {
        favoriteMoments.compactMap { rowIndex[$0] }
            .sorted { $0.id > $1.id }
    }

    var favoriteNamesSorted: [NameEntry] {
        let map = Dictionary(uniqueKeysWithValues: names.map { ($0.id, $0) })
        return favoriteNames.compactMap { map[$0] }
    }

    func clearFavorites() {
        favoriteNames.removeAll()
        favoriteMoments.removeAll()
        favoriteAI.removeAll()
        defaults.set([String](), forKey: favNamesKey)
        defaults.set([String](), forKey: favMomentsKey)
        defaults.set(Data(), forKey: favAIKey)
    }

    // MARK: AI 取名

    func isAIFavorite(_ result: AIResult) -> Bool {
        favoriteAI.contains { $0.id == result.id }
    }

    func toggleAI(_ result: AIResult) {
        if let i = favoriteAI.firstIndex(where: { $0.id == result.id }) {
            favoriteAI.remove(at: i)
        } else {
            favoriteAI.insert(result, at: 0)
        }
        persistAI()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    var aiFavoriteSorted: [AIResult] {
        favoriteAI.sorted { $0.createdAt > $1.createdAt }
    }

    func saveAIConfig(_ c: AIConfig) {
        aiConfig = c
        if let data = try? JSONEncoder().encode(c) {
            defaults.set(data, forKey: aiConfigKey)
        }
    }

    func savePrompt(_ text: String) {
        aiPrompt = text
        defaults.set(text, forKey: aiPromptKey)
    }

    func resetPrompt() {
        savePrompt(AIPrompt.template)
    }

    var isPromptCustom: Bool {
        aiPrompt.trimmingCharacters(in: .whitespacesAndNewlines) != AIPrompt.template.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func generateAI(for row: BaziRow, tap: Date? = nil, kind: AIMomentKind = .now) async throws -> AIResult {
        let prompt = AIPrompt.render(aiPrompt, row: row, surname: surname, count: aiConfig.count, tap: tap, kind: kind)
        return try await AIService.generate(config: aiConfig, prompt: prompt, row: row, surname: surname, tap: tap, kind: kind)
    }

    private func persistAI() {
        if let data = try? JSONEncoder().encode(favoriteAI) {
            defaults.set(data, forKey: favAIKey)
        }
    }

    private func loadAISettings() {
        if let data = defaults.data(forKey: aiConfigKey),
           let saved = try? JSONDecoder().decode(AIConfig.self, from: data) {
            var c = saved
            // 1.4 起默认改走 OpenAI 兼容接口，旧配置自动迁移，Token 保留
            if c.baseURL.contains("chatcompletion") || c.baseURL.trimmingCharacters(in: .whitespaces).isEmpty {
                c.baseURL = AIConfig.fallback.baseURL
            }
            if c.model.trimmingCharacters(in: .whitespaces).isEmpty || c.model == "MiniMax-M2" {
                c.model = AIConfig.fallback.model
            }
            aiConfig = c
        }
        if let p = defaults.string(forKey: aiPromptKey), !p.isEmpty {
            aiPrompt = p
        }
        if let raw = defaults.string(forKey: aiMomentKindKey),
           let kind = AIMomentKind(rawValue: raw) {
            aiMomentKind = kind
        }
        let savedDate = defaults.double(forKey: aiFixedDateKey)
        if savedDate > 0 {
            aiFixedDate = BaziCalc.clampToSupported(Date(timeIntervalSince1970: savedDate))
        }
        if let data = defaults.data(forKey: favAIKey),
           let list = try? JSONDecoder().decode([AIResult].self, from: data) {
            favoriteAI = list
        }
    }

    private func loadFavorites() {
        favoriteNames = defaults.stringArray(forKey: favNamesKey) ?? []
        favoriteMoments = defaults.stringArray(forKey: favMomentsKey) ?? []
    }

    // MARK: 名字库筛选

    func library(sex: String, cat: String = "全部", style: String = "全部",
                 element: String = "全部", query: String = "") -> [NameEntry] {
        var list = names
        if sex == "男" { list = list.filter { $0.sex == "男" } }
        if sex == "女" { list = list.filter { $0.sex == "女" } }
        if cat != "全部" { list = list.filter { $0.cat == cat } }
        if style != "全部" { list = list.filter { $0.style == style } }
        if element != "全部" { list = list.filter { $0.main == element } }
        let q = query.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty {
            let lower = q.lowercased()
            list = list.filter {
                $0.name.contains(q)
                || $0.py.lowercased().contains(lower)
                || $0.src.contains(q)
                || $0.cat.contains(q)
                || $0.style.contains(q)
                || $0.mean.contains(q)
            }
        }
        return list
    }

    func catCount(_ cat: String) -> Int {
        names.filter { $0.cat == cat }.count
    }

    func styleCount(_ style: String) -> Int {
        names.filter { $0.style == style }.count
    }

    func names(in element: String) -> [NameEntry] {
        names.filter { $0.main == element }
    }

    func elementCount(_ element: String) -> Int {
        names.filter { $0.main == element }.count
    }
}
