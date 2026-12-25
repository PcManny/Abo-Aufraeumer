import SwiftUI

/// Schließt man das Hauptfenster, beendet sich das Programm ganz (sonst lief es unsichtbar weiter).
final class AppDelegate: NSObject, NSApplicationDelegate {
    static let hauptTitel = "Werbung & Abos-Aufräumer in E-Mails"
    func applicationDidFinishLaunching(_ notification: Notification) {
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { note in
            guard let w = note.object as? NSWindow, w.title == AppDelegate.hauptTitel else { return }
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@main
struct AboAufraeumerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel()

    init() {
        if CommandLine.arguments.contains("--report") { TextReport.runAndExit() }
        // Nur für build/release: Anleitung als PDF sichern und beenden
        if let i = CommandLine.arguments.firstIndex(of: "--anleitung-pdf"), i + 1 < CommandLine.arguments.count {
            _ = NSApplication.shared
            Anleitung.drucken(nach: URL(fileURLWithPath: CommandLine.arguments[i + 1]))
            exit(0)
        }
        NSApplication.shared.setActivationPolicy(.regular)
    }

    var body: some Scene {
        WindowGroup("Werbung & Abos-Aufräumer in E-Mails") {
            ContentView()
                .environment(model)
                .frame(minWidth: 960, idealWidth: 1240, minHeight: 600, idealHeight: 780)
        }
        .windowToolbarStyle(.unifiedCompact(showsTitle: true))
        .defaultSize(width: 1240, height: 780)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .help) { HilfeMenue() }
        }
        Window("Anleitung", id: "anleitung") { AnleitungAnsicht() }
            .defaultSize(width: 700, height: 780)
    }
}

let dateFormatter: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "de_DE")
    f.dateStyle = .medium
    f.timeStyle = .none
    return f
}()

// MARK: - Hauptfenster

struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        @Bindable var zugriff = MailZugriff.shared
        Group {
            switch model.phase {
            case .idle: WelcomeView()
            case .scanning(let done, let total): ScanningView(done: done, total: total)
            case .ready, .executing: MainView()
            }
        }
        .alert("Fehler", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK") {}
        } message: {
            Text(model.errorMessage ?? "")
        }
        .sheet(isPresented: $model.showReport) { ReportView() }
        .sheet(isPresented: $model.showBigConfirm) { BigConfirmView() }
        .sheet(isPresented: $zugriff.zeigen) { ZugriffeAnsicht() }
        .task {
            MailZugriff.shared.beimStart()
            await model.beimStart()
        }
    }
}

