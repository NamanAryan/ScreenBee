import Foundation
import Observation
import WidgetKit

/// The app's in-memory list of setups. Every change is saved and widgets are refreshed.
@MainActor @Observable
final class Library {
    private(set) var setups: [Setup]
    /// False if setups.json existed but couldn't be read. Photo cleanup is then disabled.
    private let loadedCleanly: Bool

    init() {
        let result = SetupStore.loadResult(backupOnError: true)
        setups = result.setups
        loadedCleanly = result.ok
    }

    func save(_ setup: Setup) {
        var s = setup
        s.updatedAt = .now
        if let i = setups.firstIndex(where: { $0.id == s.id }) {
            setups[i] = s
        } else {
            setups.append(s)
        }
        persist()
    }

    func delete(_ ids: [UUID]) {
        setups.removeAll { ids.contains($0.id) }
        persist()
    }

    func duplicate(_ setup: Setup) {
        var copy = setup
        copy.id = UUID()
        copy.name += " copy"
        save(copy)
    }

    /// Adds backup setups; same id replaces.
    func merge(_ incoming: [Setup]) {
        for s in incoming {
            if let i = setups.firstIndex(where: { $0.id == s.id }) { setups[i] = s } else { setups.append(s) }
        }
        persist()
    }

    func replaceAll(_ incoming: [Setup]) {
        setups = incoming
        persist()
    }

    var photoCount: Int { referencedFiles.count }

    private var referencedFiles: Set<String> {
        Set(setups.flatMap { Plugins.plugin(for: $0.kind)?.anyFiles($0) ?? [] })
    }

    private func persist() {
        do { try SetupStore.save(setups) } catch { print("ScreenBee: save failed: \(error)") }
        // Only clean up unused photos when we're sure we know every setup.
        let allKnown = setups.allSatisfy { Plugins.plugin(for: $0.kind) != nil }
        if loadedCleanly && allKnown {
            PhotoStore.garbageCollect(keep: referencedFiles)
        }
        WidgetCenter.shared.reloadAllTimelines()
    }
}
