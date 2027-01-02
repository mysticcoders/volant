import AppKit
import Combine
import SwiftUI
import OSLog
import VolantCore

/// A floating, non-activating, borderless panel that hosts the SwiftUI launcher and toggles on the summon hotkey.
final class LauncherPanel: NSPanel, NSWindowDelegate {
    private static let openingLog = OSLog(subsystem: "com.mysticcoders.volant", category: "Opening")
    static var scale: Double = 1.0
    static var opacity: Double = 1.0
    static var size: NSSize { NSSize(width: 750 * scale, height: 480 * scale) }
    let model: LauncherModel
    private let positionStore: UserDefaults
    private var restoringPosition = false
    private let preparesWhenHidden: Bool
    private var hiddenPreparation: DispatchWorkItem?
    private var presentationGeneration = 0
    private var outsideClickMonitor: Any?
    private var activationObserver: NSObjectProtocol?
    /// Set by a summon from the shortcut until its modifiers come up (see `SummonTyping`).
    private var summonTyping: SummonTyping?
    /// The modifier keys down right now. Fixtures replace it, since they press no real keys.
    var heldModifiers: () -> NSEvent.ModifierFlags = { NSEvent.modifierFlags }
    let snapGuides = LauncherSnapGuides()
    /// The notes panel, when it exists; a fronted launcher is ordered above it.
    weak var floatingPeer: NSWindow?
    /// Follows the launcher's measured height while the compact launcher is collapsed.
    private var heightObservation: AnyCancellable?

    init(index: AppIndex, clipboard: ClipboardStore, notes: NotesStore, config: Preferences, usage: UsageStore = UsageStore(), positionStore: UserDefaults = .standard, caffeinate: CaffeinateService = CaffeinateService(), focus: FocusController? = nil, breaks: BreakController? = nil, preparesWhenHidden: Bool = true, files: FileSearch = FileSearch(), onNote: @escaping (LauncherAction) -> Void) {
        self.positionStore = positionStore
        self.preparesWhenHidden = preparesWhenHidden
        LauncherPanel.scale = config.appearance.clampedScale
        LauncherPanel.opacity = config.appearance.clampedOpacity
        switch (focus, breaks) {
        case let (focus?, breaks?):
            model = LauncherModel(index: index, clipboard: clipboard, notes: notes, config: config, usage: usage, caffeinate: caffeinate, focus: focus, breaks: breaks, files: files, onNote: onNote)
        case let (focus?, nil):
            model = LauncherModel(index: index, clipboard: clipboard, notes: notes, config: config, usage: usage, caffeinate: caffeinate, focus: focus, files: files, onNote: onNote)
        case let (nil, breaks?):
            model = LauncherModel(index: index, clipboard: clipboard, notes: notes, config: config, usage: usage, caffeinate: caffeinate, breaks: breaks, files: files, onNote: onNote)
        case (nil, nil):
            model = LauncherModel(index: index, clipboard: clipboard, notes: notes, config: config, usage: usage, caffeinate: caffeinate, files: files, onNote: onNote)
        }
        super.init(contentRect: NSRect(origin: .zero, size: LauncherPanel.size),
                   styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
                   backing: .buffered, defer: false)
        delegate = self
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovableByWindowBackground = true
        isMovable = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        model.dismiss = { [weak self] in self?.orderOut(nil) }
        model.reopen = { [weak self] in if self?.isVisible == false { self?.toggle() } }
        model.restoreSearchEditor = { [weak self] in self?.restoreSearchEditorAfterForm() }
        model.focusEntryName = { [weak self] in self?.focusEntryNameField() }
        let host = NSHostingView(rootView: ThemedRoot { ThemedLauncher(model: model) })
        host.sizingOptions = []
        contentView = host
        heightObservation = model.$panelHeight.removeDuplicates().sink { [weak self] height in self?.fit(height: height) }
    }