struct WelcomeView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "tray.full")
                .font(.system(size: 56)).foregroundStyle(.tint)
            Text("Werbung & Abos-Aufräumer in E-Mails").font(.largeTitle.bold())
            Text("Die App liest deinen Eingang in Apple Mail und zeigt alle Newsletter in einer Liste.\nDu entscheidest pro Abo: behalten, Werbung löschen oder abmelden und löschen – und führst alles in einem Rutsch aus.\nBestellungen, Rechnungen und Support-Mails bleiben standardmäßig im Postfach.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 560)
            Button {
                Task { await model.scan() }
            } label: {
                Label("Eingang scannen", systemImage: "magnifyingglass").padding(.horizontal, 12).padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent).controlSize(.large)
            Button("Zugriffe prüfen …") { MailZugriff.shared.zeigen = true }
                .buttonStyle(.link).font(.footnote)
            AutostartSchalter()
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct ScanningView: View {
    let done: Int, total: Int
    var body: some View {
        VStack(spacing: 14) {
            Text("Eingang wird gescannt …").font(.title2.bold())
            if total > 0 {
                ProgressView(value: Double(done), total: Double(total)).frame(width: 360)
                Text("\(done) von \(total) Mails").foregroundStyle(.secondary).monospacedDigit()
            } else {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Liste + Details

struct MainView: View {
    @Environment(AppModel.self) private var model
    @FocusState private var listeAktiv: Bool

    var body: some View {
        @Bindable var model = model
        // Leiste unten als eigener Bereich – nicht darüber gelegt, sonst verdeckt sie die letzte Zeile
        VStack(spacing: 0) {
        HSplitView {
            VStack(spacing: 0) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Absender suchen", text: $model.search).textFieldStyle(.plain)
                    Text("\(model.visible.count) Newsletter").font(.caption).foregroundStyle(.secondary).fixedSize()
                    Button("Alle markieren") {
                        model.alleNewsletterMarkieren()
                        listeAktiv = true
                    }
                    .controlSize(.small).fixedSize()
                    .disabled(model.visible.isEmpty || model.alleMarkiert)
                    .help("Alle Newsletter in der Liste markieren (⌘ A)")
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                Divider()
                HeuteHinweis()
                HStack(spacing: 8) {
                    // Setzt alle (bzw. alle Suchtreffer) auf einmal
                    let prefix = model.search.isEmpty ? "Alle" : "Treffer"
                    Button("\(prefix) behalten") { model.setAllVisible(.behalten) }
                    Button("\(prefix) löschen") { model.setAllVisible(.werbungLoeschen) }
                    Button("\(prefix) abmelden") { model.setAllVisible(.abmeldenUndLoeschen) }
                    Spacer()
                }
                .controlSize(.small)
                .padding(.horizontal, 12).padding(.vertical, 6)
                Divider()
                List(model.visible, selection: $model.selection) { sub in
                    SubscriptionRow(sub: sub).tag(sub.id)
                }
                .listStyle(.sidebar)
                .focused($listeAktiv)
            }
            .frame(minWidth: 340, idealWidth: 380, maxWidth: 560)

            Group {
                if let sub = model.selectedSubscription {
                    DetailView(sub: sub)
                } else if model.markierte.count > 1 {
                    MehrereAnsicht(subs: model.markierte)
                } else {
                    ContentUnavailableView("Kein Newsletter ausgewählt", systemImage: "envelope")
                }
            }
            .frame(minWidth: 480, maxWidth: .infinity, maxHeight: .infinity)
        }
        ActionBar()
        }
        .toolbar {
            ToolbarItem(placement: .navigation) { AutostartSchalter() }
            ToolbarItemGroup {
                Button {
                    Task { await model.scan() }
                } label: {
                    Label("Neu einlesen", systemImage: "arrow.clockwise")
                        .labelStyle(.titleAndIcon)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12).padding(.vertical, 4)
                        .background(
                            Capsule().fill(LinearGradient(
                                colors: [Color(red: 0.33, green: 0.60, blue: 0.98),   // ruhiges Blau
                                         Color(red: 0.22, green: 0.47, blue: 0.90)],
                                startPoint: .top, endPoint: .bottom))
                        )
                        .opacity(model.phase == .ready ? 1 : 0.5)
                }
                .buttonStyle(.plain)
                .help("Eingang neu einlesen")
                .disabled(model.phase != .ready)
            }
        }
        .onAppear {
            SpaceKeyMonitor.install(model)
            // Sonst steht der Cursor nach dem Start im Suchfeld und Tasten wirken nicht auf die Liste
            DispatchQueue.main.async { listeAktiv = true }
        }
        .confirmationDialog("Auswahl ausführen?", isPresented: $model.showConfirm) {
            Button("Ausführen") { Task { await model.execute() } }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text(model.summary + ".\n\nDie Mails landen im Papierkorb von Apple Mail und lassen sich von dort wiederherstellen. Bei Abos ohne Ein-Klick-Abmeldung öffnet sich die Webseite des Anbieters oder es wird eine Abmelde-Mail gesendet.")
        }
    }
}

struct SubscriptionRow: View {
    @Environment(AppModel.self) private var model
    let sub: Subscription

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(sub.name).font(.headline).lineLimit(1)
                    if sub.trotzAbmeldung {
                        Text("kommt trotz Abmeldung").font(.caption2.bold()).padding(.horizontal, 5).padding(.vertical, 1)
                            .foregroundStyle(.white).background(.red.gradient, in: Capsule())
                    } else if sub.unsubscribed {
                        Text("abgemeldet").font(.caption2.bold()).padding(.horizontal, 5).padding(.vertical, 1)
                            .background(.green.opacity(0.2), in: Capsule())
                    }
                    if sub.neu > 0 {
                        Text("\(sub.neu) neu").font(.caption2.bold()).padding(.horizontal, 5).padding(.vertical, 1)
                            .background(.blue.opacity(0.2), in: Capsule())
                    }
                }
                HStack(spacing: 8) {
                    Text("\(sub.ads.count) Werbung").foregroundStyle(.orange)
                    if !sub.others.isEmpty { Text("\(sub.others.count) andere").foregroundStyle(.secondary) }
                }
                .font(.caption)
            }
            Spacer(minLength: 6)
            // Nur ein Schild, wenn etwas passieren soll – ein Klick darauf öffnet das Auswahlmenü
            if sub.action != .behalten || model.seen.contains(sub.id) {
                Menu {
                    actionButtons
                } label: {
                    switch sub.action {
                    case .behalten:
                        ActionBadge(text: "Behalten", systemImage: "checkmark", color: .green)
                    case .werbungLoeschen:
                        ActionBadge(text: "Löschen", systemImage: "trash", color: .orange)
                    case .abmeldenUndLoeschen:
                        ActionBadge(text: "Abmelden", systemImage: "envelope.badge.minus", color: .red)
                    }
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Klicken zum Ändern")
                // Mit ⌘ oder ⇧ geht der Klick durch das Schild hindurch an die Zeile
                .allowsHitTesting(!model.markierTaste)
            }
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        // Rechtsklick auf die Zeile: Aktion wählen
        .contextMenu { actionButtons }
    }

    @ViewBuilder var actionButtons: some View {
        let binding = model.actionBinding(sub.id)
        Button { binding.wrappedValue = .behalten } label: {
            Label("Behalten", systemImage: sub.action == .behalten ? "checkmark" : "tray")
        }
        Button { binding.wrappedValue = .werbungLoeschen } label: {
            Label("Werbung löschen", systemImage: sub.action == .werbungLoeschen ? "checkmark" : "trash")
        }
        Button { binding.wrappedValue = .abmeldenUndLoeschen } label: {
            Label("Abmelden & löschen", systemImage: sub.action == .abmeldenUndLoeschen ? "checkmark" : "envelope.badge.minus")
        }
    }
}

struct ActionBadge: View {
    let text: String
    let systemImage: String
    let color: Color

    var body: some View {
        Label(text, systemImage: systemImage)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(color.gradient, in: Capsule())
    }
}

/// Rechts, wenn links mehrere Newsletter markiert sind: eine Aktion für alle zusammen
struct MehrereAnsicht: View {
    @Environment(AppModel.self) private var model
    let subs: [Subscription]

    /// Gemeinsame Aktion – nil, wenn die markierten Newsletter verschieden eingestellt sind
    private var gemeinsam: AboAction? {
        let alle = Set(subs.map(\.action))
        return alle.count == 1 ? alle.first : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(subs.count) Newsletter markiert").font(.title2.bold())
            Text("Die Aktion gilt für alle markierten Newsletter zusammen.").foregroundStyle(.secondary)
            Picker("Aktion", selection: Binding(get: { gemeinsam }, set: { neu in
                if let neu, let id = subs.first?.id { model.aktionSetzen(id, neu) }
            })) {
                ForEach(AboAction.allCases) { Text($0.rawValue).tag(Optional($0)) }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 460)
            List(subs) { sub in
                HStack {
                    Text(sub.name).lineLimit(1)
                    Spacer()
                    Text("\(sub.selected.count) von \(sub.items.count) Mails angehakt")
                        .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    Text(sub.action.short).font(.caption.bold()).frame(width: 70, alignment: .trailing)
                }
            }
            .listStyle(.inset)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct DetailView: View {
    @Environment(AppModel.self) private var model
    let sub: Subscription

    var body: some View {
        VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(sub.name).font(.title2.bold())
                    Text(sub.domain).foregroundStyle(.secondary)
                    if sub.trotzAbmeldung {
                        Label("Abgemeldet am \(sub.abgemeldetAm.map { dateFormatter.string(from: $0) } ?? "?") – es kommt aber trotzdem weiter Werbung. Die Mails sind zum Löschen angehakt. Du kannst „Abmelden & löschen“ noch einmal versuchen.",
                              systemImage: "exclamationmark.triangle.fill")
                            .font(.callout).foregroundStyle(.red)
                    } else if sub.unsubscribed {
                        Label(sub.abgemeldetAm.map { "Abgemeldet am \(dateFormatter.string(from: $0))" } ?? "Abmeldung ausgeführt",
                              systemImage: "checkmark.circle.fill")
                            .font(.callout).foregroundStyle(.green)
                    } else {
                        Label(sub.methodSummary, systemImage: sub.unsubscribeTargets.isEmpty ? "exclamationmark.triangle" : "envelope.badge.shield.half.filled")
                            .font(.callout)
                            .foregroundStyle(sub.unsubscribeTargets.isEmpty ? .orange : .secondary)
                    }
                    Picker("Aktion", selection: model.actionBinding(sub.id)) {
                        ForEach(AboAction.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 460)
                    Toggle("Werbung von diesem Absender künftig immer zum Löschen vorschlagen",
                           isOn: Binding(get: { sub.immerLoeschen }, set: { model.immerLoeschenSetzen(sub.id, $0) }))
                        .font(.callout)
                    Text(actionHint).font(.callout).foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        Text("Häkchen:").font(.callout).foregroundStyle(.secondary)
                        Button("Werbung anhaken") { model.selectAll(sub.id, adsOnly: true) }
                            .disabled(sub.ads.isEmpty)
                        Button("Alle anhaken") { model.selectAll(sub.id, adsOnly: false) }
                        Button("Keine") { model.selectNone(sub.id) }
                        Spacer()
                        Text("\(sub.selected.count) von \(sub.items.count) angehakt")
                            .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                            .fixedSize()
                    }
                    .controlSize(.small)
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            Divider()
        VStack(spacing: 0) {
            List(selection: Binding(get: { model.focusedMailIDs }, set: { model.focusedMailIDs = $0 })) {

                Section {
                    ForEach(sub.ads) { MailRow(sub: sub, mail: $0).tag($0.id) }
                } header: {
                    Text(sub.ads.isEmpty ? "Werbung (keine)" : "Werbung (\(sub.ads.count))")
                }

                if !sub.others.isEmpty {
                    Section {
                        ForEach(sub.others) { MailRow(sub: sub, mail: $0).tag($0.id) }
                    } header: {
                        Text("Keine Werbung – bleibt im Postfach (\(sub.others.count))")
                    }
                }
            }
            .listStyle(.inset)
            // Mail anklicken (markieren) = Vorschau öffnen; mit Pfeiltasten weiterblättern
            .onChange(of: model.focusedMailIDs) { model.vorschauNachMarkierung(sub) }
            .frame(height: previewMail == nil ? nil : 190)

            if let mail = previewMail {
                Divider()
                MailPreview(sub: sub, mail: mail)
                    .frame(maxHeight: .infinity)
                    .background(.background)
            }
        }
        }
    }

    var previewMail: MailItem? {
        guard let id = model.previewMailID else { return nil }
        return sub.items.first { $0.id == id }
    }

    var actionHint: String {
        let n = sub.selected.count
        switch sub.action {
        case .behalten: return "Das Abo bleibt aktiv, es wird nichts gelöscht."
        case .werbungLoeschen: return "\(n) angehakte \(n == 1 ? "Mail kommt" : "Mails kommen") in den Papierkorb. Das Abo bleibt aktiv."
        case .abmeldenUndLoeschen: return "Abmeldung wird angestoßen, \(n) angehakte \(n == 1 ? "Mail kommt" : "Mails kommen") in den Papierkorb."
        }
    }
}

struct ActionBar: View {
    @Environment(AppModel.self) private var model

    var canRun: Bool { model.phase == .ready && (model.plannedTrash > 0 || model.plannedUnsubscribe > 0) }

    var body: some View {
        HStack(spacing: 10) {
            if case .executing(let text) = model.phase {
                ProgressView().controlSize(.small)
                Text(text).font(.callout).lineLimit(1)
            } else {
                Image(systemName: "sparkles").foregroundStyle(.tint)
                Text(model.summary).font(.callout.weight(.semibold))
            }
            Spacer()
            if model.report != nil {
                Button("Letztes Ergebnis") { model.showReport = true }
                    .controlSize(.small)
            }
            // Gleicher Stil wie „Neu einlesen“ oben: kleine blaue Kapsel
            Button {
                model.requestExecute()
            } label: {
                Text("Auswahl ausführen")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12).padding(.vertical, 4)
                    .background(Capsule().fill(LinearGradient(
                        colors: [Color(red: 0.33, green: 0.60, blue: 0.98), Color(red: 0.22, green: 0.47, blue: 0.90)],
                        startPoint: .top, endPoint: .bottom)))
                    .opacity(canRun ? 1 : 0.4)
            }
            .buttonStyle(.plain)
            .disabled(!canRun)
        }
        .padding(.horizontal, 14).padding(.vertical, 6)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }
}

// MARK: - Ergebnis

struct ReportView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let report = model.report ?? RunReport()
        VStack(alignment: .leading, spacing: 14) {
            Text("Erledigt").font(.title.bold())
            Label("\(report.trashed) Mails in den Papierkorb verschoben", systemImage: "trash")
            if let err = report.trashError {
                Label(err, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
            }
            List {
                if !report.pending.isEmpty {
                    Section {
                        Text("Bei diesen Absendern hat sich die Abmeldeseite im Browser (Safari) geöffnet. Dort einmal auf „Abmelden“ bzw. „Bestätigen“ klicken – dann ist es erledigt. Ist die Seite schon zu, hier auf „Seite öffnen“ klicken.")
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        ForEach(report.pending) { entry in eintragZeile(entry, symbol: "safari", farbe: .blue) }
                    } header: { Text("Noch auf der Webseite bestätigen (\(report.pending.count))") }
                }
                if !report.failed.isEmpty {
                    Section {
                        Text("Hier konnte die App nicht selbst abmelden, weil der Absender keinen Abmelde-Link mitschickt, den sie findet. So geht es von Hand: „Mail öffnen“ klicken, in der Mail ganz nach unten scrollen und auf „Abmelden“ oder „Newsletter abbestellen“ klicken (steht meist ganz klein). Wer das nicht will: Die Werbung dieser Absender schlägt die App ab jetzt bei jedem Start zum Löschen vor.")
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        ForEach(report.failed) { entry in eintragZeile(entry, symbol: "hand.point.up.left", farbe: .orange) }
                    } header: { Text("Selbst abmelden (\(report.failed.count))") }
                }
                if !report.done.isEmpty {
                    Section("Abgemeldet (\(report.done.count))") {
                        ForEach(report.done) { entry in
                            Label {
                                VStack(alignment: .leading) {
                                    Text(entry.name).bold()
                                    Text(entry.detail).font(.caption).foregroundStyle(.secondary)
                                }
                            } icon: { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                        }
                    }
                }
            }
            .frame(minHeight: 260)
            HStack {
                Spacer()
                Button("Fertig") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 560, height: 520)
    }
}

// MARK: - Ausführliche Rückfrage


extension ReportView {
    @ViewBuilder func eintragZeile(_ entry: RunReport.Entry, symbol: String, farbe: Color) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol).foregroundStyle(farbe).frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name).bold()
                Text(entry.detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if let mail = entry.mail {
                Button("Mail öffnen") {
                    Task.detached {
                        do { try MailBridge.openInMail(mail) } catch {
                            await MainActor.run {
                                let a = NSAlert()
                                a.messageText = "Mail lässt sich nicht öffnen"
                                a.informativeText = error.localizedDescription
                                a.runModal()
                            }
                        }
                    }
                }
            }
            if let url = entry.url { Button("Seite öffnen") { NSWorkspace.shared.open(url) } }
        }
        .padding(.vertical, 2)
    }
}

