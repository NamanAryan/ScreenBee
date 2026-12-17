import SwiftUI

/// Where a Calendar widget (or My Widgets) opens the in-app calendar.
struct CalendarRoute: Hashable {
    let setupID: UUID
    var day: Date? = nil
    var event: String? = nil
    var agenda = false
}

/// Month view with the selected day's agenda, drawn like the widget it belongs to.
struct CalendarScreen: View {
    @Environment(Library.self) private var library
    @Environment(CalendarModel.self) private var model
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    let route: CalendarRoute

    @State private var month = Date.now
    @State private var selected = Calendar.current.startOfDay(for: .now)
    @State private var slide: Edge = .trailing
    @State private var newDraft: EventDraft?
    @State private var detail: CalEvent?
    @State private var started = false

    private let cal = Calendar.current

    private var setup: Setup? { library.setups.first { $0.id == route.setupID } }
    private var config: CalendarConfig { setup.map(CalendarPlugin.config(of:)) ?? CalendarConfig() }

    var body: some View {
        let weeks = CalendarGridLayout.monthWeeks(month)
        let end = cal.date(byAdding: .day, value: 7, to: weeks.last ?? month) ?? month
        let _ = model.revision
        let events = model.events(config, from: weeks.first ?? month, to: end)
        let agenda = CalendarGridLayout.events(on: selected, in: events)

        VStack(spacing: 0) {
            topBar
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        monthBar
                        grid(weeks: weeks, events: events)
                        agendaSection(agenda)
                            .id("agenda")
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 40)
                }
                .onAppear {
                    guard !started else { return }
                    started = true
                    if let day = route.day { selected = cal.startOfDay(for: day); month = day }
                    if route.agenda {
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(350))
                            withAnimation { proxy.scrollTo("agenda", anchor: .top) }
                        }
                    }
                    if let id = route.event { detail = model.find(id, near: route.day ?? .now) }
                    #if DEBUG
                    if UserDefaults.standard.bool(forKey: "sbNewEvent") { newDraft = EventDraft(day: selected, destination: model.effectiveDestination) }
                    #endif
                }
            }
        }
        .background(Palette.canvas)
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden()
        .sheet(item: $detail) { e in
            EventDetailView(event: e).environment(model)
        }
        .sheet(item: Binding(get: { newDraft.map { DraftBox(draft: $0) } }, set: { newDraft = $0?.draft })) { box in
            EventEditorView(draft: box.draft, original: nil).environment(model)
        }
        .sensoryFeedback(.selection, trigger: selected)
        .gesture(DragGesture(minimumDistance: 30).onEnded { v in
            guard abs(v.translation.width) > abs(v.translation.height) * 1.5 else { return }
            step(v.translation.width < 0 ? 1 : -1)
        })
    }

    // MARK: Bars

    private var topBar: some View {
        HStack(spacing: 10) {
            Button { dismiss() } label: {
                HStack(spacing: 2) {
                    Image(systemName: "chevron.left").font(.system(size: 17, weight: .bold))
                    Text("My Widgets").handFont(16, weight: 600, relativeTo: .body).lineLimit(1)
                }
                .foregroundStyle(Palette.ink)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(SquishStyle(scale: 0.92))
            Spacer()
            if setup != nil {
                Button {
                    state.widgetsPath.append(.edit(route.setupID))
                } label: {
                    Label("Customize widget", systemImage: "slider.horizontal.3")
                        .labelStyle(.iconOnly)
                        .font(.system(size: 17, weight: .semibold))
                        .frame(width: 42, height: 38)
                }
                .buttonStyle(SketchButtonStyle(fill: Palette.surface, radius: 12, seed: 14))
                .accessibilityLabel("Customize widget")
            }
            Button {
                newDraft = EventDraft(day: selected, destination: model.effectiveDestination)
            } label: {
                Image(systemName: "plus").font(.system(size: 18, weight: .bold)).frame(width: 42, height: 38)
            }
            .buttonStyle(SketchButtonStyle(radius: 12))
            .accessibilityLabel("New event")
        }
        .padding(.leading, 12)
        .padding(.trailing, 16)
        .padding(.vertical, 6)
    }

    private var monthBar: some View {
        HStack(spacing: 4) {
            Text(month, format: .dateTime.month(.wide).year())
                .handFont(26, weight: 800, relativeTo: .title2)
                .foregroundStyle(Palette.ink)
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer()
            if !cal.isDate(selected, inSameDayAs: .now) || !cal.isDate(month, equalTo: .now, toGranularity: .month) {
                Button("Today") {
                    slide = month > .now ? .leading : .trailing
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                        month = .now
                        selected = cal.startOfDay(for: .now)
                    }
                }
                .handFont(15, weight: 700, relativeTo: .body)
                .foregroundStyle(Palette.actionText)
                .padding(.horizontal, 8)
                .frame(minHeight: 44)
                .transition(.opacity.combined(with: .scale(scale: 0.8)))
            }
            arrow("chevron.left", label: "Previous month") { step(-1) }
            arrow("chevron.right", label: "Next month") { step(1) }
        }
        .animation(.snappy, value: month)
    }

    private func arrow(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 16, weight: .bold)).foregroundStyle(Palette.ink).frame(width: 40, height: 40)
        }
        .buttonStyle(SquishStyle(scale: 0.85))
        .accessibilityLabel(label)
    }

    private func step(_ n: Int) {
        guard let next = cal.date(byAdding: .month, value: n, to: month) else { return }
        slide = n > 0 ? .trailing : .leading
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
            month = next
            // Keep the same day number when possible.
            let day = min(cal.component(.day, from: selected), cal.range(of: .day, in: .month, for: next)?.count ?? 28)
            var c = cal.dateComponents([.year, .month], from: next)
            c.day = day
            selected = cal.date(from: c) ?? next
        }
    }

    // MARK: Grid

    private func grid(weeks: [Date], events: [CalEvent]) -> some View {
        let look = setup.map { SetupContent.look(for: $0) } ?? WidgetLook.make(style: SetupStyle())
        return CalendarGridView(weeks: weeks, events: events, month: month, today: .now, selected: selected,
                                look: look, grid: config.grid, size: .app,
                                interaction: .select { day in
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                        selected = day
                                        if !cal.isDate(day, equalTo: month, toGranularity: .month) { month = day }
                                    }
                                })
            .frame(height: CGFloat(weeks.count) * 76 + 24)
            .padding(12)
            .background(look.background)
            .clipShape(.rect(cornerRadius: 22, style: .continuous))
            .overlay {
                SketchRect(radius: 22, seed: 61).stroke(Palette.ink, lineWidth: 1.6)
            }
            .forcedScheme(look.scheme)
            .id(cal.component(.month, from: month) + cal.component(.year, from: month) * 12)
            .transition(.asymmetric(insertion: .move(edge: slide).combined(with: .opacity),
                                    removal: .move(edge: slide == .trailing ? .leading : .trailing).combined(with: .opacity)))
    }

    // MARK: Agenda

    private func agendaSection(_ items: [CalEvent]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(selected, format: .dateTime.weekday(.wide).day().month(.wide))
                    .handFont(19, weight: 750, relativeTo: .headline)
                    .foregroundStyle(Palette.ink)
                if cal.isDateInToday(selected) {
                    Text("Today").appFont(13, .semibold).foregroundStyle(Palette.actionText)
                }
                Spacer()
                Text(items.isEmpty ? "" : "\(items.count) event\(items.count == 1 ? "" : "s")")
                    .appFont(13).foregroundStyle(Palette.ink2)
            }
            .padding(.horizontal, 4)
            .accessibilityAddTraits(.isHeader)

            if items.isEmpty {
                Button {
                    newDraft = EventDraft(day: selected, destination: model.effectiveDestination)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "plus.circle.fill").font(.system(size: 20))
                        Text("Nothing planned. Add an event").appFont(15, .medium)
                        Spacer()
                    }
                    .foregroundStyle(Palette.actionText)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 56)
                    .contentShape(Rectangle())
                    .sketchCard(radius: 16, seed: 77)
                }
                .buttonStyle(SquishStyle(scale: 0.97))
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, e in
                        Button { detail = e } label: { AgendaRow(event: e, day: selected) }
                            .buttonStyle(.plain)
                        if i < items.count - 1 {
                            Rectangle().fill(Palette.ink.opacity(0.1)).frame(height: 1).padding(.horizontal, 16)
                        }
                    }
                }
                .sketchCard(radius: 16, seed: 78)
            }
            if !model.hasAccess && model.status != .notDetermined && config.phoneCalendarFilter?.isEmpty != true {
                Text("iPhone calendars are off for ScreenBee, so only ScreenBee events show. Turn on Full Access in Settings › Apps › ScreenBee › Calendars.")
                    .appFont(12.5, relativeTo: .caption)
                    .foregroundStyle(Palette.ink2)
                    .padding(.horizontal, 6)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: selected)
    }
}

