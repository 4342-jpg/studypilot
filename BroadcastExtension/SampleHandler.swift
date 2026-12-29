import ReplayKit
import Vision
import UserNotifications
import CoreMedia
import CoreVideo

/// 诊断版：所有关键路径都用 NSLog 输出到系统日志（syslog），
/// 便于在 Windows 上用 pymobiledevice3 syslog live 观察。
final class SampleHandler: RPBroadcastSampleHandler {
    private var questions: [QuizQuestion] = []
    private var lastOCRTime: TimeInterval = 0
    private var isReady = false
    private var ocrCounter = 0

    private let processInterval: TimeInterval = 2.0
    private let defaults = UserDefaults.standard

    override func broadcastStarted(withSetupInfo setupInfo: [String : NSObject]?) {
        NSLog("[StudyPilot] broadcastStarted, bundle=%@", Bundle.main.bundleIdentifier ?? "nil")
        let bankURL = Bundle.main.url(forResource: "quizbank", withExtension: "json")
        NSLog("[StudyPilot] quizbank url in extension bundle: %@", bankURL?.path ?? "nil")
        do {
            let bank = try QuizBankStore.load()
            questions = bank.questions
            isReady = true
            NSLog("[StudyPilot] loaded %d questions", questions.count)
        } catch {
            isReady = false
            NSLog("[StudyPilot] failed to load bank: %@", error.localizedDescription)
        }
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            NSLog("[StudyPilot] notification authorizationStatus=%d alertSetting=%d",
                  settings.authorizationStatus.rawValue, settings.alertSetting.rawValue)
        }
    }

    override func broadcastPaused() {
        NSLog("[StudyPilot] broadcastPaused")
    }

    override func broadcastResumed() {
        NSLog("[StudyPilot] broadcastResumed")
    }

    override func broadcastFinished() {
        NSLog("[StudyPilot] broadcastFinished")
        questions.removeAll()
        isReady = false
    }

    override func processSampleBuffer(
        _ sampleBuffer: CMSampleBuffer,
        with sampleBufferType: RPSampleBufferType
    ) {
        guard sampleBufferType == .video, isReady else { return }

        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastOCRTime >= processInterval else { return }
        lastOCRTime = now
        ocrCounter += 1

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            return
        }

        let request = VNRecognizeTextRequest { [weak self] request, error in
            guard let self else { return }
            if let error {
                NSLog("[StudyPilot] OCR error: %@", error.localizedDescription)
                return
            }
            guard let observations = request.results as? [VNRecognizedTextObservation] else {
                NSLog("[StudyPilot] OCR no observations")
                return
            }

            let recognizedText = observations.compactMap {
                $0.topCandidates(1).first?.string
            }.joined(separator: "\n")

            let compact = recognizedText.replacingOccurrences(of: "\n", with: " | ")
            NSLog("[StudyPilot] OCR#%d lines=%d text.len=%d preview=%@",
                  self.ocrCounter, observations.count, recognizedText.count,
                  String(compact.prefix(160)))

            guard let match = self.topMatches(
                ocrText: recognizedText
            ) else {
                NSLog("[StudyPilot] matched nothing")
                return
            }

            let top = match.top
            NSLog("[StudyPilot] top score=%.3f margin=%.3f qid=%@ stem=%@",
                  top.score, top.margin, top.question.id,
                  String(top.question.stem.prefix(40)))
            if let second = match.second {
                NSLog("[StudyPilot] second score=%.3f qid=%@", second.score, second.question.id)
            }

            guard top.score >= StudyPilotConfig.minimumMatchScore,
                  top.margin >= StudyPilotConfig.minimumScoreMargin else {
                NSLog("[StudyPilot] below threshold (score>=%.2f, margin>=%.2f)",
                      StudyPilotConfig.minimumMatchScore, StudyPilotConfig.minimumScoreMargin)
                return
            }

            NSLog("[StudyPilot] PASS threshold, sending notification")
            self.sendNotificationIfNeeded(top)
        }

        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.recognitionLanguages = ["zh-Hans", "en-US"]

        do {
            try VNImageRequestHandler(
                cvPixelBuffer: pixelBuffer,
                orientation: .up,
                options: [:]
            ).perform([request])
        } catch {
            NSLog("[StudyPilot] OCR perform error: %@", error.localizedDescription)
        }
    }

    /// 返回前两名及各自 margin（用于诊断）。
    private func topMatches(ocrText: String) -> (top: QuizMatch, second: QuizMatch?)? {
        // 复用现有匹配器拿到最优，再单独拿第二名做诊断。
        guard let top = QuizMatcher.bestMatch(ocrText: ocrText, questions: questions) else {
            return nil
        }
        let remaining = questions.filter { $0.id != top.question.id }
        let second: QuizMatch? = QuizMatcher.bestMatch(ocrText: ocrText, questions: remaining)
        return (top, second)
    }

    private func sendNotificationIfNeeded(_ match: QuizMatch) {
        let question = match.question
        let now = Date().timeIntervalSince1970
        let previousID = defaults.string(forKey: "lastQuestionID") ?? ""
        let previousTime = defaults.double(forKey: "lastNotificationTime")

        if previousID == question.id,
           now - previousTime < StudyPilotConfig.notificationCooldown {
            NSLog("[StudyPilot] cooldown skip qid=%@", question.id)
            return
        }

        defaults.set(question.id, forKey: "lastQuestionID")
        defaults.set(now, forKey: "lastNotificationTime")

        let answer = question.resolvedAnswer.isEmpty ? "题库未提供答案" : question.resolvedAnswer
        var body = question.stem
        if !question.knowledge.isEmpty {
            body += "\n知识点：\(question.knowledge)"
        }
        if !question.analysis.isEmpty {
            body += "\n解析：\(question.analysis)"
        }

        let content = UNMutableNotificationContent()
        // 屏幕共享期间 iOS 禁止弹出横幅；把答案放进标题，便于在通知中心一眼读到。
        content.title = "答案：\(answer)"
        content.body = String(body.prefix(900))
        content.sound = UNNotificationSound(named: UNNotificationSoundName("studypilot_answer.wav"))
        content.interruptionLevel = .timeSensitive

        let request = UNNotificationRequest(
            identifier: "StudyPilot-\(question.id)-\(Int(now))",
            content: content,
            trigger: nil
        )

        NSLog("[StudyPilot] adding notification id=%@ answer=%@",
              request.identifier, String(answer.prefix(30)))
        UNUserNotificationCenter.current().add(request) { error in
            if let error {
                NSLog("[StudyPilot] notification add error: %@", error.localizedDescription)
            } else {
                NSLog("[StudyPilot] notification added OK id=%@", request.identifier)
            }
        }
    }
}
