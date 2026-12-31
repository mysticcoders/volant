import Combine
import CoreLocation
import EventKit
import Foundation
import VolantCore

/// An extension widget the owner may place: which extension and widget, its placement id, and whether
/// it can refresh now.
struct WidgetExtensionSource: Equatable {
    var placementID: String
    var extensionID: String
    var extensionName: String
    var widget: ExtensionWidget
    var ready: Bool
}

/// Keeps the launcher's widget cards current while the launcher is shown. Built-in widgets read state
/// Volant already holds (the Focus and Break controllers, the notes store); Next Meeting reads the
/// calendar only once access is granted, and Weather asks its own `WeatherStore`. Nothing is fetched
/// while the launcher is hidden, and cards live only in memory (ADR 0016). Used on the main thread only,
/// like the launcher model that owns it.
final class WidgetController {
    /// Receives the cards in row order whenever they change.
    var onChange: ([WidgetCard]) -> Void = { _ in }
    /// Receives previews of the widgets not yet in the row while the Add Widgets gallery is open.
    var onGalleryChange: ([WidgetCard]) -> Void = { _ in }
    private(set) var galleryOpen = false
    private var gallery: [WidgetCard] = []
    private(set) var preferences = WidgetPreferences()
    private(set) var built: [BuiltWidget] = []
    private var presented = false
    private var events: [EventEntry]?
    private var locationRequested = false
    /// The last forecast or message per place, shown while the store asks again after its own entry expires.
    private var lastWeather: [String: WeatherStore.Answer] = [:]
    private var subscriptions: Set<AnyCancellable> = []
    private var tick: Timer?

    private let focus: FocusController
    private let breaks: BreakController
    private let notes: NotesStore
    private let servers: ServersModel
    private let worktrees: WorktreesModel
    private let worktreeFolders: () -> [String]
    private let conversations: () -> [WidgetConversation]
    private let herdr: () -> WidgetHerdrState
    private let rex: () -> WidgetRexState
    private let extensionSources: () -> [WidgetExtensionSource]
    private let runExtension: (WidgetExtensionSource, @escaping (Result<[ExtensionItem], Error>) -> Void) -> Bool
    /// Each extension widget's last rows and when they arrived, in memory only.
    private var extensionResults: [String: (items: [ExtensionItem], at: Date)] = [:]
    private var extensionFailures: [String: String] = [:]
    /// The extension widget refreshing now; only one runs at a time.
    private var extensionInFlight: String?
    private let agentChanges: AnyPublisher<Void, Never>
    private let weather: WeatherStore
    private let calendarStatus: () -> EKAuthorizationStatus
    private let loadEvents: (@escaping ([EventEntry]) -> Void) -> Void
    private let requestCalendar: (@escaping (Bool) -> Void) -> Void
    private let locationStatus: () -> CLAuthorizationStatus
    private let now: () -> Date