    /// Resizes the panel to `height` with its top edge kept in place, so the search field stays under
    /// the pointer as the compact launcher collapses and grows.
    private func fit(height: CGFloat) {
        let height = min(LauncherPanel.size.height, max(1, height.rounded()))
        guard abs(frame.height - height) > 0.5 else { return }
        var resized = frame
        resized.origin.y = frame.maxY - height
        resized.size.height = height
        setFrame(resized, display: isVisible)
    }

    override var canBecomeKey: Bool { true }

    /// Fronts the launcher and explicitly orders it above a visible notes panel on the same level.
    override func makeKeyAndOrderFront(_ sender: Any?) {
        super.makeKeyAndOrderFront(sender)
        orderAboveFloatingPeer(floatingPeer)
    }

    /// Clicking away hides the launcher, including Translate and AI Chat, whose text and conversations
    /// are kept in their models. Only work that would be lost or left half-entered keeps it on screen.
    var keepsVisibleOnBlur: Bool {
        model.pendingExtension != nil || model.extensionRunning || model.wifiJoin != nil || model.worktreeRemoval != nil || model.worktreeBusy || model.connectivityBusy || model.entryForm != nil ||
        model.dictation.phase == .listening || model.dictation.phase == .finishing
    }
    /// Whether the launcher was last hidden by clicking away rather than dismissed on purpose, so the
    /// next summon can return to Translate with its text instead of starting over.
    private var hiddenByFocusLoss = false
    /// A Translate screen hidden by clicking away comes back as it was, so nothing resets it while hidden.
    private var returnsToTranslation: Bool { hiddenByFocusLoss && model.showingTranslation }

    override func resignKey() {
        super.resignKey()
        dismissAfterFocusLoss()
    }

    private func dismissAfterFocusLoss() {
        if isVisible && !PermissionGate.isPrompting && !keepsVisibleOnBlur { hiddenByFocusLoss = true; orderOut(nil) }
    }

