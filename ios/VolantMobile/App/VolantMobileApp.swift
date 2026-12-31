import SwiftUI
import VolantCore

/// Volant for iOS. Notes are plain Markdown files in the iCloud Drive container shared with the
/// Mac (local Documents/Notes when iCloud is off), styled with the Mac app's themes from
/// VolantCore. Writes are flushed when the app leaves the foreground and the folder is re-read on
/// return; while running, iCloud changes reload the list as they arrive.
@main
struct VolantMobileApp: App {
    @UIApplicationDelegateAdaptor(BreakAlertsAppDelegate.self) private var appDelegate
    @StateObject private var themes = ThemeStore()
    @StateObject private var mac = MacSettings()
    @StateObject private var breakAlerts = BreakAlerts()
    @ObservedObject private var dictation = DictationService.shared
    @State private var model: NotesModel?
    @State private var sync: NotesCloudWatcher?
    @State private var bridge: ExtensionBridge?
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ThemedRoot(store: themes) {
                if let model {
                    RootView(model: model, themes: themes)
                } else {
                    VolantMark(size: 64).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .overlay {
                if dictation.showingScreen { DictationScreen(service: dictation).transition(.opacity) }
            }
            .onOpenURL { url in if DeepLink(url) == .dictate { dictation.openedFromKeyboard() } }
            .environmentObject(mac)
            .environmentObject(breakAlerts)
            .task {
                dictation.activate()
                breakAlerts.refreshRegistration()
                await start()
            }
            .onChange(of: scenePhase) { _, phase in
                dictation.sceneIsActive = phase == .active
                switch phase {
                case .active:
                    model?.store.reloadInBackground()
                    mac.refresh()
                    bridge?.importInbox()
                case .inactive:
                    model?.store.flush()
                    bridge?.publishNow()
                case .background:
                    model?.store.flush()
                    if !dictation.state.isActive { dictation.showingScreen = false }
                @unknown default: break
                }
            }
        }
    }

    /// Picks the notes folder once, then builds the store and, for iCloud, the change watcher.
    private func start() async {
        guard model == nil else { return }
        VolantShortcuts.updateAppShortcutParameters()
        if let override = Self.notesDirectoryOverride {
            let model = NotesModel(store: NotesStore(directory: override), location: .init(directory: override, isICloud: false))
            self.model = model
            bridge = ExtensionBridge(model: model)
            return
        }
        let location = await NotesLocation.resolve()
        let store = await Self.loadStore(location.directory)
        let model = NotesModel(store: store, location: location)
        self.model = model
        bridge = ExtensionBridge(model: model)
        bridge?.importInbox()
        if location.isICloud {
            sync = NotesCloudWatcher(folder: location.directory) { store.reloadInBackground() }
        }
    }

    /// Builds the store off the main thread: creating it reads every note once for its title and
    /// preview, which would otherwise hold up the first frame of a cold launch.
    private static func loadStore(_ directory: URL) async -> NotesStore {
        await Task.detached(priority: .userInitiated) { NotesStore(directory: directory) }.value
    }

    /// A notes folder passed as `-notesDirectory <path>`, used to launch against fixtures.
    private static var notesDirectoryOverride: URL? {
        UserDefaults.standard.string(forKey: "notesDirectory").map { URL(fileURLWithPath: $0, isDirectory: true) }
    }
}
