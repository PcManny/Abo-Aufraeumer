import Foundation

/// Wandelt Rohdaten in MailItems um und gruppiert sie zu Newslettern.
enum Classifier {

    /// Betreff-Stichwörter, bei denen eine Mail als wichtig gilt und standardmäßig im Postfach bleibt.
    static let keepKeywords = [
        "bestellung", "bestellbestätigung", "ihre bestellung", "deine bestellung", "auftrag",
        "rechnung", "invoice", "receipt", "quittung", "beleg", "zahlung", "payment", "gutschrift", "erstattung", "refund",
        "versand", "versendet", "verschickt", "lieferung", "zustellung", "sendung", "tracking", "shipped", "shipping", "delivery",
        "order #", "order confirmation", "your order", "ticket", "support", "anfrage", "case #",
        "passwort", "password", "sicherheitshinweis", "sicherheitswarnung", "security alert", "anmeldung bei", "login", "verifizierung", "verification", "bestätigungscode", "sicherheitscode", "einmalcode",
        "konto", "vertrag", "kündigung", "neuer verkauf", "retoure", "rücksendung"
    ]

    /// Werbewörter: Steht eins davon im Betreff, ist es Werbung – auch wenn dort „Bestellung“ o. Ä. vorkommt
    /// (z. B. „10 % auf deine Bestellung“, „Gratis-Versand sichern“).
    static let promoWords = [
        "%", "gutschein", "rabatt", "gratis", "kostenlos", "kostensl", "sichern", "angebot", "sale", "deal",
        "vorteil", "lohnt sich", "schenken", "uvp", "sonderkondition", "nur heute", "zinsen", "aktion", "jetzt schnell"
    ]