    // A nonactivating panel may leave the previous application active. Clicking
    // that application need not produce an app-deactivation notification.
    private func observeOutsideInteraction() {
        guard outsideClickMonitor == nil else { return }
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.dismissAfterFocusLoss()
        }
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] notification in
            guard let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  application.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
            self?.dismissAfterFocusLoss()
        }
    }

    private func stopObservingOutsideInteraction() {
        if let outsideClickMonitor { NSEvent.removeMonitor(outsideClickMonitor) }
        outsideClickMonitor = nil
        if let activationObserver { NSWorkspace.shared.notificationCenter.removeObserver(activationObserver) }
        activationObserver = nil
    }

    deinit { stopObservingOutsideInteraction() }

    func toggle(source: LauncherOpenSource = .other, requestedAt: TimeInterval? = nil) {
        let started = requestedAt ?? ProcessInfo.processInfo.systemUptime
        hiddenPreparation?.cancel(); hiddenPreparation = nil
        presentationGeneration += 1
        let generation = presentationGeneration
        if let modal = NSApp.modalWindow {
            if isVisible { orderOut(nil) }
            modal.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        if isVisible {
            if isKeyWindow { orderOut(nil) }
            else {
                let trace = LauncherOpeningTrace(source: source, started: started)
                if model.showingACP { model.reset(); model.searchFocusRequest = UUID() }
                makeKeyAndOrderFront(nil)
                trace.finish(ready: isKeyWindow && firstResponder is NSTextView)
            }
            return
        }
        summonTyping = source == .hotkey ? SummonTyping(held: heldModifiers(), at: started) : nil
        let trace = LauncherOpeningTrace(source: source, started: started)
        let openingID = OSSignpostID(log: Self.openingLog)
        os_signpost(.begin, log: Self.openingLog, name: "Prepare launcher", signpostID: openingID)
        let previousQuery = model.query
        let previousSections = model.sections
        let previousSelection = model.selection
        model.captureMenuTarget(NSWorkspace.shared.frontmostApplication)
        model.isPresented = true
        observeOutsideInteraction()
        // After a click-away, Translate comes back with its text; after Escape, Back or the shortcut it
        // starts over. AI Chat keeps its conversation in its model either way, and Tab returns to it.
        let returning = returnsToTranslation
        hiddenByFocusLoss = false
        if !returning && (model.showingACP || model.showingTranslation || !keepsVisibleOnBlur) { model.reset() }
        model.resumeAgentsIfNeeded()
        model.resumeRexIfNeeded()
        restorePositionOrCenter()
        os_signpost(.end, log: Self.openingLog, name: "Prepare launcher", signpostID: openingID)
        os_signpost(.begin, log: Self.openingLog, name: "Present and focus", signpostID: openingID)
        makeKeyAndOrderFront(nil)
        os_signpost(.event, log: Self.openingLog, name: "Window ordered", signpostID: openingID)
        // Reuse only an unchanged ordinary search surface. A matching editor alone
        // is insufficient: emoji mode, result changes, or selection changes also
        // need layout before showing the new state.
        let existingInput = searchInput(in: contentView)
        let displayedText = existingInput?.currentEditor()?.string ?? existingInput?.stringValue
        let unchangedSearch = model.query.isEmpty && previousQuery == model.query &&
            previousSections == model.sections && previousSelection == model.selection
        if !unchangedSearch || existingInput == nil || displayedText != model.searchText {
            os_signpost(.begin, log: Self.openingLog, name: "Required layout", signpostID: openingID)
            contentView?.layoutSubtreeIfNeeded()
            os_signpost(.end, log: Self.openingLog, name: "Required layout", signpostID: openingID)
        }
        os_signpost(.event, log: Self.openingLog, name: "Search editor ready", signpostID: openingID)
        if let field = searchInput(in: contentView) {
            makeFirstResponder(field)
        } else {
            model.searchFocusRequest = UUID()
        }
        os_signpost(.end, log: Self.openingLog, name: "Present and focus", signpostID: openingID)
        let ready = isKeyWindow && firstResponder is NSTextView
        if ready { trace.finish(ready: true) }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isVisible, self.presentationGeneration == generation else {
                trace.finish(ready: false)
                return
            }
            guard self.isKeyWindow else {
                trace.finish(ready: false)
                Logger(subsystem: "com.mysticcoders.volant", category: "Launcher").fault("Launcher failed to become key; dismissing instead of leaving an unresponsive panel.")
                self.orderOut(nil)
                return
            }
            // SwiftUI can finish installing its focus state after the initial native focus.
            // Reconcile once after layout, without interrupting an existing text editor.
            if !(self.firstResponder is NSTextView), let field = self.searchInput(in: self.contentView) {
                self.makeFirstResponder(field)
            }
            trace.finish(ready: self.firstResponder is NSTextView)
        }
    }

    /// When a form's focused field is removed, AppKit leaves the window itself as first responder,
    /// so neither SwiftUI focus nor its key handlers see the next key. After SwiftUI has removed
    /// the form, this hands focus to the search field unless the field already holds it.
    private func restoreSearchEditorAfterForm() {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isVisible, self.model.entryForm == nil,
                  let field = self.searchInput(in: self.contentView), field.currentEditor() == nil else { return }
            self.makeFirstResponder(field)
        }
    }

    /// SwiftUI's focus request does not reliably take first responder from the AppKit search field,
    /// so after the form is installed this hands focus to its name field directly, retrying briefly
    /// while SwiftUI builds the form. A form closed in the meantime is left alone.
    private func focusEntryNameField(attempt: Int = 0) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isVisible, self.model.entryForm != nil else { return }
            guard let kind = self.model.entryForm?.kind, let field = self.entryNameField(in: self.contentView, placeholder: kind.namePlaceholder) else {
                if attempt < 10 { self.focusEntryNameField(attempt: attempt + 1) }
                return
            }
            if field.currentEditor() == nil { self.makeFirstResponder(field) }
        }
    }

    /// Finds the entry form's name field by its accessibility identifier or its placeholder.
    private func entryNameField(in view: NSView?, placeholder: String) -> NSTextField? {
        guard let view else { return nil }
        if let field = view as? NSTextField,
           field.accessibilityIdentifier() == "launcher-entry-name" || field.placeholderString == placeholder { return field }
        for child in view.subviews { if let found = entryNameField(in: child, placeholder: placeholder) { return found } }
        return nil
    }

    /// Escape in a form's multi-line text would otherwise run NSTextView completion. It closes
    /// the form instead, unless an input method is composing.
    private func cancelsEntryForm(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown, event.keyCode == 53, model.entryForm != nil,
              event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty else { return false }
        if let editor = firstResponder as? NSTextView, editor.hasMarkedText() { return false }
        return true
    }

    /// Delete in an empty search field inside an extension or built-in scope goes back to the launcher, unless an input
    /// method is composing.
    private func leavesScope(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown, event.keyCode == 51, model.scope != nil, model.query.isEmpty,
              event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty,
              let editor = searchInput(in: contentView)?.currentEditor() as? NSTextView, firstResponder === editor,
              !editor.hasMarkedText() else { return false }
        return true
    }

    private func searchInput(in view: NSView?) -> NSTextField? {
        guard !model.showingACP else { return nil }
        guard let view else { return nil }
        if let field = view as? NSTextField,
           [LauncherModel.defaultSearchPlaceholder, LauncherModel.emojiSearchPlaceholder, model.searchPlaceholder].contains(field.placeholderString ?? "") { return field }
        return view.subviews.lazy.compactMap { self.searchInput(in: $0) }.first
    }

    func showEmoji() {
        if NSApp.modalWindow != nil { toggle(); return }
        if !isVisible { toggle() } else { makeKeyAndOrderFront(nil) }
        guard isVisible else { return }
        model.query = ":"
        model.searchFocusRequest = UUID()
    }

    /// Opens the launcher on the Focus form, to edit the running session or start a new one.
    func showFocusForm(editing: Bool) {
        if NSApp.modalWindow != nil { toggle(); return }
        if !isVisible { toggle() } else { makeKeyAndOrderFront(nil) }
        guard isVisible else { return }
        model.query = "focus"
        model.openFocusForm(editing: editing)
    }

    func showAgents() {
        if !isVisible { toggle() }
        model.query = "agents"
        makeKeyAndOrderFront(nil)
    }

    func drag(to origin: NSPoint, pointer: NSPoint, freely: Bool) {
        let proposed = NSRect(origin: origin, size: frame.size)
        guard !freely, let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? self.screen else {
            snapGuides.hide()
            setFrameOrigin(origin)
            return
        }
        let placement = LauncherSnapPlacement.resolve(proposed, in: screen.visibleFrame)
        setFrameOrigin(placement.frame.origin)
        snapGuides.show(placement, screen: screen.visibleFrame, above: self)
    }

    func endDragging() { snapGuides.hide() }

    override func orderOut(_ sender: Any?) {
        stopObservingOutsideInteraction()
        hiddenPreparation?.cancel(); hiddenPreparation = nil
        presentationGeneration += 1
        endDragging()
        model.dictionary.clear()
        model.menuItemsDismissed()
        model.actionTarget = nil
        model.isPresented = false
        model.agents.disconnect()
        model.rex.disconnect()
        super.orderOut(sender)
        guard preparesWhenHidden, !keepsVisibleOnBlur, !returnsToTranslation else { return }
        let generation = presentationGeneration
        let dismissedQuery = model.query
        let preparation = DispatchWorkItem { [weak self] in
            guard let self, self.presentationGeneration == generation else { return }
            self.hiddenPreparation = nil
            guard !self.isVisible, !self.keepsVisibleOnBlur, !self.returnsToTranslation, self.model.query == dismissedQuery,
                  NSApp.modalWindow == nil else { return }
            let id = OSSignpostID(log: Self.openingLog)
            os_signpost(.begin, log: Self.openingLog, name: "Prepare hidden home", signpostID: id)
            self.model.reset()
            self.contentView?.layoutSubtreeIfNeeded()
            os_signpost(.end, log: Self.openingLog, name: "Prepare hidden home", signpostID: id)
        }
        hiddenPreparation = preparation
        // One cancellable idle task, not a repeating timer. Rapid reopens use normal reset.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: preparation)
    }

    func windowDidMove(_ notification: Notification) {
        guard isVisible, !restoringPosition else { return }
        positionStore.set(["x": frame.origin.x, "y": frame.maxY - LauncherPanel.size.height], forKey: "launcherPosition")
    }

    /// Places the panel where it was last left, or centered a little above the middle of the screen
    /// under the pointer. Positions are kept for the full-height launcher, so a collapsed compact one
    /// keeps the same top edge and grows downward into the same place.
    private func restorePositionOrCenter() {
        restoringPosition = true
        defer { restoringPosition = false }
        let screens = NSScreen.screens.map(\.visibleFrame)
        let mouse = NSEvent.mouseLocation
        let fallback = screens.first { $0.contains(mouse) } ?? NSScreen.main?.visibleFrame
        guard let fallback else { return }
        let full = LauncherPanel.size
        let drop = full.height - frame.height
        if let saved = positionStore.dictionary(forKey: "launcherPosition"),
           let x = saved["x"] as? Double, let y = saved["y"] as? Double, x.isFinite, y.isFinite {
            let proposed = NSRect(origin: NSPoint(x: x, y: y), size: full)
            let screen = screens.max {
                $0.intersection(proposed).size.area < $1.intersection(proposed).size.area
            }.flatMap { $0.intersects(proposed) ? $0 : nil } ?? fallback
            setFrameOrigin(NSPoint(x: min(max(x, screen.minX), max(screen.minX, screen.maxX - full.width)),
                                   y: min(max(y, screen.minY), max(screen.minY, screen.maxY - full.height)) + drop))
        } else {
            setFrameOrigin(NSPoint(x: fallback.midX - full.width / 2,
                                   y: fallback.midY - full.height / 2 + fallback.height * 0.10 + drop))
        }
    }

    /// Development aid for screenshots: `Volant --show --query saf`.
    func setQuery(_ text: String) { model.query = text }

    /// Size and opacity apply live. A resize keeps the top edge where it was, so the search field
    /// stays under the pointer and a remembered position remains reachable.
    func apply(config: Preferences) {
        model.config = config
        LauncherPanel.opacity = config.appearance.clampedOpacity
        let scale = config.appearance.clampedScale
        if scale != LauncherPanel.scale {
            LauncherPanel.scale = scale
            var resized = frame
            resized.origin.y = frame.maxY - LauncherPanel.size.height
            resized.size = LauncherPanel.size
            setFrame(resized, display: isVisible)
            if model.isCollapsed { fit(height: model.panelHeight) }
        }
        model.objectWillChange.send()
    }

    /// Types a key pressed before the summon shortcut was fully released. True when it did.
    private func typeDuringSummon(_ event: NSEvent) -> Bool {
        guard let typing = summonTyping else { return false }
        guard typing.stillHeld(event.modifierFlags) else { summonTyping = nil; return false }
        guard firstResponder is NSTextView, model.entryForm == nil, model.actionTarget == nil, let plain = typing.typed(event) else { return false }
        super.sendEvent(plain)
        return true
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown || event.type == .flagsChanged, typeDuringSummon(event) { return }
        if event.type == .keyDown, event.keyCode == 43,
           event.modifierFlags.intersection([.command, .control, .option, .shift]) == .command {
            model.openSettings()
            return
        }
        if cancelsEntryForm(event) {
            if !event.isARepeat { model.cancelEntryForm() }
            return
        }
        if leavesScope(event) {
            if !event.isARepeat { model.exitScope() }
            return
        }
        // Tab on a weather card switches it between Today and This Week.
        if event.type == .keyDown, event.keyCode == 48,
           event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty,
           let editor = searchInput(in: contentView)?.currentEditor() as? NSTextView, firstResponder === editor,
           !editor.hasMarkedText(), model.selectedForecastToggles {
            if !event.isARepeat { model.toggleSelectedForecast() }
            return
        }
        // Tab on a Contacts, Files or Clipboard command row enters that scope, as Return does.
        if event.type == .keyDown, event.keyCode == 48,
           event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty,
           let editor = searchInput(in: contentView)?.currentEditor() as? NSTextView, firstResponder === editor,
           !editor.hasMarkedText(), model.entryForm == nil, model.actionTarget == nil {
            if !event.isARepeat, model.enterSelectedSearchScope() { return }
        }
        // Own Tab only in the main search editor, never in a form, menu, or chat.
        if event.type == .keyDown, event.keyCode == 48,
           event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty,
           model.canTabToAIChat,
           let editor = searchInput(in: contentView)?.currentEditor() as? NSTextView, firstResponder === editor,
           !editor.hasMarkedText() {
            if !event.isARepeat { model.chatFromSearch() }
            return
        }
        super.sendEvent(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if typeDuringSummon(event) { return true }
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if modifiers == .command, event.keyCode == 43 {
            model.openSettings()
            return true
        }
        if modifiers == .command, event.keyCode == 51, model.selectedWidgetID == LauncherModel.widgetIntroID {
            model.dismissWidgetIntro()
            return true
        }
        if modifiers == [.command, .shift], event.keyCode == 125 || event.keyCode == 126, !model.widgetActionsOpen,
           model.turnWidgetPage(event.keyCode == 125 ? 1 : -1) {
            return true
        }
        if modifiers == .command, event.charactersIgnoringModifiers?.lowercased() == "k", model.selectedWidgetID == LauncherModel.widgetIntroID {
            return true
        }
        if modifiers == .command, event.charactersIgnoringModifiers?.lowercased() == "k",
           let widget = model.selectedWidgetID, widget != LauncherModel.widgetIntroID {
            model.toggleWidgetActions()
            if !model.widgetActionsOpen { model.searchFocusRequest = UUID() }
            return true
        }
        if modifiers == .command, model.selectedWidgetID != nil, !model.widgetActionsOpen, let digit = event.charactersIgnoringModifiers.flatMap(Int.init), (1...9).contains(digit) {
            _ = model.activateWidgetItem(number: digit)
            return true
        }
        if modifiers == .command, event.charactersIgnoringModifiers?.lowercased() == "p", model.actionTarget == nil,
           model.cycleScopeFilter() {
            return true
        }
        if modifiers == .command, event.charactersIgnoringModifiers?.lowercased() == "k",
           model.entryForm == nil, model.selectedRow?.supportsActions == true {
            model.toggleActions()
            if model.actionTarget == nil { model.searchFocusRequest = UUID() }
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        if model.actionTarget != nil { model.actionTarget = nil; model.searchFocusRequest = UUID() }
        else if model.entryForm != nil { model.cancelEntryForm() }
        else if model.dictation.isListening { model.cancelDictation() }
        else if model.backOutOfScope() { model.searchFocusRequest = UUID() }
        else { orderOut(nil) }
    }
}

private extension NSSize {
    var area: CGFloat { max(0, width) * max(0, height) }
}

/// The launcher on the theme's window background, so light, dark and palette surfaces render reliably.
struct ThemedLauncher: View {
    @ObservedObject var model: LauncherModel
    @Environment(\.volantTheme) private var theme

    var body: some View {
        LauncherView(model: model, agents: model.agents)
            .background(theme.windowBackground, in: RoundedRectangle(cornerRadius: 14))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}
