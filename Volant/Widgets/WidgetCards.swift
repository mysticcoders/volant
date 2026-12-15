import CoreLocation
import EventKit
import Foundation
import VolantCore

/// What opening a widget or one of its items does. The launcher model carries it out.
enum WidgetCommand: Equatable {
    /// Types a query into the launcher, such as `focus` or `weather in Lisbon`.
    case query(String)
    case openEvent(EventEntry)
    case openCalendar
    case requestCalendarAccess
    case openCalendarPrivacy
    case useLocation
    case openNote(String)
    case openSettings
    /// Opens a listening server's localhost address in the default browser.
    case openURL(URL)
    /// Shows one AI Chat conversation, found again by identity when opened.
    case openConversation(ObjectIdentifier)
    /// Opens AI Chat as the `ai` command does.
    case openAIChat
    /// Focuses a Herdr pane, revalidated by the agent helper as the `herdr` list does.
    case focusPane(AgentSession)
    /// Focuses a Rex pane by session and block, revalidated in the helper's script as the `rex` list does.
    case focusRexPane(RexPane)
    /// Enters an extension's list in the launcher, with the widget's query.
    case openExtension(id: String, query: String)
    /// Opens Settings › Extensions, where an extension is turned on or its hosts approved.
    case openExtensionSettings
}

/// A card and what each part of it opens: `primary` for the card, `items` by item identity.
struct BuiltWidget: Equatable {
    var card: WidgetCard
    var primary: WidgetCommand?
    var items: [String: WidgetCommand] = [:]
}

/// What the AI Chat widget shows of one running conversation.
struct WidgetConversation: Equatable {
    let id: ObjectIdentifier
    let provider: String
    let status: String
    let needsPermission: Bool
}

/// What the Herdr widget knows: whether it's connected, still connecting, and the panes it reported.
struct WidgetHerdrState: Equatable {
    var connected: Bool
    var busy: Bool
    var message: String
    var sessions: [AgentSession]
}

/// What the Rex widget knows: whether it's reading, still loading, a problem to show, and the panes.
/// Only pane identity, folder, program and state; never screen text.
struct WidgetRexState: Equatable {
    var connected: Bool
    var loading: Bool
    var problem: String?
    var panes: [RexPane]
}

/// What an extension widget knows: the extension and widget it comes from, whether they can run now,
/// and the rows its last refresh returned, kept in memory only.
struct WidgetExtensionState: Equatable {
    var extensionID: String
    var extensionName: String
    var widget: ExtensionWidget
    var ready: Bool
    var items: [ExtensionItem]?
    var failure: String?
}

/// Whether the calendar can be read, and what it held when it last was.
enum WidgetCalendarState: Equatable {
    case loading
    case notDetermined
    case denied
    case events([EventEntry])
}

/// Builds the built-in widgets' cards from state Volant already holds. Pure: the clock, calendar and
/// inputs come in, so tests drive every state without EventKit, WeatherKit or a running session.
enum WidgetCards {
    static let calendarTitle = String(localized: "Next Meeting", comment: "Launcher widget title: the owner's upcoming calendar events")
    static let weatherTitle = String(localized: "Weather", comment: "Launcher widget title: the forecast for the owner's place")
    static let focusTitle = String(localized: "Focus", comment: "Launcher widget title while a Focus session runs, or when nothing runs")
    static let breaksTitle = String(localized: "Breaks", comment: "Launcher widget title while counting to the next break or during one")
    static let notesTitle = String(localized: "Recent Notes", comment: "Launcher widget title: the notes edited most recently")
    static let serversTitle = String(localized: "Servers", comment: "Launcher widget title: the owner's listening dev servers")
    static let worktreesTitle = String(localized: "Worktrees", comment: "Launcher widget title: the owner's linked git worktrees")
    static let aiChatTitle = String(localized: "AI Chat", comment: "Launcher widget title: the owner's running AI Chat conversations")
    static let herdrTitle = String(localized: "Herdr", comment: "Launcher widget title: coding agent panes in Herdr; Herdr is a product name")
    static let rexTitle = String(localized: "Rex", comment: "Launcher widget title: terminal panes in Rex; Rex is a product name")