private struct DraftBox: Identifiable {
    let id = UUID()
    let draft: EventDraft
}

/// One event in the agenda: colour, time, title and where it lives.
struct AgendaRow: View {
    let event: CalEvent
    let day: Date

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            RoundedRectangle(cornerRadius: 2).fill(event.color).frame(width: 4).padding(.vertical, 2)
            VStack(alignment: .leading, spacing: 3) {
                Text(event.title.isEmpty ? "New event" : event.title)
                    .appFont(16, .semibold).foregroundStyle(Palette.ink).multilineTextAlignment(.leading)
                Text([event.location, event.calendarTitle].filter { !$0.isEmpty }.joined(separator: " · "))
                    .appFont(13).foregroundStyle(Palette.ink2).lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                Text(timeText).appFont(13, .semibold).monospacedDigit().foregroundStyle(Palette.ink)
                if event.isRecurring { Image(systemName: "repeat").font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.ink2) }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Show details")
    }

    private var timeText: String {
        let cal = Calendar.current
        if event.isAllDay { return "All day" }
        let startsToday = cal.isDate(event.start, inSameDayAs: day)
        let endsToday = cal.isDate(event.end.addingTimeInterval(-1), inSameDayAs: day)
        switch (startsToday, endsToday) {
        case (true, true): return event.start.formatted(date: .omitted, time: .shortened)
        case (true, false): return "From " + event.start.formatted(date: .omitted, time: .shortened)
        case (false, true): return "Until " + event.end.formatted(date: .omitted, time: .shortened)
        default: return "All day"
        }
    }
}
