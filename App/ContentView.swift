import SwiftUI
import ReplayKit

struct ContentView: View {
    @StateObject private var notifications = NotificationManager()
    @State private var questionCount = 0
    @State private var loadMessage = "正在准备题库…"
    @State private var extensionID: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Image(systemName: "text.viewfinder")
                    .font(.system(size: 54))
                    .foregroundStyle(.blue)

                Text("StudyPilot AI")
                    .font(.largeTitle.bold())

                Text("离线题库 · 屏幕 OCR · 本地通知")
                    .foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: 8) {
                    Label("题库：\(questionCount) 道", systemImage: "books.vertical")
                    Text(loadMessage)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text(notifications.statusMessage)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text(extensionID.map { "扩展：\($0)" } ?? "未发现广播扩展")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14))

                Text("开始屏幕广播")
                    .font(.headline)

                BroadcastPicker(extensionID: extensionID)
                    .frame(width: 64, height: 64)

                Text("点击上方按钮，在系统广播面板中选择 StudyPilotBroadcast。广播开始后，扩展会识别屏幕文字并匹配本地题库。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                Spacer()
            }
            .padding()
            .navigationTitle("首页")
            .task {
                await notifications.prepare()
                loadQuestionCount()
                extensionID = StudyPilotConfig.resolvedBroadcastExtensionBundleID()
            }
        }
    }

    private func loadQuestionCount() {
        do {
            let bank = try QuizBankStore.load()
            questionCount = bank.questions.count
            loadMessage = "题库加载成功"
        } catch {
            loadMessage = error.localizedDescription
        }
    }
}

struct BroadcastPicker: UIViewRepresentable {
    let extensionID: String?

    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let picker = RPSystemBroadcastPickerView(
            frame: CGRect(x: 0, y: 0, width: 64, height: 64)
        )
        picker.preferredExtension = extensionID
        picker.showsMicrophoneButton = false
        return picker
    }

    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {
        uiView.preferredExtension = extensionID
    }
}
