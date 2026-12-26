import Foundation

/// 主 App 与 Broadcast Upload Extension 的共享配置。
///
/// 默认配置不启用 App Groups：免费 Apple ID 侧载签名（Sideloadly / AltStore）不支持
/// App Groups 能力，因此题库改为随两个 Target 的 Bundle 一起分发，
/// App 和扩展各自从自己的 Bundle 读取 `quizbank.json`。
enum StudyPilotConfig {
    /// 留空 = 使用 Bundle 内置题库（默认，免费账号可用）。
    /// 如果你有付费开发者账号并配置了 App Groups，可填 `group.xxx.yyy`。
    static let appGroupID = ""

    /// 留空 = 运行时自动从主 App 的 PlugIns 目录发现广播扩展的 Bundle ID，
    /// 这样即使侧载工具改写了 Bundle ID 也能正确定位扩展。
    static let broadcastExtensionBundleID = ""

    static let questionBankFileName = "quizbank.json"

    static let minimumMatchScore = 0.62
    static let minimumScoreMargin = 0.08
    static let notificationCooldown: TimeInterval = 25

    /// 解析入口：优先使用显式配置，其次自动发现内嵌的广播扩展。
    static func resolvedBroadcastExtensionBundleID() -> String? {
        if !broadcastExtensionBundleID.isEmpty {
            return broadcastExtensionBundleID
        }
        guard let pluginsURL = Bundle.main.builtInPlugInsURL,
              let urls = try? FileManager.default.contentsOfDirectory(
                at: pluginsURL,
                includingPropertiesForKeys: nil
              ) else {
            return nil
        }
        for url in urls where url.pathExtension == "appex" {
            if let bundle = Bundle(url: url), let identifier = bundle.bundleIdentifier {
                return identifier
            }
        }
        return nil
    }
}