    /// The widget's name, as Manage Widgets lists it.
    static func title(_ kind: WidgetKind) -> String {
        switch kind {
        case .calendar: calendarTitle
        case .weather: weatherTitle
        case .focus: String(localized: "Focus and Breaks", comment: "Manage Widgets: the widget showing a running Focus session or the next break")
        case .notes: notesTitle
        case .servers: serversTitle
        case .worktrees: worktreesTitle
        case .aiChat: aiChatTitle
        case .herdr: herdrTitle
        case .rex: rexTitle
        }
    }

    /// An extension widget: the extension's rows as a list card, each with its tone as a colored dot and its
    /// first badge at the end, opening its link. Until the extension is ready, the card says how to set
    /// it up; a refresh that failed keeps the last rows, or says so when there are none.
    static func extensionWidget(_ state: WidgetExtensionState?, placementID: String, width: WidgetWidth) -> BuiltWidget {
        let symbol = "puzzlepiece.extension"
        guard let state else {
            return BuiltWidget(card: WidgetCard(id: placementID, title: String(localized: "Extension Widget", comment: "Widget title when its extension isn't installed"),
                                                symbol: symbol, width: width, content: .status(
                title: String(localized: "Extension Not Installed", comment: "Extension widget whose extension was removed"),
                subtitle: String(localized: "Install it again from the Extension Catalog, or remove this widget.", comment: "Extension widget: what to do when its extension is gone"))),
                               primary: .openExtensionSettings)
        }
        let title = state.widget.title
        let primary = WidgetCommand.openExtension(id: state.extensionID, query: state.widget.runQuery)
        guard state.ready else {
            return BuiltWidget(card: WidgetCard(id: placementID, title: title, symbol: symbol, width: width, content: .status(
                title: String(localized: "Set Up Extension", comment: "Extension widget whose extension is off or needs approvals"),
                subtitle: String(localized: "Turn on \(state.extensionName, format: .verbatim) and approve its sites in Settings › Extensions.",
                                 comment: "Extension widget: how to let its extension run; the value is the extension's name")),
                color: state.widget.widgetColor), primary: .openExtensionSettings)
        }
        guard let rows = state.items else {
            if let failure = state.failure {
                return BuiltWidget(card: WidgetCard(id: placementID, title: title, symbol: symbol, width: width, content: .status(
                    title: String(localized: "Couldn’t Refresh", comment: "Extension widget whose refresh failed"), subtitle: failure),
                    color: state.widget.widgetColor), primary: primary)
            }
            return BuiltWidget(card: WidgetCard(id: placementID, title: title, symbol: symbol, width: width, content: .list([]), isLoading: true,
                                                color: state.widget.widgetColor), primary: primary)
        }
        if state.widget.drawsStats || state.widget.drawsBoxes {
            let figures = statFigures(rows, boxes: state.widget.drawsBoxes)
            var card = WidgetCard(id: placementID, title: title, symbol: symbol, width: width, content: .stats(figures), color: state.widget.widgetColor)
            card.emptyTitle = String(localized: "Nothing to Show", comment: "Extension widget whose extension returned no rows")
            return BuiltWidget(card: card, primary: primary)
        }
        var items: [String: WidgetCommand] = [:]
        var seen = Set<String>()
        let list = rows.prefix(WidgetLimits.maximumItems).enumerated().map { index, row -> WidgetListItem in
            var id = "row:" + (row.url ?? row.title)
            if !seen.insert(id).inserted { id += "#\(index)" }
            let url = row.url.flatMap(URL.init(string:))
            if let url { items[id] = .openURL(url) }
            let tone = row.tone.flatMap(ExtensionItemTone.init(rawValue:))
            return WidgetListItem(id: id, title: row.title, subtitle: row.subtitle, symbol: tone == nil ? nil : "circle.fill",
                                  accessory: row.badges?.first?.text, opens: url != nil, color: tone?.widgetColor)
        }
        var card = WidgetCard(id: placementID, title: title, symbol: symbol, width: width, content: .list(Array(list)), color: state.widget.widgetColor)
        card.emptyTitle = String(localized: "Nothing to Show", comment: "Extension widget whose extension returned no rows")
        return BuiltWidget(card: card, primary: primary, items: items)
    }