    init(focus: FocusController, breaks: BreakController, notes: NotesStore,
         servers: ServersModel = ServersModel(), worktrees: WorktreesModel = WorktreesModel(), worktreeFolders: @escaping () -> [String] = { [] },
         conversations: @escaping () -> [WidgetConversation] = { [] },
         herdr: @escaping () -> WidgetHerdrState = { WidgetHerdrState(connected: false, busy: false, message: "", sessions: []) },
         rex: @escaping () -> WidgetRexState = { WidgetRexState(connected: false, loading: false, problem: nil, panes: []) },
         extensionSources: @escaping () -> [WidgetExtensionSource] = { [] },
         runExtension: @escaping (WidgetExtensionSource, @escaping (Result<[ExtensionItem], Error>) -> Void) -> Bool = { _, _ in false },
         agentChanges: AnyPublisher<Void, Never> = Empty().eraseToAnyPublisher(),
         weather: WeatherStore = WeatherStore(),
         calendarStatus: @escaping () -> EKAuthorizationStatus = { CalendarAgenda.accessStatus },
         loadEvents: @escaping (@escaping ([EventEntry]) -> Void) -> Void,
         requestCalendar: @escaping (@escaping (Bool) -> Void) -> Void,
         locationStatus: @escaping () -> CLAuthorizationStatus = { CLLocationManager().authorizationStatus },
         now: @escaping () -> Date = Date.init) {
        self.focus = focus
        self.breaks = breaks
        self.notes = notes
        self.servers = servers
        self.worktrees = worktrees
        self.worktreeFolders = worktreeFolders
        self.conversations = conversations
        self.herdr = herdr
        self.rex = rex
        self.extensionSources = extensionSources
        self.runExtension = runExtension
        self.agentChanges = agentChanges
        self.weather = weather
        self.calendarStatus = calendarStatus
        self.loadEvents = loadEvents
        self.requestCalendar = requestCalendar
        self.locationStatus = locationStatus
        self.now = now
        weather.onUpdate = { [weak self] in self?.rebuild() }
    }

    /// Takes new settings; while shown, rebuilds and reads what a newly added widget needs.
    func update(_ preferences: WidgetPreferences) {
        guard preferences != self.preferences else { return }
        self.preferences = preferences
        guard presented || galleryOpen else { return }
        if (contains(.calendar) || galleryOpen) && events == nil { readCalendar() }
        readHelpers()
        rebuild()
    }

    /// Opens or closes the Add Widgets gallery. Opening it is the owner's choice, so its previews may
    /// read a calendar Volant may already read and fetch a forecast for a place or an allowed location;
    /// they never ask for access.
    func setGallery(_ open: Bool) {
        guard open != galleryOpen else { return }
        galleryOpen = open
        if open && presented && events == nil { readCalendar() }
        if open && presented { readHelpers() }
        if !open { gallery = []; onGalleryChange([]) }
        rebuild()
    }

    /// Starts following state for a launcher that was just shown. AI Chat streams status text and Herdr
    /// and Rex refresh every few seconds, so their changes are throttled; Active Time breaks stop counting
    /// while the owner is idle, so every card is rechecked every 15 seconds.
    func start() {
        guard !presented else { return }
        presented = true
        focus.$session.removeDuplicates().dropFirst().sink { [weak self] _ in self?.rebuildSoon() }.store(in: &subscriptions)
        breaks.$schedule.removeDuplicates().dropFirst().sink { [weak self] _ in self?.rebuildSoon() }.store(in: &subscriptions)
        breaks.$preferences.removeDuplicates().dropFirst().sink { [weak self] _ in self?.rebuildSoon() }.store(in: &subscriptions)
        notes.objectWillChange.debounce(for: .milliseconds(300), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.rebuild() }.store(in: &subscriptions)
        Publishers.Merge(servers.objectWillChange, worktrees.objectWillChange).debounce(for: .milliseconds(200), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.rebuild() }.store(in: &subscriptions)
        agentChanges.throttle(for: .seconds(1), scheduler: DispatchQueue.main, latest: true)
            .sink { [weak self] in self?.rebuildSoon() }.store(in: &subscriptions)
        let timer = Timer(timeInterval: 15, repeats: true) { [weak self] _ in self?.readHelpers(); self?.rebuild() }
        RunLoop.main.add(timer, forMode: .common)
        tick = timer
        if contains(.calendar) { readCalendar() }
        readHelpers()
        rebuild()
    }

    /// Stops following state when the launcher hides. Cards stay in memory for the next summon.
    func stop() {
        guard presented else { return }
        presented = false
        galleryOpen = false
        gallery = []
        subscriptions.removeAll()
        tick?.invalidate()
        tick = nil
        weather.cancel()
    }