    /// Stichwörter zählen nur am Wortanfang: „Rechnung“, „Rechnungsnummer“ ja – „Stromrechnung“ nein.
    private static let keywordPatterns: [(String, NSRegularExpression)] = keepKeywords.compactMap { word in
        let pattern = "(?<![\\p{L}\\p{N}])" + NSRegularExpression.escapedPattern(for: word)
        return (try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive])).map { (word, $0) }
    }

    /// Diese Wörter zählen auch mitten im Wort: „Tarifbestätigung“, „Kundenkonto“, „Teilnahmebedingungen“ …
    static let keepAnywhere = ["bestätigung", "abrechnung", "konto", "bedingungen", "erstattung"]

    static func importantKeyword(in subject: String) -> String? {
        let lower = subject.lowercased()
        if let hit = keepAnywhere.first(where: { lower.contains($0) }) { return hit }
        let range = NSRange(subject.startIndex..., in: subject)
        return keywordPatterns.first { $0.1.firstMatch(in: subject, range: range) != nil }?.0
    }

    /// Freemail-Domains: hier wird nach voller Adresse statt nach Domain gruppiert.
    static let freemail: Set<String> = [
        "gmail.com", "googlemail.com", "gmx.de", "gmx.net", "gmx.at", "web.de", "t-online.de", "outlook.com",
        "outlook.de", "hotmail.com", "hotmail.de", "live.com", "live.de", "yahoo.com", "yahoo.de", "icloud.com",
        "me.com", "mac.com", "aol.com", "mail.de", "posteo.de", "freenet.de", "proton.me", "protonmail.com"
    ]

    static func makeItem(_ raw: MailBridge.RawMail) -> MailItem {
        let headers = parseHeaders(raw.headers)
        let (name, address) = parseSender(raw.sender)
        let urls = parseUnsubscribe(headers["list-unsubscribe"] ?? "")
        let oneClick = (headers["list-unsubscribe-post"] ?? "").lowercased().contains("one-click")
        let listID = headers["list-id"].map { value -> String in
            if let r = value.range(of: #"<([^>]+)>"#, options: .regularExpression) {
                return String(value[r]).trimmingCharacters(in: CharacterSet(charactersIn: "<>"))
            }
            return value.trimmingCharacters(in: .whitespaces)
        }
        let subject = raw.subject.lowercased()
        let looksPromo = promoWords.contains { subject.contains($0) }
        let looksImportant = importantKeyword(in: subject) != nil && !looksPromo
        let precedenceBulk = ["bulk", "list"].contains((headers["precedence"] ?? "").lowercased().trimmingCharacters(in: .whitespaces))
        let isAd = (!urls.isEmpty || precedenceBulk) && !looksImportant
        return MailItem(
            id: "\(raw.account)|\(raw.mailbox)|\(raw.mailID)",
            mailID: raw.mailID, account: raw.account, mailbox: raw.mailbox,
            senderName: name, senderAddress: address, subject: raw.subject, date: raw.date,
            listID: listID, unsubscribeURLs: urls, oneClick: oneClick, isAd: isAd)
    }

    /// Gruppiert nach Absender-Domain. Es werden nur Gruppen gezeigt, die Newsletter enthalten.
    static func group(_ items: [MailItem]) -> [Subscription] {
        let groups = Dictionary(grouping: items) { groupKey(for: $0.senderAddress) }
        var result: [Subscription] = []
        for (key, mails) in groups {
            guard mails.contains(where: { $0.isAd || $0.hasUnsubscribe }) else { continue }
            let sorted = mails.sorted { $0.date > $1.date }
            let nameSource = sorted.filter(\.isAd).isEmpty ? sorted : sorted.filter(\.isAd)
            let names = Dictionary(grouping: nameSource.map(\.senderName).filter { !$0.isEmpty }) { $0 }
            let name = names.max { $0.value.count < $1.value.count }?.key ?? key
            result.append(Subscription(
                id: key, name: name, domain: key, items: sorted,
                selected: Set(sorted.filter(\.isAd).map(\.id))))
        }
        return result.sorted {
            $0.ads.count != $1.ads.count ? $0.ads.count > $1.ads.count
                : $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    // MARK: - Hilfsfunktionen

    static func groupKey(for address: String) -> String {
        let lower = address.lowercased()
        guard let at = lower.lastIndex(of: "@") else { return lower }
        let domain = String(lower[lower.index(after: at)...])
        if freemail.contains(domain) { return lower }
        let labels = domain.split(separator: ".")
        guard labels.count > 2 else { return domain }
        let secondLevel = ["co", "com", "org", "net", "gov", "ac", "or"]
        if labels.last!.count == 2, secondLevel.contains(String(labels[labels.count - 2])) {
            return labels.suffix(3).joined(separator: ".")
        }
        return labels.suffix(2).joined(separator: ".")
    }

    static func parseHeaders(_ raw: String) -> [String: String] {
        var unfolded: [String] = []
        for line in raw.split(omittingEmptySubsequences: false, whereSeparator: { $0 == "\n" || $0 == "\r" }) {
            if let first = line.first, first == " " || first == "\t", !unfolded.isEmpty {
                unfolded[unfolded.count - 1] += " " + line.trimmingCharacters(in: .whitespaces)
            } else if !line.isEmpty {
                unfolded.append(String(line))
            }
        }
        var result: [String: String] = [:]
        for line in unfolded {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].lowercased()
            guard result[name] == nil else { continue }
            result[name] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        return result
    }

    static func parseUnsubscribe(_ value: String) -> [URL] {
        guard let regex = try? NSRegularExpression(pattern: "<([^>]+)>") else { return [] }
        let range = NSRange(value.startIndex..., in: value)
        return regex.matches(in: value, range: range).compactMap { match in
            guard let r = Range(match.range(at: 1), in: value) else { return nil }
            let text = value[r].replacingOccurrences(of: " ", with: "")
            guard let url = URL(string: text), let scheme = url.scheme?.lowercased(),
                  ["https", "http", "mailto"].contains(scheme) else { return nil }
            return url
        }
    }

    static func parseSender(_ sender: String) -> (name: String, address: String) {
        if let lt = sender.lastIndex(of: "<"), let gt = sender.lastIndex(of: ">"), lt < gt {
            let address = String(sender[sender.index(after: lt)..<gt]).trimmingCharacters(in: .whitespaces)
            var name = String(sender[..<lt]).trimmingCharacters(in: .whitespaces)
            name = name.trimmingCharacters(in: CharacterSet(charactersIn: "\"' "))
            return (name.isEmpty ? address : name, address)
        }
        let address = sender.trimmingCharacters(in: .whitespaces)
        return (address, address)
    }
}
