import Foundation

struct QuizMatch {
    let question: QuizQuestion
    let score: Double
    let margin: Double
}

enum QuizMatcher {
    /// 返回最优题目。
    ///
    /// 题库里有 21 组题干完全相同的重复题（共 42 条），它们的选项/答案有时一致、
    /// 有时只差一个选项。旧实现把「不同 id 的同一道题」当成两个候选来算 margin，
    /// 结果 top1 = top2，margin = 0，永远过不了 `minimumScoreMargin`。
    ///
    /// 这里先按「题干 + 选项」归一化成内容指纹：同一道题的重复条目视为同一条，
    /// 只在真正不同的题之间比 margin。
    static func bestMatch(ocrText: String, questions: [QuizQuestion]) -> QuizMatch? {
        let observed = normalize(ocrText)
        guard observed.count >= 8 else { return nil }

        var contentBest: [String: (QuizQuestion, Double)] = [:]
        var order: [String] = []

        for question in questions {
            let stem = normalize(question.stem)
            guard stem.count >= 6 else { continue }

            let stemScore = coverage(target: stem, observed: observed)
            let optionPairs = question.options.map { normalize($0.text) }.filter { $0.count >= 3 }

            let optionScore: Double
            if optionPairs.isEmpty {
                optionScore = stemScore
            } else {
                let total = optionPairs.reduce(0.0) { $0 + Double(grams($1).count) }
                let matched = optionPairs.reduce(0.0) { partial, option in
                    partial + Double(grams(option).intersection(grams(observed)).count)
                }
                optionScore = total > 0 ? matched / total : 0
            }

            // 题干权重更高，选项作为辅助证据。
            let score = min(1.0, stemScore * 0.82 + optionScore * 0.18)

            let normalizedOptions = question.options
                .map { normalize($0.text) }
                .sorted()
                .joined(separator: "|")
            let contentKey = "\(stem)#\(normalizedOptions)"

            if let existing = contentBest[contentKey] {
                // 同内容重复题：保留 id 更靠前/分数更高的那条，不让它拉低 margin。
                if score > existing.1 {
                    contentBest[contentKey] = (question, score)
                }
            } else {
                contentBest[contentKey] = (question, score)
                order.append(contentKey)
            }
        }

        let ranked = order
            .compactMap { contentBest[$0] }
            .sorted { $0.1 > $1.1 }

        guard let first = ranked.first else { return nil }
        let secondScore = ranked.dropFirst().first?.1 ?? 0
        return QuizMatch(
            question: first.0,
            score: first.1,
            margin: first.1 - secondScore
        )
    }

    static func normalize(_ text: String) -> String {
        let folded = text.folding(
            options: [.caseInsensitive, .diacriticInsensitive],
            locale: Locale(identifier: "zh_CN")
        ).lowercased()

        return folded.unicodeScalars
            .filter { CharacterSet.alphanumerics.contains($0) }
            .map(String.init)
            .joined()
    }

    private static func grams(_ text: String) -> Set<String> {
        let chars = Array(text)
        guard !chars.isEmpty else { return [] }
        guard chars.count > 1 else { return [String(chars[0])] }

        return Set((0..<(chars.count - 1)).map {
            String(chars[$0...($0 + 1)])
        })
    }

    private static func coverage(target: String, observed: String) -> Double {
        let targetGrams = grams(target)
        guard !targetGrams.isEmpty else { return 0 }
        let observedGrams = grams(observed)
        return Double(targetGrams.intersection(observedGrams).count) / Double(targetGrams.count)
    }
}
