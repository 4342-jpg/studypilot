import Foundation
import Combine
import UserNotifications

@MainActor
final class NotificationManager: ObservableObject {
    @Published private(set) var statusMessage = "尚未初始化"

    func prepare() async {
        do {
            let bank = try QuizBankStore.load()
            statusMessage = "题库已就绪（\(bank.questions.count) 道）"
        } catch {
            statusMessage = "题库加载失败：\(error.localizedDescription)"
        }
        await requestPermission()
    }

    private func requestPermission() async {
        do {
            let center = UNUserNotificationCenter.current()
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            let settings = await center.notificationSettings()
            NSLog("[StudyPilot] app notification granted=%@ status=%d alert=%d sound=%d",
                  granted ? "1" : "0",
                  settings.authorizationStatus.rawValue,
                  settings.alertSetting.rawValue,
                  settings.soundSetting.rawValue)
            if !granted {
                statusMessage = "通知权限未开启，请在 iPhone 设置中允许通知"
            }
        } catch {
            NSLog("[StudyPilot] app notification auth error: %@", error.localizedDescription)
            statusMessage = "申请通知权限失败：\(error.localizedDescription)"
        }
    }
}
