import AppKit
import SwiftUI

/// Erlaubnis, Apple Mail zu steuern (Eingang lesen, Papierkorb, Abmelde-Mails).
/// macOS fragt das mit einem eigenen Fenster. Vorher erklären wir in Ruhe, wozu,
/// und helfen, wenn die Erlaubnis einmal abgelehnt wurde (dann geht es nur noch über die Systemeinstellungen).
@MainActor
@Observable
final class MailZugriff {
    static let shared = MailZugriff()

    enum Stand { case erlaubt, abgelehnt, nochNicht }

    var zeigen = false
    var stand: Stand = UserDefaults.standard.bool(forKey: "MailZugriffOK") ? .erlaubt : .nochNicht
    @ObservationIgnored private var timer: Timer?
    nonisolated static let mailID = "com.apple.mail"

    /// Fragt macOS nach dem Stand. `fragen`: wenn noch nie entschieden, zeigt macOS jetzt sein Fenster.
    /// `nil` = Mail läuft nicht, Stand unbekannt.
    nonisolated static func pruefe(fragen: Bool) -> Stand? {
        var ziel = AEAddressDesc()
        let id = Array(mailID.utf8)
        let ok = id.withUnsafeBufferPointer { AECreateDesc(typeApplicationBundleID, $0.baseAddress, $0.count, &ziel) }
        guard ok == noErr else { return .nochNicht }
        defer { AEDisposeDesc(&ziel) }
        switch AEDeterminePermissionToAutomateTarget(&ziel, typeWildCard, typeWildCard, fragen) {
        case noErr: return .erlaubt
        case OSStatus(errAEEventNotPermitted): return .abgelehnt
        case OSStatus(procNotFound): return nil
        default: return .nochNicht
        }
    }

    static var mailLaeuft: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: mailID).isEmpty
    }

    private func setze(_ s: Stand) {
        stand = s
        UserDefaults.standard.set(s == .erlaubt, forKey: "MailZugriffOK")
    }

    /// Stand neu lesen (ohne Fenster von macOS).
    func aktualisieren() {
        if Self.mailLaeuft, let s = Self.pruefe(fragen: false) { setze(s) }
    }

    /// Beim Start: Fenster zeigen, solange der Zugriff noch nicht erlaubt ist.
    func beimStart() {
        aktualisieren()
        if stand != .erlaubt { zeigen = true }
    }

    /// Knopf „Zugriff erlauben“: Mail im Hintergrund starten, dann zeigt macOS seine Abfrage.
    func erlauben() {
        Task {
            if !Self.mailLaeuft {
                let c = NSWorkspace.OpenConfiguration(); c.activates = false; c.hides = true
                if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.mailID) {
                    _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: c)
                }
                for _ in 0..<20 where !Self.mailLaeuft { try? await Task.sleep(nanoseconds: 250_000_000) }
                try? await Task.sleep(nanoseconds: 800_000_000)
            }
            let s = await Task.detached { MailZugriff.pruefe(fragen: true) }.value ?? .nochNicht
            setze(s)
            if s == .abgelehnt { beobachten() }
        }
    }

    func einstellungenOeffnen() {
        if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(u)
        }
        beobachten()
    }

    /// Nach Ablehnung: alle 1,5 s nachsehen, ob der Schalter in den Systemeinstellungen gesetzt wurde.
    func beobachten() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { _ in
            Task { @MainActor in
                let m = MailZugriff.shared
                guard m.zeigen else { m.timer?.invalidate(); return }
                if MailZugriff.mailLaeuft, MailZugriff.pruefe(fragen: false) == .erlaubt {
                    m.setze(.erlaubt)
                    m.timer?.invalidate()
                }
            }
        }
    }

    /// Wenn ein Mail-Vorgang mit „nicht erlaubt“ scheitert.
    func abgelehntGemeldet() {
        setze(.abgelehnt)
        zeigen = true
        beobachten()
    }
}

/// Fenster „Zugriffe erlauben“: alles, was macOS erlauben muss, mit Ampel und Knopf.
struct ZugriffeAnsicht: View {
    @Bindable var mail = MailZugriff.shared

    var body: some View {
        VStack(spacing: 16) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64)
            Text("Zugriffe erlauben").font(.title2.bold())
            Text("macOS fragt einmal nach, ob das Programm Apple Mail steuern darf. Hier siehst du den Stand auf einen Blick. Grün = erledigt.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            zeile(ok: mail.stand == .erlaubt ? true : (mail.stand == .abgelehnt ? false : nil),
                  titel: "Apple Mail steuern",
                  text: mail.stand == .abgelehnt
                    ? "Abgelehnt. „Einstellungen öffnen“ → bei „Werbung & Abos-Aufräumer in E-Mails“ den Schalter „Mail“ einschalten."
                    : "Damit die App deinen Eingang scannen, Werbung in den Papierkorb legen und Abmelde-Mails senden kann. Gelöscht wird nur, was du selbst auswählst und ausführst.",
                  knopf: mail.stand == .erlaubt ? nil
                    : mail.stand == .abgelehnt ? ("Einstellungen öffnen", { mail.einstellungenOeffnen() })
                    : ("Zugriff erlauben", { mail.erlauben() }))
                .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 10))

            if mail.stand == .abgelehnt {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("Sobald du den Schalter in den Systemeinstellungen setzt, wird es hier grün.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else if mail.stand == .nochNicht {
                Text("Nach dem Klick zeigt macOS ein eigenes Fenster: dort „OK“ bzw. „Erlauben“ wählen.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("Fertig") { mail.zeigen = false }
                    .buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(.defaultAction)
            }
        }
        .padding(26)
        .frame(width: 520)
        .onAppear { mail.aktualisieren() }
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in
            if mail.stand != .erlaubt { mail.aktualisieren() }
        }
    }

    /// ok: true = grün, false = rot, nil = noch offen (orange)
    private func zeile(ok: Bool?, titel: String, text: String, knopf: (String, () -> Void)?) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: ok == true ? "checkmark.circle.fill" : ok == false ? "xmark.circle.fill" : "circle.dashed")
                .font(.title2).foregroundStyle(ok == true ? .green : ok == false ? .red : .orange)
            VStack(alignment: .leading, spacing: 3) {
                Text(titel).font(.headline)
                Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if let knopf {
                Button(knopf.0, action: knopf.1)
            }
        }
        .padding(12)
    }
}
