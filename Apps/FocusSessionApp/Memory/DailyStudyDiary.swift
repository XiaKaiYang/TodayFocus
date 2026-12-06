import Foundation

/// 每日备考战报与学习日志
public struct DailyStudyDiary: Codable, Identifiable, Equatable {
    public var id: UUID
    public var date: Date                   // 归一化到当日 00:00:00
    public var totalFocusMinutes: Int       // 今日有效专注总分钟数
    public var sessionCount: Int            // 专注总轮次
    public var subjectMinutes: [String: Int]// 各科目专注时长映射
    public var efficiencyScore: Int         // 今日综合专注指数 (0 ~ 100)
    public var diaryTitle: String           // 战报主标题（如：今日攻坚：行测资料分析攻克与真题冲刺）
    public var aiReviewReport: String       // AI 深度备考复盘与状态点评
    public var breakthroughKeypoints: [String] // 今日攻克/沉淀的核心考点
    public var tomorrowActionPlan: [String] // 明日优先攻坚破局点
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        date: Date,
        totalFocusMinutes: Int,
        sessionCount: Int,
        subjectMinutes: [String: Int],
        efficiencyScore: Int,
        diaryTitle: String,
        aiReviewReport: String,
        breakthroughKeypoints: [String],
        tomorrowActionPlan: [String],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.date = date
        self.totalFocusMinutes = totalFocusMinutes
        self.sessionCount = sessionCount
        self.subjectMinutes = subjectMinutes
        self.efficiencyScore = efficiencyScore
        self.diaryTitle = diaryTitle
        self.aiReviewReport = aiReviewReport
        self.breakthroughKeypoints = breakthroughKeypoints
        self.tomorrowActionPlan = tomorrowActionPlan
        self.createdAt = createdAt
    }
}
