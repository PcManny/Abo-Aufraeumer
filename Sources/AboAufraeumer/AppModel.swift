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
    var gedaechtnis = Gedaechtnis.laden()
    var autostart = Autostart.an
    /// Wann vor diesem Einlesen zuletzt eingelesen wurde
    var vorherigerScan: Date?

    var trotzAbmeldungAnzahl: Int { subscriptions.filter(\.trotzAbmeldung).count }
    var neueAnzahl: Int { subscriptions.reduce(0) { $0 + $1.neu } }

    func autostartSetzen(_ ein: Bool) {
        if let fehler = Autostart.setzen(ein) { errorMessage = fehler }
        autostart = Autostart.an
    }

    /// Beim Start: Autostart einmalig einschalten und gleich den Eingang prüfen.
    private var gestartet = false
    func beimStart() async {
        guard !gestartet else { return }
        gestartet = true
        if !UserDefaults.standard.bool(forKey: "AutostartAngeboten") {
            UserDefaults.standard.set(true, forKey: "AutostartAngeboten")
            if !Autostart.an { _ = Autostart.setzen(true) }
            autostart = Autostart.an
        }
        guard MailZugriff.shared.stand == .erlaubt, phase == .idle else { return }
        // Direkt nach dem Hochfahren Mail etwas Zeit lassen, die Postfächer abzurufen
        if ProcessInfo.processInfo.systemUptime < 300 {
            phase = .scanning(done: 0, total: 0)
            try? await Task.sleep(for: .seconds(45))
        }
        await scan()
        NSApp.activate()
        NSApp.requestUserAttention(.informationalRequest)
    }

    /// Ergänzt die Liste um das, was sich die App gemerkt hat.
    private func mitGedaechtnisAbgleichen() {
        var geaendert = false
        for i in subscriptions.indices {
            let id = subscriptions[i].id
            if let seit = vorherigerScan {
                subscriptions[i].neu = subscriptions[i].items.filter { $0.date > seit }.count
            }
            guard var eintrag = gedaechtnis.absender[id] else { continue }
            subscriptions[i].abgemeldetAm = eintrag.abgemeldetAm
            if let am = eintrag.abgemeldetAm {
                subscriptions[i].unsubscribed = true
                let grenze = am.addingTimeInterval(Gedaechtnis.karenz)
                if subscriptions[i].ads.contains(where: { $0.date > grenze }) {
                    subscriptions[i].trotzAbmeldung = true
                    if !eintrag.immerLoeschen { eintrag.immerLoeschen = true; geaendert = true }
                }
            }
            subscriptions[i].immerLoeschen = eintrag.immerLoeschen
            if eintrag.immerLoeschen, !subscriptions[i].ads.isEmpty {
                subscriptions[i].action = subscriptions[i].vorschlag
                subscriptions[i].selected = Set(subscriptions[i].ads.map(\.id))
            }
            gedaechtnis.absender[id] = eintrag
        }
        if geaendert { gedaechtnis.speichern() }
        // Wichtiges nach oben: erst „kommt trotz Abmeldung“, dann Absender mit neuen Mails
        subscriptions = subscriptions.enumerated().sorted { a, b in
            let ra = a.element.trotzAbmeldung ? 0 : (a.element.neu > 0 ? 1 : 2)
            let rb = b.element.trotzAbmeldung ? 0 : (b.element.neu > 0 ? 1 : 2)
            return ra != rb ? ra < rb : a.offset < b.offset
        }.map(\.element)
    }

    func immerLoeschenSetzen(_ id: String, _ ein: Bool) {
        guard let i = subscriptions.firstIndex(where: { $0.id == id }) else { return }
        subscriptions[i].immerLoeschen = ein
        var eintrag = gedaechtnis.absender[id] ?? .init(name: subscriptions[i].name)
        eintrag.immerLoeschen = ein
        gedaechtnis.absender[id] = eintrag
        gedaechtnis.speichern()
        if ein, !subscriptions[i].ads.isEmpty {
            subscriptions[i].action = subscriptions[i].vorschlag
            subscriptions[i].selected = Set(subscriptions[i].ads.map(\.id))
        }
    }
    var phase: Phase = .idle
    var errorMessage: String?
    /// Links markierte Newsletter (⌘-Klick und ⇧-Klick markieren mehrere)
    var selection: Set<Subscription.ID> = [] {
        didSet {
            guard selection != oldValue else { return }
            rechtsAktiv = false
            // Newsletter, die du selbst angeklickt hast, gelten als „gesehen“
            if !autoSelecting { seen.formUnion(selection) }
            // Markierung und Vorschau rechts gehören zum vorigen Newsletter
            focusedMailIDs = []
            if previewMailID != nil { previewMailID = nil }
        }
    }
    /// Markierte Newsletter, die gerade in der Liste stehen (bei einer Suche nur die Treffer)
    var markierte: [Subscription] { visible.filter { selection.contains($0.id) } }
    /// Angesehene Newsletter (bleibt beim Neu-Einlesen erhalten)
    var seen: Set<String> = []
    private var autoSelecting = false

    /// Wählt einen Newsletter aus, ohne ihn als gesehen zu markieren.
    private func autoSelect(_ id: Subscription.ID?) {
        autoSelecting = true
        selection = id.map { [$0] } ?? []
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
    /// Markierte Mails rechts (für Leertaste/Pfeiltasten, mit ⌘ oder ⇧ auch mehrere)
    var focusedMailIDs: Set<String> = [] {
        didSet { if !focusedMailIDs.isEmpty { rechtsAktiv = true } }
    }
    /// Wurde zuletzt rechts bei den Mails geklickt? Dann gilt ⌘ A dort, sonst links.
    private var rechtsAktiv = false

    /// ⌘ oder ⇧ ist gerade gedrückt: Klicks sollen dann nur markieren
    var markierTaste = false

    var alleMarkiert: Bool { !visible.isEmpty && markierte.count == visible.count }

    /// Alle Newsletter in der Liste markieren (bei einer Suche nur die Treffer)
    func alleNewsletterMarkieren() { selection = Set(visible.map(\.id)) }

    /// ⌘ A: rechts alle Mails, wenn dort zuletzt geklickt wurde, sonst links alle Newsletter
    func allesMarkieren() {
        if rechtsAktiv, let sub = selectedSubscription {
            focusedMailIDs = Set(sub.items.map(\.id))
        } else {
            alleNewsletterMarkieren()
        }
    }
    /// Mail, deren Vorschau gerade offen ist
    var previewMailID: String? {
        didSet {
            // Beim Schließen Markierung lösen, damit ein erneuter Klick auf dieselbe Mail wieder öffnet
            if previewMailID == nil, let old = oldValue {
                lastPreviewedMailID = old
                // … aber eine Mehrfach-Markierung nicht verlieren
                if focusedMailIDs.count <= 1 { focusedMailIDs = [] }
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
        if selection.count > 1 { return markierte.count == 1 ? markierte[0] : nil }
        return subscriptions.first { selection.contains($0.id) }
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
            set: { self.aktionSetzen(id, $0) })
    }

    /// Setzt die Aktion. Gehört der Newsletter zu mehreren markierten, gilt sie für alle markierten.
    func aktionSetzen(_ id: String, _ value: AboAction) {
        let gruppe = markierte.map(\.id)
        let ids = gruppe.count > 1 && gruppe.contains(id) ? Set(gruppe) : [id]
        for i in subscriptions.indices where ids.contains(subscriptions[i].id) {
            subscriptions[i].action = value
        }
    }

    /// Markierte Mails eines Newsletters
    func markierteMails(_ sub: Subscription) -> Set<String> {
        focusedMailIDs.intersection(sub.items.map(\.id))
    }

    /// Häkchen in der Liste. Gehört die Mail zu mehreren markierten, gilt es für alle markierten.
    func hakenSetzen(sub id: String, mail: String, _ on: Bool) {
        guard let i = subscriptions.firstIndex(where: { $0.id == id }) else { return }
        let gruppe = markierteMails(subscriptions[i])
        let ids = gruppe.count > 1 && gruppe.contains(mail) ? gruppe : [mail]
        if on { subscriptions[i].selected.formUnion(ids) } else { subscriptions[i].selected.subtract(ids) }
    }

    /// Nach dem Markieren rechts: die passende Mail in der Vorschau zeigen.
    func vorschauNachMarkierung(_ sub: Subscription) {
        let ids = markierteMails(sub)
        if ids.count > 1 {
            // Beim Markieren mehrerer Mails die Liste in voller Höhe zeigen
            if previewMailID != nil { previewMailID = nil }
        } else if let id = ids.first, !markierTaste {
            previewMailID = id
        }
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
            // Manche Werbung verrät sich erst durch den „Abmelden“-Link unten im Mailtext
            let gelesen = items
            let (geprueft, ungeprueft) = await Task.detached {
                TextPruefung.ergaenzen(gelesen) { n, von in
                    Task { @MainActor in
                        if case .scanning = self.phase { self.phase = .scanning(done: n, total: von) }
                    }
                }
            }.value
            items = geprueft
            if ungeprueft > 0 {
                errorMessage = "Bei \(ungeprueft) Mails ließ sich der Text nicht lesen. Dort kann Werbung übersehen worden sein. Beim nächsten Einlesen wird es noch einmal versucht."
            }
            subscriptions = Classifier.group(items)
            vorherigerScan = gedaechtnis.letzterScan
            mitGedaechtnisAbgleichen()
            gedaechtnis.letzterScan = Date()
            gedaechtnis.speichern()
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
        // Gleicher Name, verschiedene Absender-Adressen (z. B. holy.com und weareholy.com) = ein Newsletter.
        // Einmal abmelden, auch wenn nur eine der Adressen einen Abmelde-Link hat.
        var gruppen: [[Subscription]] = []
        for sub in toUnsubscribe {
            let key = sub.name.lowercased()
            if let i = gruppen.firstIndex(where: { $0[0].name.lowercased() == key }) { gruppen[i].append(sub) } else { gruppen.append([sub]) }
        }
        for (n, gruppe) in gruppen.enumerated() {
            let name = gruppe[0].name
            phase = .executing("Abmelden \(n + 1) von \(gruppen.count): \(name)")
            var gesehen = Set<String>()
            let targets = (gruppe + subscriptions.filter { s in s.name.lowercased() == name.lowercased() && !gruppe.contains { $0.id == s.id } })
                .flatMap(\.unsubscribeTargets)
                .filter { gesehen.insert($0.listKey).inserted }
            if targets.isEmpty {
                // Kein Abmelde-Link im Mailkopf: im Text der neuesten Werbemails nach „Abmelden“ suchen
                let mails = gruppe.flatMap(\.ads).sorted { $0.date > $1.date }
                var gefunden: URL?
                for mail in mails.prefix(3) {
                    if let u = await Unsubscriber.linkImText(mail) { gefunden = u; break }
                }
                if let u = gefunden {
                    NSWorkspace.shared.open(u)
                    report.pending.append(.init(name: name, detail: "Die Abmeldeseite ist im Browser offen – dort auf „Abmelden“ bzw. „Bestätigen“ klicken.", url: u))
                    for sub in gruppe {
                        var eintrag = gedaechtnis.absender[sub.id] ?? .init(name: sub.name)
                        eintrag.abgemeldetAm = Date()
                        eintrag.wie = "Webseite geöffnet (Link aus dem Mailtext)"
                        gedaechtnis.absender[sub.id] = eintrag
                    }
                    gedaechtnis.speichern()
                } else {
                    report.failed.append(.init(name: name, detail: "Die App hat in den Mails keinen Abmelde-Link gefunden. „Mail öffnen“ klicken, ganz nach unten scrollen und dort auf „Abmelden“ klicken. Die Werbung wird ab jetzt trotzdem jedes Mal zum Löschen vorgeschlagen.", url: nil, mail: mails.first ?? gruppe.first?.items.first))
                    for sub in gruppe {
                        var eintrag = gedaechtnis.absender[sub.id] ?? .init(name: sub.name)
                        eintrag.immerLoeschen = true
                        gedaechtnis.absender[sub.id] = eintrag
                    }
                    gedaechtnis.speichern()
                }
                continue
            }
            var wie: [String] = []
            for target in targets {
                let outcome = await Unsubscriber.perform(target)
                switch outcome {
                case .done(let text):
                    wie.append(text)
                    report.done.append(.init(name: name, detail: targets.count > 1 ? "\(text) · Liste \(target.listKey)" : text, url: nil))
                case .confirm(let url):
                    wie.append("Webseite geöffnet")
                    report.pending.append(.init(name: name, detail: "Auf der Webseite die Abmeldung bestätigen", url: url))
                case .failed(let text): report.failed.append(.init(name: name, detail: text, url: target.httpsURL))
                }
            }
            if !wie.isEmpty {
                // Merken (für alle Adressen dieses Absenders), damit später auffällt, wenn trotzdem Werbung kommt
                for sub in gruppe {
                    var eintrag = gedaechtnis.absender[sub.id] ?? .init(name: sub.name)
                    eintrag.name = sub.name
                    eintrag.abgemeldetAm = Date()
                    eintrag.wie = wie.joined(separator: " · ")
                    gedaechtnis.absender[sub.id] = eintrag
                }
                gedaechtnis.speichern()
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
            if unsubscribedIDs.contains(subscriptions[i].id), let am = gedaechtnis.absender[subscriptions[i].id]?.abgemeldetAm {
                subscriptions[i].unsubscribed = true
                subscriptions[i].abgemeldetAm = am
                subscriptions[i].trotzAbmeldung = false
            }
            if subscriptions[i].action != .behalten {
                subscriptions[i].items.removeAll { trashedIDs.contains($0.id) }
                subscriptions[i].selected.subtract(trashedIDs)
            }
            subscriptions[i].action = .behalten
            subscriptions[i].neu = subscriptions[i].items.filter { m in vorherigerScan.map { m.date > $0 } ?? false }.count
        }
        subscriptions.removeAll { $0.items.isEmpty }
        let nochDa = selection.intersection(subscriptions.map(\.id))
        if nochDa.isEmpty { autoSelect(subscriptions.first?.id) } else if nochDa != selection { selection = nochDa }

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
    private static var tastenToken: [Any] = []

    static func install(_ model: AppModel) {
        guard token == nil else { return }
        let merken = { (flags: NSEvent.ModifierFlags) in
            let an = !flags.intersection([.command, .shift]).isEmpty
            if model.markierTaste != an { model.markierTaste = an }
        }
        if let t = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged, handler: { merken($0.modifierFlags); return $0 }) {
            tastenToken.append(t)
        }
        // Wurde die Taste in einem anderen Programm gedrückt oder losgelassen (z. B. ⌘ Tab), neu nachsehen
        for name in [NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification] {
            tastenToken.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { merken(NSEvent.modifierFlags) }
            })
        }
        token = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // ⌘ A markiert in den Listen, egal wo der Fokus liegt – außer im Suchfeld steht schon Text
            if event.modifierFlags.intersection([.command, .option, .control, .shift]) == .command,
               event.charactersIgnoringModifiers?.lowercased() == "a" {
                guard model.phase == .ready, event.window?.title == AppDelegate.hauptTitel, event.window?.attachedSheet == nil else { return event }
                if let text = event.window?.firstResponder as? NSTextView, !text.isEditable || !text.string.isEmpty { return event }
                model.allesMarkieren()
                return nil
            }
            guard event.keyCode == 49,   // Leertaste
                  event.modifierFlags.intersection([.command, .option, .control]).isEmpty else { return event }
            if let responder = event.window?.firstResponder as? NSTextView, responder.isEditable { return event }
            if model.previewMailID != nil {
                model.previewMailID = nil
                return nil
            }
            guard let sub = model.selectedSubscription else { return event }
            let markiert = model.markierteMails(sub)
            let id = sub.items.first { markiert.contains($0.id) }?.id
                ?? sub.items.first { $0.id == model.lastPreviewedMailID }?.id
                ?? sub.items.first?.id
            guard let id else { return event }
            if !markiert.contains(id) { model.focusedMailIDs = [id] }
            model.previewMailID = id
            return nil
        }
    }
}