struct BigConfirmView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var checked = false

    var body: some View {
        let planned = model.subscriptions.filter { $0.action != .behalten }
        VStack(alignment: .leading, spacing: 14) {
            Label("Bitte prüfen", systemImage: "exclamationmark.triangle.fill")
                .font(.title2.bold()).foregroundStyle(.orange)
            Text("Du hast viel ausgewählt: **\(model.summary)**. Diese Newsletter sind betroffen:")

            List {
                ForEach(planned) { sub in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(sub.name).bold().lineLimit(1)
                            Text(sub.domain).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if sub.action == .abmeldenUndLoeschen {
                            Text("abmelden").font(.caption.bold())
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(.orange.opacity(0.2), in: Capsule())
                        }
                        Text("\(sub.selected.count) Mails")
                            .monospacedDigit().foregroundStyle(.red)
                            .frame(width: 80, alignment: .trailing)
                    }
                }
            }
            .frame(minHeight: 220)

            Text("Die Mails kommen in den Papierkorb von Apple Mail und lassen sich von dort wiederherstellen. Eine Abmeldung kann die App nicht rückgängig machen.")
                .font(.callout).foregroundStyle(.secondary)

            Toggle("Ich habe die Liste geprüft", isOn: $checked)
                .toggleStyle(.checkbox)

            HStack {
                Spacer()
                Button("Abbrechen", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Jetzt ausführen") {
                    dismiss()
                    Task { await model.execute() }
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .disabled(!checked)
            }
        }
        .padding(22)
        .frame(width: 560, height: 600)
    }
}