    /// What opening a card, or one of its items, does; nil when it no longer exists.
    func command(for activation: WidgetActivation) -> WidgetCommand? {
        guard let widget = built.first(where: { $0.card.id == activation.cardID }) else { return nil }
        guard let item = activation.itemID else { return widget.primary }
        return widget.items[item]
    }

    /// What each item on a card's page lets the owner copy: a meeting's join link or a server's address.
    func copies(for cardID: String, page: Int = 0) -> [(itemID: String, item: String, text: String, link: Bool)] {
        guard let widget = built.first(where: { $0.card.id == cardID }) else { return [] }
        return widget.card.listItems(page: page).compactMap { item in
            switch widget.items[item.id] {
            case .openEvent(let event)?: event.joinURL.map { (item.id, item.title, $0.absoluteString, true) }
            case .openURL(let url)?: (item.id, item.title, url.absoluteString, false)
            default: nil
            }
        }
    }

    /// Asks for calendar access on the owner's request, then reads today's events if it was granted.
    func requestCalendarAccess() {
        requestCalendar { [weak self] _ in
            guard let self, self.presented else { return }
            self.readCalendar()
            self.rebuild()
        }
    }

    /// Lets the Weather widget ask for the owner's location, which shows the system prompt if it hasn't been answered.
    func useLocation() {
        locationRequested = true
        rebuild()
    }

    private func contains(_ kind: WidgetKind) -> Bool { preferences.contains(kind.rawValue) }

    private func readCalendar() {
        guard calendarStatus() == .fullAccess else { return }
        loadEvents { [weak self] entries in
            guard let self else { return }
            self.events = entries
            if self.presented { self.rebuild() }
        }
    }

    /// Asks the agent helper for servers and worktrees, only for widgets in the row or previewed in the
    /// gallery, and only while the launcher is shown. Each model throttles its own reads.
    private func readHelpers() {
        guard presented else { return }
        if contains(.servers) || galleryOpen { servers.refresh() }
        if contains(.worktrees) || galleryOpen { worktrees.refresh(folders: worktreeFolders()) }
        refreshExtensionWidgets()
    }

