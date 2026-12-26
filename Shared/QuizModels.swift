import Foundation

struct QuizBank: Decodable {
    let schema: String?
    let questions: [QuizQuestion]
}

struct QuizOption: Decodable {
    let key: String
    let text: String
}

struct QuizQuestion: Decodable, Identifiable {
    let id: String
    let type: String
    let stem: String
    let options: [QuizOption]
    let answer: [String]
    let answerText: String
    let analysis: String
    let knowledge: String

    enum CodingKeys: String, CodingKey {
        case id, type, stem, options, answer, analysis, knowledge
        case answerText = "answer_text"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        type = try c.decodeIfPresent(String.self, forKey: .type) ?? ""
        stem = try c.decodeIfPresent(String.self, forKey: .stem) ?? ""
        options = try c.decodeIfPresent([QuizOption].self, forKey: .options) ?? []
        answer = try c.decodeIfPresent([String].self, forKey: .answer) ?? []
        answerText = try c.decodeIfPresent(String.self, forKey: .answerText) ?? ""
        analysis = try c.decodeIfPresent(String.self, forKey: .analysis) ?? ""
        knowledge = try c.decodeIfPresent(String.self, forKey: .knowledge) ?? ""
    }

    /// 题库中的 answer 经常是空数组；优先使用 answer，空时读取 answer_text 第一行。
    var resolvedAnswer: String {
        let direct = answer
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "")
        if !direct.isEmpty { return direct }

        let firstLine = answerText
            .components(separatedBy: .newlines)
            .first?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return firstLine
    }

    var readableOptions: String {
        options.map { "\($0.key). \($0.text)" }.joined(separator: "\n")
    }
}

enum QuizBankError: Error, LocalizedError {
    case appGroupUnavailable
    case fileNotFound
    case invalidData

    var errorDescription: String? {
        switch self {
        case .appGroupUnavailable:
            return "无法访问 App Group 共享目录。"
        case .fileNotFound:
            return "App 里没有找到 quizbank.json，请检查它是否加入了主 App Target 的资源。"
        case .invalidData:
            return "题库 JSON 格式不正确或无法解码。"
        }
    }
}

enum QuizBankStore {
    /// 配置了 App Group 时才启用共享目录，否则返回 nil。
    static func sharedDirectory() -> URL? {
        guard !StudyPilotConfig.appGroupID.isEmpty else { return nil }
        return FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: StudyPilotConfig.appGroupID
        )
    }

    static func sharedBankURL() -> URL? {
        sharedDirectory()?.appendingPathComponent(StudyPilotConfig.questionBankFileName)
    }

    /// 读取题库：优先 App Group（如果配置了），否则读当前 Bundle 里的 quizbank.json。
    /// 广播扩展里 `Bundle.main` 是扩展自己的 Bundle，所以两个 Target 都要带题库资源。
    static func load() throws -> QuizBank {
        if let sharedURL = sharedBankURL(),
           FileManager.default.fileExists(atPath: sharedURL.path),
           let bank = try? decode(sharedURL) {
            return bank
        }

        guard let bundledURL = Bundle.main.url(
            forResource: "quizbank",
            withExtension: "json"
        ) else {
            throw QuizBankError.fileNotFound
        }
        return try decode(bundledURL)
    }

    private static func decode(_ url: URL) throws -> QuizBank {
        let data = try Data(contentsOf: url)
        do {
            return try JSONDecoder().decode(QuizBank.self, from: data)
        } catch {
            throw QuizBankError.invalidData
        }
    }
}