/// Schalter „Beim Hochfahren starten“ (Anmeldeobjekt von macOS)
struct AutostartSchalter: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Toggle("Beim Hochfahren starten", isOn: Binding(get: { model.autostart }, set: { model.autostartSetzen($0) }))
            .toggleStyle(.checkbox)
            .font(.callout)
            .help("Die App startet beim Anmelden am Mac von selbst und prüft gleich den Eingang.")
    }
}

/// Hinweis über der Liste: was seit dem letzten Mal dazugekommen ist
struct HeuteHinweis: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let trotz = model.trotzAbmeldungAnzahl, neu = model.neueAnzahl
        if trotz > 0 || model.vorherigerScan != nil {
            VStack(alignment: .leading, spacing: 4) {
                if trotz > 0 {
                    Label("\(trotz) \(trotz == 1 ? "Absender schickt" : "Absender schicken") trotz Abmeldung weiter Werbung – steht oben, rot markiert, zum Löschen vorgeschlagen.",
                          systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
                if let seit = model.vorherigerScan {
                    Label(neu == 0 ? "Seit dem letzten Mal (\(seitText(seit))) keine neuen Newsletter."
                                   : "\(neu) neue \(neu == 1 ? "Mail" : "Mails") seit dem letzten Mal (\(seitText(seit))) – steht oben, „neu“ markiert.",
                          systemImage: "sparkles")
                        .foregroundStyle(.secondary)
                }
            }
            .font(.caption)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(trotz > 0 ? Color.red.opacity(0.08) : Color.clear)
            Divider()
        }
    }

    func seitText(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.dateStyle = Calendar.current.isDateInToday(d) ? .none : .short
        f.timeStyle = .short
        return f.string(from: d)
    }
}
