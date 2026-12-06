import AppKit
import Observation
import SwiftUI

@Observable
@MainActor
final class AppModel {
    enum Phase: Equatable {
        case idle
        case scanning(done: Int, total: Int)
        case ready
        case executing(String)
    }

    var subscriptions: [Subscription] = []
    var phase: Phase = .idle
    var errorMessage: String?
    var selection: Subscription.ID? {
        didSet {
            // Newsletter, die du selbst angeklickt hast, gelten als „gesehen“
            if let id = selection, !autoSelecting { seen.insert(id) }
        }
    }
    /// Angesehene Newsletter (bleibt beim Neu-Einlesen erhalten)
    var seen: Set<String> = []
    private var autoSelecting = false

    /// Wählt einen Newsletter aus, ohne ihn als gesehen zu markieren.
    private func autoSelect(_ id: Subscription.ID?) {
        autoSelecting = true
        selection = id
        autoSelecting = false
    }
    var search = ""
    var report: RunReport?
    var showConfirm = false
    /// Ausführliche Rückfrage mit Liste für große Auswahlen
    var showBigConfirm = false

    /// Ab hier zeigt die Rückfrage eine Liste je Newsletter und will ausdrücklich bestätigt werden.
    var isLargeSelection: Bool {
        plannedTrash >= 100 || subscriptions.filter { $0.action != .behalten }.count >= 5
    }

    func requestExecute() {
        if isLargeSelection { showBigConfirm = true } else { showConfirm = true }
    }
    var showReport = false
    /// Markierte Mail rechts (für Leertaste/Pfeiltasten)
    var focusedMailID: String?
    /// Mail, deren Vorschau gerade offen ist
    var previewMailID: String? {
        didSet {
            // Beim Schließen Markierung lösen, damit ein erneuter Klick auf dieselbe Mail wieder öffnet
            if previewMailID == nil, let old = oldValue {
                lastPreviewedMailID = old
                focusedMailID = nil
            }
        }
    }
    var lastPreviewedMailID: String?
    /// In der Vorschau Bilder aus dem Internet laden?
    var previewLoadsImages = false

    var visible: [Subscription] {
        guard !search.isEmpty else { return subscriptions }
        return subscriptions.filter {
            $0.name.localizedCaseInsensitiveContains(search) || $0.domain.localizedCaseInsensitiveContains(search)
        }
    }

    var selectedSubscription: Subscription? {
        subscriptions.first { $0.id == selection }
    }

    // MARK: - Vorschau

    var plannedUnsubscribe: Int {
        subscriptions.filter { $0.action == .abmeldenUndLoeschen }.count
    }

    var plannedTrash: Int {
        subscriptions.filter { $0.action != .behalten }.reduce(0) { $0 + $1.selected.count }
    }

    var summary: String {
        var parts: [String] = []
        let u = plannedUnsubscribe, t = plannedTrash
        if u > 0 { parts.append("\(u) Newsletter abmelden") }
        if t > 0 { parts.append("\(t) \(t == 1 ? "Mail" : "Mails") in den Papierkorb") }
        return parts.isEmpty ? "Noch nichts ausgewählt" : parts.joined(separator: " · ")
    }

    // MARK: - Bindings

    func actionBinding(_ id: String) -> Binding<AboAction> {
        Binding(
            get: { self.subscriptions.first { $0.id == id }?.action ?? .behalten },
            set: { value in
                if let i = self.subscriptions.firstIndex(where: { $0.id == id }) {
                    self.subscriptions[i].action = value
                }
            })
    }

    func mailBinding(sub id: String, mail: String) -> Binding<Bool> {
        Binding(
            get: { self.subscriptions.first { $0.id == id }?.selected.contains(mail) ?? false },
            set: { on in
                guard let i = self.subscriptions.firstIndex(where: { $0.id == id }) else { return }
                if on { self.subscriptions[i].selected.insert(mail) } else { self.subscriptions[i].selected.remove(mail) }
            })
    }

    func selectAll(_ id: String, adsOnly: Bool) {
        guard let i = subscriptions.firstIndex(where: { $0.id == id }) else { return }
        let items = adsOnly ? subscriptions[i].ads : subscriptions[i].items
        subscriptions[i].selected = Set(items.map(\.id))
    }

    func selectNone(_ id: String) {
        guard let i = subscriptions.firstIndex(where: { $0.id == id }) else { return }
        subscriptions[i].selected = []
    }

    /// Setzt alle sichtbaren Einträge auf eine Aktion.
    func setAllVisible(_ action: AboAction) {
        let ids = Set(visible.map(\.id))
        for i in subscriptions.indices where ids.contains(subscriptions[i].id) {
            subscriptions[i].action = action
        }
    }