    /// An extension's rows as figures for a stats widget: the row's first badge as the figure, else its
    /// progress as a whole percentage, else its subtitle; the title names it, and progress draws its ring.
    /// A row with none of these has nothing to show as a figure and is left out. For a `boxes` widget only
    /// rows with boxes become figures, each drawn as its grid.
    static func statFigures(_ rows: [ExtensionItem], boxes: Bool = false) -> [WidgetStat] {
        rows.prefix(WidgetLimits.maximumItems).enumerated().compactMap { index, row in
            let value = row.badges?.first?.text ?? row.progress.map { ($0 as Double).formatted(.percent.precision(.fractionLength(0))) } ?? row.subtitle
            guard let value, !boxes || row.boxes != nil else { return nil }
            return WidgetStat(id: "stat:\(index)", title: row.title, value: value, fraction: row.progress, boxes: boxes ? row.boxes : nil)
        }
    }

    /// Rex sessions, each as one row with its pane count, and under it, indented, each of its terminals
    /// that waits for the owner or failed, with the terminal's own title. Sessions with something pending
    /// come first; a session row focuses its most urgent pane, a terminal row that terminal.
    static func rex(_ state: WidgetRexState, width: WidgetWidth) -> BuiltWidget {
        let id = WidgetKind.rex.rawValue, symbol = WidgetKind.rex.symbol
        if let problem = state.problem {
            return BuiltWidget(card: WidgetCard(id: id, title: rexTitle, symbol: symbol, width: width, content: .status(
                title: String(localized: "Rex Unavailable", comment: "Rex widget when its panes can't be read; Rex is a product name"), subtitle: problem)),
                               primary: .query("rex"))
        }
        if state.loading && state.panes.isEmpty || !state.connected {
            return BuiltWidget(card: WidgetCard(id: id, title: rexTitle, symbol: symbol, width: width, content: .list([]), isLoading: true), primary: .query("rex"))
        }
        func color(_ state: RexState) -> WidgetColor {
            switch state {
            case .blocked: .orange
            case .error: .red
            case .done: .blue
            case .working: .green
            case .idle: .gray
            }
        }
        var sessions: [(id: String, label: String, panes: [RexPane])] = []
        for pane in state.panes {
            if let index = sessions.firstIndex(where: { $0.id == pane.sessionID }) { sessions[index].panes.append(pane) }
            else { sessions.append((pane.sessionID, pane.sessionLabel, [pane])) }
        }
        let ranked = sessions.enumerated().map { offset, session in
            (session, session.panes.enumerated().sorted { ($0.element.state, $0.offset) < ($1.element.state, $1.offset) }.map(\.element), offset)
        }.sorted { ($0.1.first?.state ?? .idle, $0.2) < ($1.1.first?.state ?? .idle, $1.2) }
        var items: [String: WidgetCommand] = [:]
        var rows: [WidgetListItem] = []
        for (session, panes, _) in ranked {
            guard let urgent = panes.first else { continue }
            let rowID = "session:" + session.id
            items[rowID] = .focusRexPane(urgent)
            rows.append(WidgetListItem(id: rowID, title: session.label,
                                       subtitle: String(localized: "Panes: \(panes.count, specifier: "%lld")", comment: "Rex widget: how many panes a session has"),
                                       symbol: "circle.fill", color: color(urgent.state)))
            for pane in panes where [.blocked, .error].contains(pane.state) {
                items[pane.id] = .focusRexPane(pane)
                rows.append(WidgetListItem(id: pane.id, title: pane.label, subtitle: pane.program ?? pane.project, symbol: "circle.fill",
                                           accessory: pane.state.title, color: color(pane.state), indented: true))
            }
        }
        var card = WidgetCard(id: id, title: rexTitle, symbol: symbol, width: width, content: .list(Array(rows.prefix(WidgetLimits.maximumItems))))
        card.emptyTitle = String(localized: "No Rex Panes", comment: "Rex widget when Rex has no panes open; Rex is a product name")
        card.emptySubtitle = String(localized: "Panes open in Rex show here.", comment: "Rex widget: what it lists; Rex is a product name")
        return BuiltWidget(card: card, primary: .query("rex"), items: items)
    }

