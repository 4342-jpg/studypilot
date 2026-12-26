import ReplayKit
import Vision
import UserNotifications
import CoreMedia
import CoreVideo

final class SampleHandler: RPBroadcastSampleHandler {
    private var questions: [QuizQuestion] = []
    private var lastOCRTime: TimeInterval = 0
    private var isReady = false

    private let processInterval: TimeInterval = 2.0
    private let defaults = UserDefaults.standard

    override func broadcastStarted(withSetupInfo setupInfo: [String : NSObject]?) {
        do {
            let bank = try QuizBankStore.load()
            questions = bank.questions
            isReady = true
            print("StudyPilot: loaded \(questions.count) questions")
        } catch {
            isReady = false
            print("StudyPilot: failed to load bank: \(error.localizedDescription)")
        }
    }

    override func broadcastPaused() {
        // 用户暂停广播时不处理画面。
    }

    override func broadcastResumed() {
        // 用户恢复广播后继续处理。
    }

    override func broadcastFinished() {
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

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            return
        }

        let request = VNRecognizeTextRequest { [weak self] request, error in
            guard error == nil,
                  let self,
                  let observations = request.results as? [VNRecognizedTextObservation] else {
                return
            }

            let recognizedText = observations.compactMap {
                $0.topCandidates(1).first?.string
            }.joined(separator: "\n")

            guard let match = QuizMatcher.bestMatch(
                ocrText: recognizedText,
                questions: self.questions
            ) else { return }

            guard match.score >= StudyPilotConfig.minimumMatchScore,
                  match.margin >= StudyPilotConfig.minimumScoreMargin else {
                return
            }

            self.sendNotificationIfNeeded(match)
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
            print("StudyPilot OCR error: \(error.localizedDescription)")
        }
    }

    private func sendNotificationIfNeeded(_ match: QuizMatch) {
        let question = match.question
        let now = Date().timeIntervalSince1970
        let previousID = defaults.string(forKey: "lastQuestionID") ?? ""
        let previousTime = defaults.double(forKey: "lastNotificationTime")

        if previousID == question.id,
           now - previousTime < StudyPilotConfig.notificationCooldown {
            return
        }

        defaults.set(question.id, forKey: "lastQuestionID")
        defaults.set(now, forKey: "lastNotificationTime")

        let answer = question.resolvedAnswer.isEmpty ? "题库未提供答案" : question.resolvedAnswer
        var body = "答案：\(answer)\n\(question.stem)"
        if !question.knowledge.isEmpty {
            body += "\n知识点：\(question.knowledge)"
        }
        if !question.analysis.isEmpty {
            body += "\n解析：\(question.analysis)"
        }

        let content = UNMutableNotificationContent()
        content.title = "StudyPilot 识别到题目"
        content.body = String(body.prefix(900))
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "StudyPilot-\(question.id)",
            content: content,
            trigger: nil
        )

        UNUserNotificationCenter.current().add(request) { error in
            if let error {
                print("StudyPilot notification error: \(error.localizedDescription)")
            }
        }
    }
}
