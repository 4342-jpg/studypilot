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
            let granted = try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
            if !granted {
                statusMessage = "通知权限未开启，请在 iPhone 设置中允许通知"
            }
        } catch {
            statusMessage = "申请通知权限失败：\(error.localizedDescription)"
        }
    }
}
