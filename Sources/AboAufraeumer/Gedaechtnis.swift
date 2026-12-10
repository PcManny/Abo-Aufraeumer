import Foundation
import ServiceManagement

/// Merkt sich über das Beenden hinaus, bei wem schon abgemeldet wurde und wer immer gelöscht werden soll.
/// Gespeichert in ~/Library/Application Support/Abo-Aufraeumer/gedaechtnis.json
struct Gedaechtnis: Codable {
    struct Eintrag: Codable {
        var name: String
        var abgemeldetAm: Date?
        var wie: String?
        /// Kam nach der Abmeldung trotzdem wieder Werbung? Dann jedes Mal automatisch „Löschen“ vorschlagen.
        var immerLoeschen = false
    }

    var absender: [String: Eintrag] = [:]
    var letzterScan: Date?

    /// So lange darf ein Absender nach der Abmeldung noch schicken, ohne dass es auffällt.
    static let karenz: TimeInterval = 3 * 24 * 3600

    private static var datei: URL {
        let ordner = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Abo-Aufraeumer", isDirectory: true)
        try? FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        return ordner.appendingPathComponent("gedaechtnis.json")
    }

    static func laden() -> Gedaechtnis {
        guard let data = try? Data(contentsOf: datei) else { return Gedaechtnis() }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode(Gedaechtnis.self, from: data)) ?? Gedaechtnis()
    }

    func speichern() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(self) { try? data.write(to: Self.datei, options: .atomic) }
    }
}

/// „Beim Anmelden starten“ (Anmeldeobjekt von macOS).
enum Autostart {
    static var an: Bool { SMAppService.mainApp.status == .enabled }

    /// Gibt eine Fehlermeldung zurück oder nil.
    static func setzen(_ ein: Bool) -> String? {
        do {
            if ein { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return nil
        } catch {
            if ein, SMAppService.mainApp.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
                return "Bitte in den Systemeinstellungen bei „Anmeldeobjekte“ den Schalter für die App einschalten."
            }
            return "Autostart ließ sich nicht ändern: \(error.localizedDescription)"
        }
    }
}
