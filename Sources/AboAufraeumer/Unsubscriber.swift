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
}
