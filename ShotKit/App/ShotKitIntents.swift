import AppIntents

/// 锁屏/快捷指令入口骨架（P2 第 3 项）：openAppWhenRun 由系统打开 App。
/// 真机接入点：App 启动后按 deep link 直达相机页（取景即拍）。
struct OpenCameraIntent: AppIntent {
    static var title: LocalizedStringResource = "打开 ShotKit 相机"
    static var description = IntentDescription("直接进入拍摄页，抬手即拍。")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        .result()
    }
}

/// App 快捷指令配置：锁屏/聚焦搜索/快捷指令 App 中可用。
struct ShotKitShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenCameraIntent(),
            phrases: [
                "用 \(.applicationName) 拍照",
                "打开 \(.applicationName) 相机",
                "用 \(.applicationName) 抓拍"
            ],
            shortTitle: "拍照",
            systemImageName: "camera"
        )
    }
}