    /// Running AI Chat conversations, the ones waiting for a permission first.
    static func aiChat(_ conversations: [WidgetConversation], width: WidgetWidth) -> BuiltWidget {
        let ordered = conversations.enumerated().sorted { ($0.element.needsPermission ? 0 : 1, $0.offset) < ($1.element.needsPermission ? 0 : 1, $1.offset) }.map(\.element)
        var items: [String: WidgetCommand] = [:]
        let rows = ordered.prefix(WidgetLimits.maximumItems).map { conversation -> WidgetListItem in
            let id = "conversation-\(UInt(bitPattern: conversation.id))"
            items[id] = .openConversation(conversation.id)
            return WidgetListItem(id: id, title: conversation.provider, subtitle: conversation.status,
                                  symbol: conversation.needsPermission ? "hand.raised.fill" : "bubble.left.fill",
                                  accessory: conversation.needsPermission ? String(localized: "Needs you", comment: "AI Chat widget: a conversation waits for the owner's permission") : nil,
                                  color: conversation.needsPermission ? .orange : nil)
        }
        var card = WidgetCard(id: WidgetKind.aiChat.rawValue, title: aiChatTitle, symbol: WidgetKind.aiChat.symbol, width: width, content: .list(Array(rows)))
        card.emptyTitle = String(localized: "No Conversations", comment: "AI Chat widget when no conversation is running")
        card.emptySubtitle = String(localized: "Press Return to start one.", comment: "AI Chat widget: how to start a conversation")
        return BuiltWidget(card: card, primary: .openAIChat, items: items)
    }

    /// Herdr's agent panes, the waiting ones first, colored by state; each focuses its pane.
    static func herdr(_ state: WidgetHerdrState, width: WidgetWidth) -> BuiltWidget {
        let id = WidgetKind.herdr.rawValue, symbol = WidgetKind.herdr.symbol
        guard state.connected else {
            if state.busy {
                return BuiltWidget(card: WidgetCard(id: id, title: herdrTitle, symbol: symbol, width: width, content: .list([]), isLoading: true), primary: .query("herdr"))
            }
            return BuiltWidget(card: WidgetCard(id: id, title: herdrTitle, symbol: symbol, width: width, content: .status(
                title: String(localized: "Not Connected", comment: "Herdr widget when Volant isn't connected to Herdr"), subtitle: state.message)),
                               primary: .query("herdr"))
        }
        let rank: (AgentSession) -> Int = { $0.agentStatus == "blocked" ? 0 : $0.agentStatus == "working" ? 1 : 2 }
        let ordered = state.sessions.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map(\.element)
        var items: [String: WidgetCommand] = [:]
        let rows = ordered.prefix(WidgetLimits.maximumItems).map { session -> WidgetListItem in
            items[session.id] = .focusPane(session)
            let waiting = session.agentStatus == "blocked"
            return WidgetListItem(id: session.id, title: session.project, subtitle: session.agent, symbol: "circle.fill",
                                  accessory: waiting ? String(localized: "Waiting", comment: "Herdr widget: an agent pane waits for the owner") : nil,
                                  color: waiting ? .orange : session.agentStatus == "working" ? .green : .gray)
        }
        var card = WidgetCard(id: id, title: herdrTitle, symbol: symbol, width: width, content: .list(Array(rows)))
        card.emptyTitle = String(localized: "No Agent Panes", comment: "Herdr widget when Herdr reports no coding agent panes")
        card.emptySubtitle = String(localized: "Coding agents running in Herdr show here.", comment: "Herdr widget: what it lists; Herdr is a product name")
        return BuiltWidget(card: card, primary: .query("herdr"), items: items)
    }

    /// The owner's dev servers and other listening apps, runtimes first and never macOS's own
    /// services; each opens its localhost address.
    static func servers(_ servers: [ListeningServer], loading: Bool, width: WidgetWidth) -> BuiltWidget {
        let shown = ListeningServers.arrange(servers).filter { $0.kind != .system }.prefix(WidgetLimits.maximumItems)
        var items: [String: WidgetCommand] = [:]
        let rows = shown.map { server -> WidgetListItem in
            items[server.id] = .openURL(server.url)
            return WidgetListItem(id: server.id, title: server.folderName ?? server.process, subtitle: server.displayName,
                                  symbol: "circle.fill", accessory: ":\(server.port)", color: .green)
        }
        var card = WidgetCard(id: WidgetKind.servers.rawValue, title: serversTitle, symbol: WidgetKind.servers.symbol, width: width,
                              content: .list(Array(rows)), isLoading: loading)
        card.emptyTitle = String(localized: "No Servers Running", comment: "Servers widget when nothing of the owner's is listening")
        card.emptySubtitle = String(localized: "Start a dev server and it shows here.", comment: "Servers widget: what it lists")
        return BuiltWidget(card: card, primary: .query("servers"), items: items)
    }

