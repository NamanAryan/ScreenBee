import EventKit
import SwiftUI

/// An event's details with Edit, Delete and (for ScreenBee events) Move to an iPhone calendar.
struct EventDetailView: View {
    @Environment(CalendarModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let event: CalEvent

    @State private var editing = false
    @State private var confirmDelete = false
    @State private var error: String?

    private var draft: EventDraft? {
        switch event.source {
        case .local(let id): model.localEvent(id).map { EventDraft($0, occurrence: event.start) }
        case .phone: model.phoneEvent(event).map(EventDraft.init)
        }
    }

    var body: some View {
        let _ = model.revision
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(alignment: .top, spacing: 12) {
                        RoundedRectangle(cornerRadius: 3).fill(event.color).frame(width: 6, height: 44)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(event.title.isEmpty ? "New event" : event.title)
                                .handFont(26, weight: 800, relativeTo: .title2)
                                .foregroundStyle(Palette.ink)
                            Text(when).appFont(15).foregroundStyle(Palette.ink2)
                        }
                    }
                    if let d = draft {
                        FormSection {
                            if !d.location.isEmpty { FormRow("Location") { Text(d.location).lineLimit(2) } }
                            FormRow("Calendar") { Text(event.isLocal ? "Only in ScreenBee" : event.calendarTitle) }
                            if d.repeatRule != .never { FormRow("Repeat") { Text(d.repeatRule.label) } }
                            if !d.alerts.isEmpty { FormRow("Alerts") { Text(d.alerts.map(AlertOption.label).joined(separator: ", ")).lineLimit(2) } }
                        }
                        if !d.notes.isEmpty {
                            FormSection("Notes") {
                                Text(d.notes).appFont(15).foregroundStyle(Palette.ink).padding(16).frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    if !event.isEditable {
                        Label("This calendar is read-only, so the event can’t be changed here.", systemImage: "lock.fill")
                            .appFont(14).foregroundStyle(Palette.ink2)
                    } else {
                        FormSection {
                            if draft != nil {
                                FormButtonRow(title: "Edit event", systemImage: "pencil") { editing = true }
                            }
                            if event.isLocal && model.hasAccess && !model.writableCalendars.isEmpty {
                                Menu {
                                    ForEach(model.writableCalendars) { c in
                                        Button(c.title) { move(to: c.id) }
                                    }
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: "arrow.up.forward.app")
                                        Text("Move to an \(Platform.device) calendar")
                                        Spacer()
                                    }
                                    .appFont(16, .medium)
                                    .foregroundStyle(Palette.actionText)
                                    .padding(.horizontal, 16)
                                    .frame(minHeight: 48)
                                    .contentShape(Rectangle())
                                }
                            }
                            FormButtonRow(title: "Delete event", systemImage: "trash", role: .destructive) { confirmDelete = true }
                        }
                        if event.isLocal && model.hasAccess {
                            Text("Moving copies the event (and its repeats) to that calendar, then removes it from ScreenBee.")
                                .appFont(12.5, relativeTo: .caption).foregroundStyle(Palette.ink2).padding(.horizontal, 6)
                        }
                    }
                }
                .padding(20)
            }
            .background(Palette.canvas)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .sheet(isPresented: $editing) {
                if let d = draft {
                    EventEditorView(draft: d, original: event, onDone: { dismiss() }).environment(model)
                }
            }
            .confirmationDialog("Delete this event?", isPresented: $confirmDelete, titleVisibility: .visible) {
                if event.isRecurring {
                    Button("Delete this event only", role: .destructive) { delete(.thisEvent) }
                    Button("Delete all future events", role: .destructive) { delete(.futureEvents) }
                } else {
                    Button("Delete event", role: .destructive) { delete(.thisEvent) }
                }
            }
            .alert(error ?? "", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") {} }
        }
        .presentationDetents([.medium, .large])
    }

    private var when: String {
        let cal = Calendar.current
        if event.isAllDay {
            let last = cal.startOfDay(for: event.end.addingTimeInterval(-1))
            let first = event.start.formatted(.dateTime.weekday(.wide).day().month(.wide))
            return cal.isDate(event.start, inSameDayAs: last) ? "\(first) · All day"
                : "\(first) – \(last.formatted(.dateTime.day().month(.wide))) · All day"
        }
        if cal.isDate(event.start, inSameDayAs: event.end) {
            return "\(event.start.formatted(.dateTime.weekday(.wide).day().month(.wide))) · "
                + "\(event.start.formatted(date: .omitted, time: .shortened)) – \(event.end.formatted(date: .omitted, time: .shortened))"
        }
        return "\(event.start.formatted(date: .abbreviated, time: .shortened)) – \(event.end.formatted(date: .abbreviated, time: .shortened))"
    }

    private func delete(_ scope: CalendarModel.Scope) {
        do { try model.delete(event, scope: scope); dismiss() } catch { self.error = error.localizedDescription }
    }

    private func move(to id: String) {
        do { try model.move(event, to: id); dismiss() } catch { self.error = error.localizedDescription }
    }
}

