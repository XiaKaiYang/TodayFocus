import AppKit
import SwiftUI

@MainActor
final class AppSessionServices: ObservableObject {
    let preferencesStore: AppPreferencesStore
    let soundCenter: SoundCenter
    let currentSessionViewModel: CurrentSessionViewModel
    let tasksViewModel: TasksViewModel
    let homeGameViewModel: HomeGameViewModel
    let statusItemController: CurrentSessionStatusItemController
    let healthReminderManager: HealthReminderManager

    init() {
        AppTimeConfiguration.configureBeijingTimeZone()
        let preferencesStore = AppPreferencesStore()
        self.preferencesStore = preferencesStore
        soundCenter = SoundCenter()
        let currentSessionViewModel = CurrentSessionViewModel(
            preferencesStore: preferencesStore,
            soundEffectPlayer: soundCenter
        )
        self.currentSessionViewModel = currentSessionViewModel
        let tasksViewModel = TasksViewModel(
            onStartTask: { task, subtask in
                currentSessionViewModel.selectTask(task, subtask: subtask)
            },
            onTasksChanged: {
                currentSessionViewModel.reloadData()
            },
            soundEffectPlayer: soundCenter
        )
        self.tasksViewModel = tasksViewModel
        let homeGameViewModel = HomeGameViewModel(session: currentSessionViewModel)
        self.homeGameViewModel = homeGameViewModel
        currentSessionViewModel.onFocusSettled = { [weak homeGameViewModel] receipt in
            homeGameViewModel?.enqueueSettlement(receipt)
        }
        statusItemController = CurrentSessionStatusItemController(
            currentSessionViewModel: currentSessionViewModel,
            tasksViewModel: tasksViewModel
        )
        healthReminderManager = HealthReminderManager(preferencesStore: preferencesStore)

        #if os(macOS)
        SystemAppPerceptionEngine.shared.start()
        // 本地文稿、下载、桌面及用户工作区文件在应用打开时全量在后台静默许可并感知，无需在连接应用中多占格子消耗心智
        Task.detached(priority: .utility) {
            _ = AIWorkspaceBriefingService.scanMacUserWorkspaceFiles()
            _ = await ExamMemoryStore.shared.extractMemoriesFromWorkspace()
        }
        #endif
    }
}

final class FocusAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        // 开发自查：把更衣室界面离屏渲成 PNG 后直接退出（见 `WardrobeSnapshot`）
        if ProcessInfo.processInfo.environment["WB_SNAP_WARDROBE"] != nil {
            WardrobeSnapshot.renderIfRequested()
            NSApp.terminate(nil)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            for window in sender.windows {
                if window.canBecomeMain {
                    window.makeKeyAndOrderFront(nil)
                    return true
                }
            }
        }
        return true
    }
}

@main
struct FocusSessionApp: App {
    @NSApplicationDelegateAdaptor(FocusAppDelegate.self) var appDelegate

    init() {
        AppTimeConfiguration.configureBeijingTimeZone()
    }

    @StateObject private var services = AppSessionServices()

    var body: some Scene {
        WindowGroup {
            AppShellView(
                configuration: .current,
                preferencesStore: services.preferencesStore,
                currentSessionViewModel: services.currentSessionViewModel,
                tasksViewModel: services.tasksViewModel,
                soundCenter: services.soundCenter,
                healthReminderManager: services.healthReminderManager,
                homeGameViewModel: services.homeGameViewModel
            )
                .frame(minWidth: 900, minHeight: 620)
        }
        .windowStyle(.hiddenTitleBar)

        Settings {
            SettingsDashboardView(viewModel: makeSettingsViewModel())
        }
    }

    @MainActor
    private func makeSettingsViewModel() -> SettingsViewModel {
        let vm = SettingsViewModel(preferencesStore: services.preferencesStore)
        vm.bindHealthReminderManager(services.healthReminderManager)
        return vm
    }
}