    /// How many linked worktrees there are, the disk they use so far, and how many are stale; narrow cards drop the last.
    static func worktrees(_ worktrees: [Worktree], sizes: [String: Int64], measuring: Bool, loading: Bool, width: WidgetWidth) -> BuiltWidget {
        let live = worktrees.filter { !$0.stale }
        let bytes = live.compactMap { sizes[$0.path] }.reduce(0, +)
        let disk = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
        let stats = worktrees.isEmpty ? [] : [
            WidgetStat(id: "worktrees", title: worktreesTitle, value: "\(live.count)"),
            WidgetStat(id: "disk", title: String(localized: "On Disk", comment: "Worktrees widget: disk space the worktrees use"), value: disk, isStale: measuring),
            WidgetStat(id: "stale", title: String(localized: "Stale", comment: "Worktrees section: registered with git, folder gone"), value: "\(worktrees.count - live.count)"),
        ]
        var card = WidgetCard(id: WidgetKind.worktrees.rawValue, title: worktreesTitle, symbol: WidgetKind.worktrees.symbol, width: width,
                              content: .stats(stats), isLoading: loading)
        card.emptyTitle = String(localized: "No Worktrees", comment: "Worktrees widget when no linked git worktree was found")
        card.emptySubtitle = String(localized: "Linked git worktrees show here.", comment: "Worktrees widget: what it counts")
        return BuiltWidget(card: card, primary: .query("worktrees"))
    }

    /// Today's meetings still to come, soonest first, with how soon the next one starts. Occurrences of a
    /// recurring event share its identifier, so each row's identity adds the occurrence's start.
    static func calendar(_ state: WidgetCalendarState, width: WidgetWidth, now: Date, calendar: Calendar = .current) -> BuiltWidget {
        let id = WidgetKind.calendar.rawValue, symbol = WidgetKind.calendar.symbol
        switch state {
        case .loading:
            return BuiltWidget(card: WidgetCard(id: id, title: calendarTitle, symbol: symbol, width: width, content: .list([]), isLoading: true), primary: .openCalendar)
        case .notDetermined:
            return BuiltWidget(card: WidgetCard(id: id, title: calendarTitle, symbol: symbol, width: width, content: .status(
                title: String(localized: "Allow Calendar Access", comment: "Next Meeting widget before the owner has answered Volant's calendar access request"),
                subtitle: String(localized: "Press Return to show your next meetings here.", comment: "Next Meeting widget: how to grant calendar access"))),
                               primary: .requestCalendarAccess)
        case .denied:
            return BuiltWidget(card: WidgetCard(id: id, title: calendarTitle, symbol: symbol, width: width, content: .status(
                title: String(localized: "Calendar Access Is Off", comment: "Next Meeting widget when the owner declined calendar access"),
                subtitle: String(localized: "Allow Volant in System Settings › Privacy & Security › Calendars.", comment: "Next Meeting widget: where to turn calendar access back on"))),
                               primary: .openCalendarPrivacy)
        case .events(let events):
            let today = events.filter { !$0.isAllDay && $0.end > now && ($0.start <= now || calendar.isDate($0.start, inSameDayAs: now)) }
            var items: [String: WidgetCommand] = [:]
            let rows = today.prefix(WidgetLimits.maximumItems).map { event -> WidgetListItem in
                let id = "\(event.id)@\(Int(event.start.timeIntervalSince1970))"
                items[id] = .openEvent(event)
                return WidgetListItem(id: id, title: event.title, subtitle: timeRange(event),
                                      symbol: event.joinURL == nil ? "calendar" : "video", accessory: soon(event, now: now), color: event.color)
            }
            var card = WidgetCard(id: id, title: calendarTitle, symbol: symbol, width: width, content: .list(Array(rows)))
            if rows.isEmpty {
                card.emptyTitle = String(localized: "No More Meetings Today", comment: "Next Meeting widget when today has no events left")
                if let next = events.first(where: { !$0.isAllDay && !calendar.isDate($0.start, inSameDayAs: now) && $0.start > now }) {
                    let time = next.start.formatted(date: .omitted, time: .shortened)
                    card.emptySubtitle = String(localized: "Tomorrow: \(next.title, format: .verbatim) at \(time, format: .verbatim)",
                                                comment: "Next Meeting widget: tomorrow's first event and its start time, such as Tomorrow: Standup at 9:30 AM")
                }
            }
            return BuiltWidget(card: card, primary: .openCalendar, items: items)
        }
    }