/// New or edited event, with native date and time pickers.
struct EventEditorView: View {
    @Environment(CalendarModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var draft: EventDraft
    let original: CalEvent?
    var onDone: (() -> Void)? = nil

    @State private var askScope = false
    @State private var error: String?
    @FocusState private var titleFocused: Bool

    private var isNew: Bool { original == nil }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    FormSection {
                        TextField("Title", text: $draft.title)
                            .appFont(17, .semibold)
                            .foregroundStyle(Palette.ink)
                            .focused($titleFocused)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 50)
                        FormField("Location", text: $draft.location)
                    }
                    FormSection {
                        FormToggleRow("All-day", isOn: $draft.isAllDay.animation())
                        dateRow("Starts", selection: Binding(get: { draft.start }, set: { new in
                            // Keep the length when the start moves.
                            let length = draft.end.timeIntervalSince(draft.start)
                            draft.start = new
                            draft.end = new.addingTimeInterval(max(0, length))
                        }))
                        dateRow("Ends", selection: $draft.end, from: draft.start)
                    }
                    FormSection {
                        FormRow("Repeat") {
                            Picker("Repeat", selection: $draft.repeatRule.animation()) {
                                ForEach(RepeatRule.allCases) { Text($0.label).tag($0) }
                            }
                            .labelsHidden()
                            .tint(Palette.actionText)
                        }
                        if draft.repeatRule != .never {
                            FormToggleRow("End repeat", isOn: Binding(
                                get: { draft.repeatUntil != nil },
                                set: { draft.repeatUntil = $0 ? Calendar.current.date(byAdding: .month, value: 3, to: draft.start) : nil }
                            ).animation())
                            if let until = draft.repeatUntil {
                                dateRow("Last day", selection: Binding(get: { until }, set: { draft.repeatUntil = $0 }), from: draft.start, dateOnly: true)
                            }
                        }
                    }
                    FormSection {
                        alertRow("Alert", index: 0)
                        if !draft.alerts.isEmpty { alertRow("Second alert", index: 1) }
                    }
                    if isNew { destinationSection }
                    FormSection("Notes") {
                        TextField("Notes", text: $draft.notes, axis: .vertical)
                            .appFont(16)
                            .lineLimit(3...8)
                            .padding(16)
                    }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Palette.canvas)
            .navigationTitle(isNew ? "New event" : "Edit event")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isNew ? "Add" : "Save") { if original?.isRecurring == true { askScope = true } else { save(.thisEvent) } }
                        .fontWeight(.bold)
                        .disabled(!draft.isValid)
                }
            }
            .confirmationDialog("This is a repeating event.", isPresented: $askScope, titleVisibility: .visible) {
                Button("Save for this event only") { save(.thisEvent) }
                Button(original?.isLocal == true ? "Save for all events" : "Save for future events") { save(.futureEvents) }
            }
            .alert(error ?? "", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") {} }
            .onAppear { if isNew { titleFocused = true } }
        }
        .tint(Palette.ink)
    }

    private func dateRow(_ label: String, selection: Binding<Date>, from: Date? = nil, dateOnly: Bool = false) -> some View {
        HStack {
            Text(label).appFont(16).foregroundStyle(Palette.ink)
            Spacer()
            Group {
                if let from {
                    DatePicker(label, selection: selection, in: from..., displayedComponents: dateOnly || draft.isAllDay ? [.date] : [.date, .hourAndMinute])
                } else {
                    DatePicker(label, selection: selection, displayedComponents: draft.isAllDay ? [.date] : [.date, .hourAndMinute])
                }
            }
            .labelsHidden()
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
    }

    private func alertRow(_ label: String, index: Int) -> some View {
        FormRow(label) {
            Picker(label, selection: Binding<Int>(
                get: { index < draft.alerts.count ? draft.alerts[index] : -1 },
                set: { v in
                    withAnimation {
                        if v < 0 { if index < draft.alerts.count { draft.alerts.remove(at: index) } }
                        else if index < draft.alerts.count { draft.alerts[index] = v }
                        else { draft.alerts.append(v) }
                    }
                }
            )) {
                Text("None").tag(-1)
                ForEach(AlertOption.allCases) { Text($0.label).tag($0.rawValue) }
            }
            .labelsHidden()
            .tint(Palette.actionText)
        }
    }

    @ViewBuilder private var destinationSection: some View {
        FormSection("Save to", footer: footer) {
            FormRow("Calendar") {
                DestinationPicker(title: "Calendar", selection: $draft.destination, calendars: model.writableCalendars)
            }
            if model.status == .notDetermined {
                FormButtonRow(title: "Connect \(Platform.device) calendars", systemImage: "calendar.badge.plus") {
                    Task { await model.connect() }
                }
            }
        }
    }

    private var footer: String {
        switch draft.destination {
        case .local: "Kept on this \(Platform.device) only. No calendar access needed."
        case .phone: "Saved in your \(Platform.device) calendar; its account syncs it to your other devices."
        }
    }

    private func save(_ scope: CalendarModel.Scope) {
        do {
            try model.save(draft, original: original, scope: scope)
            if !draft.alerts.isEmpty, original?.isLocal ?? (draft.destination == .local) {
                Task { await LocalAlerts.requestIfNeeded(); LocalAlerts.schedule(model.local) }
            }
            dismiss()
            onDone?()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// Where events are saved. A menu with a one-line label, so long calendar names
/// (Google calendars are often named after the email address) don't wrap the row.
struct DestinationPicker: View {
    let title: String
    @Binding var selection: EventDestination
    let calendars: [PhoneCalendar]

    private var name: String {
        if case .phone(let id) = selection, let c = calendars.first(where: { $0.id == id }) { return c.title }
        return "Only in ScreenBee"
    }

    var body: some View {
        Menu {
            Picker(title, selection: $selection) {
                Text("Only in ScreenBee").tag(EventDestination.local)
                ForEach(calendars) { c in
                    Text(c.title).tag(EventDestination.phone(c.id))
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(name)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 12, weight: .semibold))
            }
            .foregroundStyle(Palette.actionText)
            .frame(maxWidth: 190, alignment: .trailing)
        }
        .accessibilityLabel(title)
        .accessibilityValue(name)
    }
}