    // MARK: - Scannen

    func scan() async {
        errorMessage = nil
        phase = .scanning(done: 0, total: 0)
        do {
            let inboxes = try await Task.detached { try MailBridge.listInboxes() }.value
            let total = inboxes.reduce(0) { $0 + $1.count }
            phase = .scanning(done: 0, total: total)
            var items: [MailItem] = []
            var done = 0
            for inbox in inboxes where inbox.count > 0 {
                let base = done
                let raws = try await Task.detached {
                    try MailBridge.scanMailbox(inbox) { n in
                        Task { @MainActor in self.phase = .scanning(done: base + n, total: total) }
                    }
                }.value
                items += raws.map(Classifier.makeItem)
                done += inbox.count
                phase = .scanning(done: done, total: total)
            }
            subscriptions = Classifier.group(items)
            autoSelect(subscriptions.first?.id)
            phase = .ready
        } catch {
            if error.localizedDescription.hasPrefix("Kein Zugriff auf Mail") {
                MailZugriff.shared.abgelehntGemeldet()
            } else {
                errorMessage = error.localizedDescription
            }
            phase = subscriptions.isEmpty ? .idle : .ready
        }
    }

    // MARK: - Ausführen

    func execute() async {
        let todo = subscriptions.filter { $0.action != .behalten }
        guard !todo.isEmpty else { return }
        var report = RunReport()

        // 1. Abmelden
        let toUnsubscribe = todo.filter { $0.action == .abmeldenUndLoeschen }
        for (n, sub) in toUnsubscribe.enumerated() {
            phase = .executing("Abmelden \(n + 1) von \(toUnsubscribe.count): \(sub.name)")
            let targets = sub.unsubscribeTargets
            if targets.isEmpty {
                report.failed.append(.init(name: sub.name, detail: "Keine Abmeldeadresse in den Mails gefunden – bitte im Newsletter selbst abmelden.", url: nil))
                continue
            }
            for target in targets {
                let outcome = await Unsubscriber.perform(target)
                switch outcome {
                case .done(let text): report.done.append(.init(name: sub.name, detail: targets.count > 1 ? "\(text) · Liste \(target.listKey)" : text, url: nil))
                case .confirm(let url): report.pending.append(.init(name: sub.name, detail: "Auf der Webseite die Abmeldung bestätigen", url: url))
                case .failed(let text): report.failed.append(.init(name: sub.name, detail: text, url: target.httpsURL))
                }
            }
        }

        // 2. Ausgewählte Mails in den Papierkorb
        let mails = todo.flatMap(\.selectedItems)
        if !mails.isEmpty {
            phase = .executing("\(mails.count) Mails in den Papierkorb …")
            do {
                report.trashed = try await Task.detached { try MailBridge.moveToTrash(mails) }.value
            } catch {
                report.trashError = error.localizedDescription
            }
        }

        // 3. Liste aktualisieren
        let trashedIDs = report.trashError == nil ? Set(mails.map(\.id)) : []
        let unsubscribedIDs = Set(toUnsubscribe.map(\.id))
        for i in subscriptions.indices {
            if unsubscribedIDs.contains(subscriptions[i].id) { subscriptions[i].unsubscribed = true }
            if subscriptions[i].action != .behalten {
                subscriptions[i].items.removeAll { trashedIDs.contains($0.id) }
                subscriptions[i].selected.subtract(trashedIDs)
            }
            subscriptions[i].action = .behalten
        }
        subscriptions.removeAll { $0.items.isEmpty }
        if let sel = selection, !subscriptions.contains(where: { $0.id == sel }) { autoSelect(subscriptions.first?.id) }

        self.report = report
        phase = .ready
        showReport = true
    }
}

/// Leertaste = Vorschau auf/zu (wie in Mail und im Finder), egal wo im Fenster der Fokus liegt –
/// außer beim Tippen in ein Textfeld.
@MainActor
enum SpaceKeyMonitor {
    private static var token: Any?

    static func install(_ model: AppModel) {
        guard token == nil else { return }
        token = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.keyCode == 49,   // Leertaste
                  event.modifierFlags.intersection([.command, .option, .control]).isEmpty else { return event }
            if let responder = event.window?.firstResponder as? NSTextView, responder.isEditable { return event }
            if model.previewMailID != nil {
                model.previewMailID = nil
                return nil
            }
            guard let sub = model.selectedSubscription else { return event }
            let id = (model.focusedMailID ?? model.lastPreviewedMailID).flatMap { f in sub.items.contains { $0.id == f } ? f : nil } ?? sub.items.first?.id
            guard let id else { return event }
            model.focusedMailID = id
            model.previewMailID = id
            return nil
        }
    }
}
