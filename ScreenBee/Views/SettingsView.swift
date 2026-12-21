import SwiftUI

struct SettingsView: View {
    @Environment(Library.self) private var library
    @Environment(CalendarModel.self) private var calendar
    @Environment(\.openURL) private var openURL
    @State private var showImporter = false
    @State private var pending: Backup?
    @State private var message: String?
    @AppStorage("appearance") private var appearance: Appearance = .light

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ScreenHeader(title: "Settings", subtitle: "Backups and the small print.")
                        .padding(.top, 10)
                    VStack(alignment: .leading, spacing: 24) {
                        EditorGroup("Appearance") {
                            SketchSegmented(options: Appearance.allCases, selection: $appearance, label: \.label)
                            Text("Widgets follow their own mode, set in each widget’s Style tab.")
                                .appFont(13, relativeTo: .caption)
                                .foregroundStyle(Palette.ink2)
                                .padding(.horizontal, 4)
                        }
                        calendarSection
                        FormSection("Backup", footer: "One file with every setup and photo. Save it to Files, AirDrop it to your Mac, keep it anywhere.") {
                            ShareLink(item: BackupExport(setups: library.setups), preview: SharePreview("ScreenBee backup")) {
                                rowLabel("Export backup", "square.and.arrow.up")
                            }
                            .buttonStyle(.plain)
                            .disabled(library.setups.isEmpty)
                            .opacity(library.setups.isEmpty ? 0.45 : 1)
                            FormButtonRow(title: "Import backup", systemImage: "square.and.arrow.down") { showImporter = true }
                        }
                        FormSection("On this \(Platform.device)") {
                            FormRow("Setups") { Text("\(library.setups.count)") }
                            FormRow("Photos") { Text("\(library.photoCount)") }
                        }
                        FormSection("About", footer: "Your widgets and photos stay on this \(Platform.device). ScreenBee has no account. “Get a random quote” looks one up online, and sends nothing about you. Weather looks up the place you pick, or roughly where you are if you choose that, and sends nothing else.") {
                            FormRow("Version") { Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–") }
                            Text("Weather by [Open-Meteo.com](https://open-meteo.com), CC BY 4.0. Random quotes from ZenQuotes.io. Sample flower photo by Vultilion, CC BY 2.0, via scikit-learn sample images. Shantell Sans, Gaegu, Caveat, Patrick Hand, Instrument Serif, Nunito and JetBrains Mono fonts under the SIL Open Font License 1.1.")
                                .appFont(13)
                                .foregroundStyle(Palette.ink2)
                                .tint(Palette.actionText)
                                .padding(16)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 24)
                    .padding(.bottom, 28)
                }
                .readableWidth()
            }
            .clearsTabBar()
            .background(Palette.canvas)
            .hidesSystemBar()
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
                do {
                    pending = try Backup.read(result.get())
                } catch {
                    message = "That file isn’t a ScreenBee backup."
                }
            }
            .confirmationDialog(
                "Import \(pending?.setups.count ?? 0) setups?",
                isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
                titleVisibility: .visible
            ) {
                Button("Add to my setups") { apply(replace: false) }
                Button("Replace everything", role: .destructive) { apply(replace: true) }
                Button("Cancel", role: .cancel) { pending = nil }
            } message: {
                Text("Replacing deletes setups that aren’t in the backup.")
            }
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK") {}
            }
        }
    }

    @ViewBuilder private var calendarSection: some View {
        @Bindable var calendar = calendar
        FormSection("Calendar", footer: calendarFooter) {
            switch calendar.status {
            case .fullAccess:
                FormRow("\(Platform.device) calendars") { Label("Connected", systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
            case .notDetermined:
                FormButtonRow(title: "Connect \(Platform.device) calendars", systemImage: "calendar.badge.plus") {
                    Task { await calendar.connect() }
                }
            default:
                FormButtonRow(title: "Allow calendar access in Settings", systemImage: "gear") {
                    if let u = Platform.settingsURL { openURL(u) }
                }
            }
            FormRow("Save new events to") {
                DestinationPicker(title: "Save new events to", selection: $calendar.destination, calendars: calendar.writableCalendars)
            }
        }
    }

    private var calendarFooter: String {
        let base = "“Only in ScreenBee” events stay on this \(Platform.device) and need no access. Events in \(Platform.device) calendars sync through their own accounts (iCloud, Google…); ScreenBee uploads nothing. Each Calendar widget picks which calendars it shows."
        return calendar.status == .denied || calendar.status == .restricted
            ? "Calendar access is off, so only ScreenBee events show. " + base : base
    }

    private func rowLabel(_ title: String, _ icon: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
            Text(title)
            Spacer()
        }
        .appFont(16, .medium)
        .foregroundStyle(Palette.actionText)
        .padding(.horizontal, 16)
        .frame(minHeight: 48)
        .contentShape(Rectangle())
    }

    private func apply(replace: Bool) {
        guard let backup = pending else { return }
        backup.restoreFiles()
        if replace { library.replaceAll(backup.setups) } else { library.merge(backup.setups) }
        message = "Imported \(backup.setups.count) setups."
        pending = nil
    }
}
