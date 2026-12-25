import AppKit
import Foundation

/// Meldet von einer Mailingliste ab. Reihenfolge:
/// 1. Ein-Klick-Abmeldung (RFC 8058) per HTTPS-POST – ohne Webseite.
/// 2. Abmelde-Mail über Apple Mail.
/// 3. Abmeldeseite im Browser öffnen – dann muss der Nutzer dort bestätigen.
enum Unsubscriber {
    enum Outcome {
        case done(String)
        case confirm(URL)
        case failed(String)
    }

    static func perform(_ target: UnsubscribeTarget) async -> Outcome {
        if target.oneClick, let url = target.httpsURL, url.scheme?.lowercased() == "https" {
            var request = URLRequest(url: url, timeoutInterval: 20)
            request.httpMethod = "POST"
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            request.httpBody = Data("List-Unsubscribe=One-Click".utf8)
            if let (_, response) = try? await URLSession.shared.data(for: request),
               let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) {
                return .done("Abgemeldet (Ein-Klick)")
            }
        }

        if let mailto = target.mailtoURL,
           let parts = URLComponents(url: mailto, resolvingAgainstBaseURL: false), !parts.path.isEmpty {
            let subject = parts.queryItems?.first { $0.name.lowercased() == "subject" }?.value ?? "unsubscribe"
            let body = parts.queryItems?.first { $0.name.lowercased() == "body" }?.value ?? "unsubscribe"
            let address = parts.path
            do {
                try await Task.detached { try MailBridge.sendMail(to: address, subject: subject, body: body) }.value
                return .done("Abmelde-Mail gesendet an \(address)")
            } catch {
                if target.httpsURL == nil { return .failed("Abmelde-Mail konnte nicht gesendet werden: \(error.localizedDescription)") }
            }
        }

        if let url = target.httpsURL {
            await MainActor.run { _ = NSWorkspace.shared.open(url) }
            return .confirm(url)
        }
        return .failed("Keine nutzbare Abmeldeadresse")
    }

    /// Sucht im Text einer Mail den Abmelde-Link (meist ganz unten, klein geschrieben).
    static func linkImText(_ mail: MailItem) async -> URL? {
        guard let source = try? await Task.detached(operation: { try MailBridge.source(of: mail) }).value else { return nil }
        let body = Mime.body(fromSource: source)
        let woerter = ["abmelden", "abbestellen", "abmeldung", "austragen", "unsubscribe", "opt-out", "optout", "kündigen", "abo beenden", "keine e-mails mehr", "keine newsletter mehr"]
        // Zweite Wahl: Seite, auf der man die Mails abschalten kann (z. B. bei Cults „Meine E-Mail-Einstellungen verwalten“)
        let einstellungen = ["e-mail-einstellungen", "email-einstellungen", "e-mail einstellungen", "benachrichtigungseinstellungen", "einstellungen verwalten", "email preferences", "e-mail preferences", "manage preferences", "manage your preferences", "notification settings", "email settings"]
        func passt(_ s: String) -> Bool { let l = s.lowercased(); return woerter.contains { l.contains($0) } }
        func passtEinstellung(_ s: String) -> Bool { let l = s.lowercased(); return einstellungen.contains { l.contains($0) } }
        func url(_ raw: String) -> URL? {
            let s = raw.replacingOccurrences(of: "&amp;", with: "&").trimmingCharacters(in: .whitespacesAndNewlines)
            guard let u = URL(string: s), let scheme = u.scheme?.lowercased(), scheme == "https" || scheme == "http" else { return nil }
            return u
        }
        if let html = body.html,
           let re = try? NSRegularExpression(pattern: #"<a\s[^>]*href\s*=\s*["']([^"']+)["'][^>]*>(.*?)</a>"#, options: [.caseInsensitive, .dotMatchesLineSeparators]) {
            let ns = html as NSString
            var zweiteWahl: URL?
            for m in re.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
                let href = ns.substring(with: m.range(at: 1))
                let text = ns.substring(with: m.range(at: 2)).replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
                if passt(text) || passt(href), let u = url(href) { return u }
                if zweiteWahl == nil, passtEinstellung(text) || passtEinstellung(href) { zweiteWahl = url(href) }
            }
            if let u = zweiteWahl { return u }
        }
        if let text = body.text {
            // Reiner Text: Zeile mit „abmelden“ o. Ä. und einem Link darin oder direkt darunter
            let zeilen = text.components(separatedBy: "\n")
            for (i, zeile) in zeilen.enumerated() where passt(zeile) {
                for kandidat in zeilen[i..<min(i + 3, zeilen.count)] {
                    if let r = kandidat.range(of: #"https?://[^\s<>"\]\)]+"#, options: .regularExpression), let u = url(String(kandidat[r])) { return u }
                }
            }
        }
        return nil
    }
}