    /// The forecast for the owner's place, or why there is none.
    static func weather(_ answer: WeatherStore.Answer?, place: String, locationUndecided: Bool, width: WidgetWidth) -> BuiltWidget {
        let id = WidgetKind.weather.rawValue, symbol = WidgetKind.weather.symbol
        let trimmed = place.trimmingCharacters(in: .whitespacesAndNewlines)
        let query = trimmed.isEmpty ? "weather" : "weather in \(trimmed)"
        if trimmed.isEmpty && locationUndecided {
            return BuiltWidget(card: WidgetCard(id: id, title: weatherTitle, symbol: symbol, width: width, content: .status(
                title: String(localized: "Use Your Location?", comment: "Weather widget before the owner has answered Volant's location request"),
                subtitle: String(localized: "Press Return to allow, or set a place in Settings › Widgets.", comment: "Weather widget: how to give it a place"))),
                               primary: .useLocation)
        }
        switch answer {
        case nil:
            return BuiltWidget(card: WidgetCard(id: id, title: weatherTitle, symbol: symbol, width: width, content: .list([]), isLoading: true), primary: .query(query))
        case .needsLocation:
            return BuiltWidget(card: WidgetCard(id: id, title: weatherTitle, symbol: symbol, width: width, content: .status(
                title: String(localized: "Location Is Off", comment: "Weather widget when Volant may not use the owner's location"),
                subtitle: String(localized: "Set a place in Settings › Widgets.", comment: "Weather widget: where to choose a place instead"))),
                               primary: .openSettings)
        case .message(let message):
            return BuiltWidget(card: WidgetCard(id: id, title: weatherTitle, symbol: symbol, width: width, content: .status(title: message, subtitle: nil)),
                               primary: .query(query))
        case .report(let report):
            let forecast = report.forecast
            var range: String?
            if let high = forecast.high ?? forecast.days?.first?.high, let low = forecast.low ?? forecast.days?.first?.low {
                let highText = ExtensionItemForecast.degrees(high), lowText = ExtensionItemForecast.degrees(low)
                range = String(localized: "H: \(highText, format: .verbatim)  L: \(lowText, format: .verbatim)",
                               comment: "Weather card: today's high and low temperatures, such as H: 19° L: 9°")
            }
            let content = WidgetForecast(
                place: forecast.place, temperature: forecast.temperature.map { ExtensionItemForecast.degrees($0) } ?? "–",
                condition: forecast.condition, symbol: forecast.symbol.flatMap(ExtensionItemSymbol.init(rawValue:))?.systemName, range: range,
                hourly: (forecast.hours ?? []).prefix(12).map(\.temperature),
                markLight: report.markLight, markDark: report.markDark, legalURL: report.legalURL)
            return BuiltWidget(card: WidgetCard(id: id, title: weatherTitle, symbol: symbol, width: width, content: .forecast(content)), primary: .query(query))
        }
    }

