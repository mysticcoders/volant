import Combine
import CoreLocation
import EventKit
import Foundation
import VolantCore

/// Keeps the launcher's widget cards current while the launcher is shown. Built-in widgets read state
/// Volant already holds (the Focus and Break controllers, the notes store); Next Meeting reads the
/// calendar only once access is granted, and Weather asks its own `WeatherStore`. Nothing is fetched
/// while the launcher is hidden, and cards live only in memory (ADR 0016). Used on the main thread only,
/// like the launcher model that owns it.
final class WidgetController {
    /// Receives the cards in row order whenever they change.
    var onChange: ([WidgetCard]) -> Void = { _ in }
    private(set) var preferences = WidgetPreferences()
    private(set) var built: [BuiltWidget] = []
    private var presented = false
    private var events: [EventEntry]?
    private var locationRequested = false
    private var subscriptions: Set<AnyCancellable> = []
    private var tick: Timer?

    private let focus: FocusController
    private let breaks: BreakController
    private let notes: NotesStore
    private let weather: WeatherStore
    private let calendarStatus: () -> EKAuthorizationStatus
    private let loadEvents: (@escaping ([EventEntry]) -> Void) -> Void
    private let requestCalendar: (@escaping (Bool) -> Void) -> Void
    private let locationStatus: () -> CLAuthorizationStatus
    private let now: () -> Date

    init(focus: FocusController, breaks: BreakController, notes: NotesStore, weather: WeatherStore = WeatherStore(),
         calendarStatus: @escaping () -> EKAuthorizationStatus = { CalendarAgenda.accessStatus },
         loadEvents: @escaping (@escaping ([EventEntry]) -> Void) -> Void,
         requestCalendar: @escaping (@escaping (Bool) -> Void) -> Void,
         locationStatus: @escaping () -> CLAuthorizationStatus = { CLLocationManager().authorizationStatus },
         now: @escaping () -> Date = Date.init) {
        self.focus = focus
        self.breaks = breaks
        self.notes = notes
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
        guard presented else { return }
        if contains(.calendar) && events == nil { readCalendar() }
        rebuild()
    }

    /// Starts following state for a launcher that was just shown.
    func start() {
        guard !presented else { return }
        presented = true
        focus.$session.removeDuplicates().dropFirst().sink { [weak self] _ in self?.rebuildSoon() }.store(in: &subscriptions)
        breaks.$schedule.removeDuplicates().dropFirst().sink { [weak self] _ in self?.rebuildSoon() }.store(in: &subscriptions)
        breaks.$preferences.removeDuplicates().dropFirst().sink { [weak self] _ in self?.rebuildSoon() }.store(in: &subscriptions)
        if contains(.notes) {
            notes.objectWillChange.debounce(for: .milliseconds(300), scheduler: DispatchQueue.main)
                .sink { [weak self] _ in self?.rebuild() }.store(in: &subscriptions)
        }
        // Active Time breaks stop counting while the owner is idle, so the countdown is rechecked now and then.
        let timer = Timer(timeInterval: 15, repeats: true) { [weak self] _ in self?.rebuild() }
        RunLoop.main.add(timer, forMode: .common)
        tick = timer
        if contains(.calendar) { readCalendar() }
        rebuild()
    }

    /// Stops following state when the launcher hides. Cards stay in memory for the next summon.
    func stop() {
        guard presented else { return }
        presented = false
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

    private func rebuildSoon() {
        Task { @MainActor [weak self] in self?.rebuild() }
    }

    /// Builds every placed widget in row order and reports the cards if they changed.
    func rebuild() {
        let date = now()
        var next: [BuiltWidget] = []
        for placement in preferences.placements {
            guard let kind = WidgetKind(rawValue: placement.id) else { continue }
            switch kind {
            case .calendar:
                let state = WidgetCards.calendarState(calendarStatus()) ?? events.map(WidgetCalendarState.events) ?? .loading
                next.append(WidgetCards.calendar(state, width: placement.width, now: date))
            case .weather:
                let place = preferences.weatherPlace.trimmingCharacters(in: .whitespacesAndNewlines)
                let undecided = place.isEmpty && WidgetCards.locationUndecided(locationStatus()) && !locationRequested
                let answer = undecided || !presented ? nil : weather.answer(for: place.isEmpty ? .here : .place(place))
                next.append(WidgetCards.weather(answer, place: place, locationUndecided: undecided, width: placement.width))
            case .focus:
                next.append(WidgetCards.focus(session: focus.session, schedule: breaks.schedule, breaks: breaks.preferences, width: placement.width, now: date))
            case .notes:
                next.append(WidgetCards.notes(notes.notes, width: placement.width))
            }
        }
        guard next != built else { return }
        built = next
        onChange(next.map(\.card))
    }
}
