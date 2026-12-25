import Foundation

/// Viele Werbe-Mails haben keinen Abmelde-Link im Mailkopf, aber einen Link „Abmelden“ unten im Text.
/// Diese Prüfung liest den Text der unklaren Mails. Das Ergebnis wird gemerkt, damit jede Mail nur einmal gelesen werden muss.
enum TextPruefung {
    /// Bei geänderten Regeln erhöhen, dann werden alle Mails neu geprüft.
    private static let fassung = 1

    private struct Speicher: Codable {
        var fassung: Int
        var ergebnis: [String: Bool]
    }

    private static let woerter = ["abmelden", "abbestellen", "abbestellung", "austragen", "unsubscribe"]
    private static let linkMuster = try! NSRegularExpression(
        pattern: #"<a\s[^>]*>(.*?)</a>"#, options: [.caseInsensitive, .dotMatchesLineSeparators])

    /// Nur der sichtbare Text eines Links zählt. In der Adresse steht „unsubscribe“ auch bei Buchungsbestätigungen (z. B. Airbnb).
    static func hatAbmeldeLink(source: String) -> Bool {
        guard let html = Mime.body(fromSource: source).html else { return false }
        let ns = html as NSString
        return linkMuster.matches(in: html, range: NSRange(location: 0, length: ns.length)).contains { m in
            let text = ns.substring(with: m.range(at: 1))
                .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression).lowercased()
            return woerter.contains { text.contains($0) }
        }
    }

    /// Markiert unklare Mails mit Abmelde-Link im Text als Werbung. Gibt auch zurück, wie viele nicht gelesen werden konnten.
    static func ergaenzen(_ items: [MailItem], datei: URL = standardDatei, progress: (Int, Int) -> Void) -> (items: [MailItem], ungeprueft: Int) {
        var result = items
        let bekannt = laden(datei)
        var neu: [String: Bool] = [:]
        var offen: [Int] = []
        for i in items.indices where Classifier.brauchtTextpruefung(items[i]) {
            let key = schluessel(items[i])
            if let treffer = bekannt[key] {
                neu[key] = treffer
                if treffer { result[i].isAd = true }
            } else {
                offen.append(i)
            }
        }
        var fertig = 0, ungeprueft = 0
        let gruppen = Dictionary(grouping: offen) { "\(items[$0].account)\u{1F}\(items[$0].mailbox)" }
        for (_, indizes) in gruppen {
            for start in stride(from: 0, to: indizes.count, by: 25) {
                let stapel = Array(indizes[start..<min(start + 25, indizes.count)])
                let erste = items[stapel[0]]
                let texte = (try? MailBridge.sources(account: erste.account, mailbox: erste.mailbox, ids: stapel.map { items[$0].mailID }))
                    ?? stapel.map { (try? MailBridge.source(of: items[$0])) ?? "" }
                for (i, text) in zip(stapel, texte) {
                    guard !text.isEmpty else { ungeprueft += 1; continue }
                    let treffer = hatAbmeldeLink(source: text)
                    neu[schluessel(items[i])] = treffer
                    if treffer { result[i].isAd = true }
                }
                fertig += stapel.count
                progress(fertig, offen.count)
            }
        }
        // Nur Mails merken, die noch da sind – so wächst die Datei nicht endlos
        if neu != bekannt { speichern(neu, datei) }
        return (result, ungeprueft)
    }

    private static func schluessel(_ mail: MailItem) -> String {
        mail.messageIDHeader.isEmpty ? mail.id : mail.messageIDHeader
    }

    static var standardDatei: URL {
        let ordner = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Abo-Aufraeumer", isDirectory: true)
        try? FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        return ordner.appendingPathComponent("textpruefung.json")
    }

    private static func laden(_ datei: URL) -> [String: Bool] {
        guard let data = try? Data(contentsOf: datei),
              let s = try? JSONDecoder().decode(Speicher.self, from: data), s.fassung == fassung else { return [:] }
        return s.ergebnis
    }

    private static func speichern(_ ergebnis: [String: Bool], _ datei: URL) {
        if let data = try? JSONEncoder().encode(Speicher(fassung: fassung, ergebnis: ergebnis)) {
            try? data.write(to: datei, options: .atomic)
        }
    }
}