    /// The running Focus session; otherwise the running break or the time to the next one.
    static func focus(session: FocusSession?, schedule: BreakSchedule, breaks: BreakPreferences, width: WidgetWidth, now: Date) -> BuiltWidget {
        let id = WidgetKind.focus.rawValue
        if let session {
            let goal = session.setup.goal.trimmingCharacters(in: .whitespacesAndNewlines)
            let paused = String(localized: "Paused", comment: "Focus widget: the session is paused")
            var timer = WidgetTimer(title: goal.isEmpty ? String(localized: "Focus session", comment: "Focus widget: a session without a goal") : goal,
                                    subtitle: session.isPaused ? paused : nil)
            if let minutes = session.setup.minutes, let remaining = session.remaining(at: now) {
                timer.endsAt = now.addingTimeInterval(remaining)
                timer.duration = TimeInterval(minutes) * 60
                if session.isPaused { timer.pausedAt = now }
            } else {
                let pausedNow = session.pausedAt.map { now.timeIntervalSince($0) } ?? 0
                let elapsed = max(0, now.timeIntervalSince(session.startedAt) - session.pausedTotal - pausedNow)
                timer.startedAt = now.addingTimeInterval(-elapsed)
                if session.isPaused { timer.pausedAt = now }
            }
            return BuiltWidget(card: WidgetCard(id: id, title: focusTitle, symbol: "scope", width: width, content: .timer(timer)), primary: .query("focus"))
        }
        if let remaining = schedule.breakRemaining(at: now) {
            let timer = WidgetTimer(title: String(localized: "On a break", comment: "Breaks widget: a break is running"),
                                    endsAt: now.addingTimeInterval(remaining), duration: TimeInterval(breaks.breakMinutes) * 60)
            return BuiltWidget(card: WidgetCard(id: id, title: breaksTitle, symbol: "cup.and.saucer", width: width, content: .timer(timer), color: .green), primary: .query("breaks"))
        }
        if let due = schedule.secondsUntilDue(at: now, settings: breaks) {
            let timer = WidgetTimer(title: String(localized: "Next break", comment: "Breaks widget: counting down to the next break"),
                                    endsAt: now.addingTimeInterval(due), duration: TimeInterval(breaks.intervalMinutes) * 60)
            return BuiltWidget(card: WidgetCard(id: id, title: breaksTitle, symbol: "cup.and.saucer", width: width, content: .timer(timer), color: .green), primary: .query("breaks"))
        }
        if breaks.enabled && schedule.isPaused(at: now) {
            return BuiltWidget(card: WidgetCard(id: id, title: breaksTitle, symbol: "cup.and.saucer", width: width, content: .status(
                title: String(localized: "Breaks Paused", comment: "Breaks widget while the owner has paused breaks"), subtitle: nil), color: .green), primary: .query("breaks"))
        }
        return BuiltWidget(card: WidgetCard(id: id, title: focusTitle, symbol: "scope", width: width, content: .status(
            title: String(localized: "Nothing Running", comment: "Focus widget when no Focus session or break timer runs"),
            subtitle: String(localized: "Press Return to start a Focus session.", comment: "Focus widget: how to start a session"))), primary: .query("focus"))
    }

    /// The notes edited most recently, newest first.
    static func notes(_ notes: [Note], width: WidgetWidth) -> BuiltWidget {
        let recent = notes.sorted { $0.modified > $1.modified }.prefix(WidgetLimits.maximumItems)
        var items: [String: WidgetCommand] = [:]
        let rows = recent.map { note -> WidgetListItem in
            items[note.id] = .openNote(note.id)
            return WidgetListItem(id: note.id, title: note.title, symbol: "doc.text",
                                  accessory: note.modified.formatted(.relative(presentation: .numeric, unitsStyle: .narrow)))
        }
        var card = WidgetCard(id: WidgetKind.notes.rawValue, title: notesTitle, symbol: WidgetKind.notes.symbol, width: width, content: .list(Array(rows)))
        card.emptyTitle = String(localized: "No Notes Yet", comment: "Recent Notes widget when there are no notes")
        card.emptySubtitle = String(localized: "Type note in the launcher to write one.", comment: "Recent Notes widget: how to start a note; note is a typed command and stays in English")
        return BuiltWidget(card: card, primary: .query("note "), items: items)
    }

    /// A meeting's start and end, in the Mac's time format.
    static func timeRange(_ event: EventEntry) -> String {
        "\(event.start.formatted(date: .omitted, time: .shortened)) – \(event.end.formatted(date: .omitted, time: .shortened))"
    }

    /// "Now" for a meeting under way, "in 12 min" within the hour, otherwise nothing.
    static func soon(_ event: EventEntry, now: Date) -> String? {
        if event.start <= now { return String(localized: "Now", comment: "Next Meeting widget: the meeting has started") }
        guard event.start.timeIntervalSince(now) < 3600 else { return nil }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter.localizedString(for: event.start, relativeTo: now)
    }

    /// The calendar state the widget can show without asking for anything.
    static func calendarState(_ status: EKAuthorizationStatus) -> WidgetCalendarState? {
        switch status {
        case .fullAccess: nil
        case .notDetermined: .notDetermined
        default: .denied
        }
    }

    /// Whether the owner hasn't yet answered Volant's location request.
    static func locationUndecided(_ status: CLAuthorizationStatus) -> Bool { status == .notDetermined }
}