    /// Starts the next extension widget refresh that is due: one never refreshed, or older than its
    /// interval. One runs at a time, and none starts while another extension runs; the next waits for
    /// this one to finish or for the next 15-second check. A cancelled refresh is tried again later.
    private func refreshExtensionWidgets() {
        guard presented, extensionInFlight == nil else { return }
        let date = now()
        let sources = extensionSources()
        let placed = preferences.placements.compactMap { placement in sources.first { $0.placementID == placement.id } }
        guard let due = placed.first(where: { source in
            guard source.ready else { return false }
            guard let result = extensionResults[source.placementID] else { return true }
            return date.timeIntervalSince(result.at) >= TimeInterval(source.widget.refreshMinutes * 60)
        }) else { return }
        extensionInFlight = due.placementID
        let started = runExtension(due) { [weak self] result in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.extensionInFlight = nil
                switch result {
                case .success(let items):
                    self.extensionResults[due.placementID] = (items, self.now())
                    self.extensionFailures[due.placementID] = nil
                case .failure(ExtensionManager.ExtensionError.cancelled):
                    break
                case .failure(let error):
                    self.extensionFailures[due.placementID] = error.localizedDescription
                    if let previous = self.extensionResults[due.placementID] { self.extensionResults[due.placementID] = (previous.items, self.now()) }
                }
                self.rebuild()
                self.refreshExtensionWidgets()
            }
        }
        if !started { extensionInFlight = nil }
    }

    private func rebuildSoon() {
        Task { @MainActor [weak self] in self?.rebuild() }
    }

    /// One widget's card at a width, in the widget's color unless the builder chose another.
    private func build(_ kind: WidgetKind, width: WidgetWidth, at date: Date) -> BuiltWidget {
        var built = buildUncolored(kind, width: width, at: date)
        if built.card.color == nil { built.card.color = kind.color }
        return built
    }

    /// One widget's card at a width, from the state held now.
    private func buildUncolored(_ kind: WidgetKind, width: WidgetWidth, at date: Date) -> BuiltWidget {
        switch kind {
        case .calendar:
            let state = WidgetCards.calendarState(calendarStatus()) ?? events.map(WidgetCalendarState.events) ?? .loading
            return WidgetCards.calendar(state, width: width, now: date)
        case .weather:
            let place = preferences.weatherPlace.trimmingCharacters(in: .whitespacesAndNewlines)
            let undecided = place.isEmpty && WidgetCards.locationUndecided(locationStatus()) && !locationRequested
            let key = place.isEmpty ? "" : place.lowercased()
            var answer = undecided || !presented ? nil : weather.answer(for: place.isEmpty ? .here : .place(place))
            if let fresh = answer { lastWeather[key] = fresh } else if !undecided { answer = lastWeather[key] }
            return WidgetCards.weather(answer, place: place, locationUndecided: undecided, width: width)
        case .focus:
            return WidgetCards.focus(session: focus.session, schedule: breaks.schedule, breaks: breaks.preferences, width: width, now: date)
        case .notes:
            return WidgetCards.notes(notes.notes, width: width)
        case .servers:
            return WidgetCards.servers(servers.servers, loading: servers.loading && servers.servers.isEmpty, width: width)
        case .aiChat:
            return WidgetCards.aiChat(conversations(), width: width)
        case .herdr:
            return WidgetCards.herdr(herdr(), width: width)
        case .rex:
            return WidgetCards.rex(rex(), width: width)
        case .worktrees:
            return WidgetCards.worktrees(worktrees.worktrees, sizes: worktrees.sizes, measuring: worktrees.measuring,
                                         loading: worktrees.loading && worktrees.worktrees.isEmpty, width: width)
        }
    }

    /// An extension widget's card from what its source and last refresh hold.
    private func buildExtension(placementID: String, width: WidgetWidth, sources: [WidgetExtensionSource]) -> BuiltWidget {
        let state = sources.first { $0.placementID == placementID }.map { source in
            WidgetExtensionState(extensionID: source.extensionID, extensionName: source.extensionName, widget: source.widget, ready: source.ready,
                                 items: extensionResults[placementID]?.items, failure: extensionFailures[placementID])
        }
        return WidgetCards.extensionWidget(state, placementID: placementID, width: width)
    }

    /// Builds every placed widget in row order, and the gallery's previews while it is open, and
    /// reports whichever changed.
    func rebuild() {
        let date = now()
        let sources = extensionSources()
        let next = preferences.placements.compactMap { placement -> BuiltWidget? in
            if let kind = WidgetKind(rawValue: placement.id) { return build(kind, width: placement.width, at: date) }
            guard ExtensionWidget.parse(placementID: placement.id) != nil else { return nil }
            return buildExtension(placementID: placement.id, width: placement.width, sources: sources)
        }
        if next != built {
            built = next
            onChange(next.map(\.card))
        }
        guard galleryOpen else { return }
        let builtIn = WidgetKind.allCases.filter { !contains($0) }.map { build($0, width: $0.preferredWidth, at: date).card }
        let extensions = sources.filter { $0.ready && !preferences.contains($0.placementID) }.map { source in
            WidgetCard(id: source.placementID, title: source.widget.title, symbol: "puzzlepiece.extension", width: .third, content: .status(
                title: String(localized: "From \(source.extensionName, format: .verbatim)", comment: "Add Widgets gallery: the extension a widget comes from"),
                subtitle: String(localized: "Refreshes every \(source.widget.refreshMinutes, specifier: "%lld") minutes while the launcher is open.",
                                 comment: "Add Widgets gallery: how often an extension widget refreshes")), color: source.widget.widgetColor)
        }
        let previews = builtIn + extensions
        if previews != gallery {
            gallery = previews
            onGalleryChange(previews)
        }
    }
}
