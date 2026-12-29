import Foundation

/// Wandelt Rohdaten in MailItems um und gruppiert sie zu Newslettern.
enum Classifier {

    /// Betreff-Stichwörter, bei denen eine Mail als wichtig gilt und standardmäßig im Postfach bleibt.
    static let keepKeywords = [
        "bestellung", "bestellbestätigung", "ihre bestellung", "deine bestellung", "auftrag",
        "rechnung", "invoice", "receipt", "quittung", "beleg", "zahlung", "payment", "gutschrift", "erstattung", "refund",
        "versand", "versendet", "verschickt", "lieferung", "zustellung", "sendung", "trackingnummer", "tracking-nummer", "tracking number", "tracking-id", "sendungsverfolgung", "shipped", "shipping", "delivery",
        "order #", "order confirmation", "your order", "ticket", "support", "anfrage", "case #",
        "passwort", "password", "sicherheitshinweis", "sicherheitswarnung", "security alert", "anmeldung bei", "login", "verifizierung", "verification", "bestätigungscode", "sicherheitscode", "einmalcode",
        "konto", "vertrag", "kündigung", "neuer verkauf", "retoure", "rücksendung", "ebon", "kassenbon", "schadenfall", "termin", "garantie", "zertifikat",
        "sicherheitsvorfall"   // „Information über einen IT-Sicherheitsvorfall“ kommt oft über den Newsletter-Versand, ist aber wichtig
    ]

    /// Werbewörter: Steht eins davon im Betreff, ist es Werbung – auch wenn dort „Bestellung“ o. Ä. vorkommt
    /// (z. B. „10 % auf deine Bestellung“, „Gratis-Versand sichern“).
    static let promoWords = [
        "%", "gutschein", "rabatt", "gratis", "kostenlos", "kostensl", "sichern", "angebot", "sale", "deal",
        "vorteil", "lohnt sich", "schenken", "uvp", "sonderkondition", "nur heute", "zinsen", "aktion", "jetzt schnell",
        "nur noch heute", "exklusiv", "gewinnspiel", "gift card", "geschenk", "x-mas", "black friday", "black week",
        "cyber monday", "adventskalender", "neue designs", "neuheiten", "entdecke", "newsletter", "% off", "letzte chance", "nicht verpassen", "nur für kurze zeit", "limited time", "last chance", "neues gibt", "jetzt bestellt werden", "jetzt erhältlich", "jetzt verfügbar", "sonderpreis", "wieder auf lager",
        // Cults: Meldungen über Downloads und neue Designs anderer gelten als Werbung (Verkäufe/Zahlungen bleiben)
        "benachrichtigung über den download", "neues design veröffentlicht"
    ]

    /// Diese Betreffe sind immer Werbung, auch wenn darin ein „wichtiges“ Wort vorkommt
    /// (z. B. Cults: „Benachrichtigung über den Download Support wedge …“ – „Support“ ist dort nur der Produktname).
    static let immerWerbung = ["benachrichtigung über den download", "neues design veröffentlicht", "sie haben ein neues angebot erhalten"]

    /// Mails mit einem Anmelde-Link oder Einmal-Code und tägliche FRITZ!-Berichte. Der Link gilt nur kurz – nach einem Tag ist die Mail überflüssig
    /// und wird (wie Werbung) zum Löschen vorgeschlagen. Die neueste vom selben Tag bleibt.
    static let anmeldeWoerter = [
        "sicherer link", "sicheren link", "anmeldelink", "anmelde-link", "login-link", "login link", "magic link",
        "sign in to", "sign-in link", "your login code", "your verification code", "bestätigungscode", "einmalcode",
        "einmal-code", "sicherheitscode", "anmeldecode", "verifizierungscode", "dein code", "ihr code",
        // tägliche Berichte der FRITZ!Box / des FRITZ!Repeaters: nur der neueste ist interessant
        "fritz!repeater-info", "fritz!box-info", "fritz!powerline-info", "nutzungs- und verbindungsdaten"
    ]

    /// Bitten um Bewertungen und Umfragen von Firmen – keine Unterhaltung, sondern Werbung in eigener Sache.
    static let umfrageWoerter = [
        "wie zufrieden", "zufriedenheitsbefragung", "zufriedenheistbefragung", "zufriedenheit ist uns wichtig", "zufriedenheit wichtig ist",
        "deine erfahrung mit", "ihre erfahrung mit", "wie viele sterne", "how was your", "artikel bewerten",
        "gib eine bewertung", "kundenumfrage"
    ]

    /// Mails ohne Abmelde-Link im Mailkopf, die nach Service aussehen. Bei ihnen reicht ein Abmelde-Link im Mailtext nicht als Zeichen für Werbung.
    static let serviceWoerter = ["paket", "mitgliedschaft", "buchung", "antrag", "prämieneinlösung", "registrierung", "postfach"]

    /// Antworten („Re:“, „AW:“) sind meist echte Unterhaltungen.
    static func istAntwort(_ subject: String) -> Bool {
        subject.range(of: #"^\s*(re|aw|wg|fw|fwd)\s*:"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// Soll der Mailtext nach einem Abmelde-Link durchsucht werden? Nur, wenn Kopf und Betreff nichts verraten haben.
    static func brauchtTextpruefung(_ mail: MailItem) -> Bool {
        let lower = mail.subject.lowercased()
        return !mail.isAd && !mail.hasUnsubscribe && !istAntwort(mail.subject)
            && importantKeyword(in: mail.subject) == nil
            && !serviceWoerter.contains { lower.contains($0) }
    }

    static func istAbgelaufeneAnmeldung(_ subject: String, date: Date) -> Bool {
        let lower = subject.lowercased()
        guard anmeldeWoerter.contains(where: { lower.contains($0) }) else { return false }
        return date < Date().addingTimeInterval(-24 * 3600)
    }

    /// Erledigte Meldungen: DHL-Zustellungen und Kisseo-Grußkarten sind nach einem Tag überflüssig, „unterwegs“ nach einer Woche.
    /// Liegt etwas zur Abholung bereit oder ging etwas schief, bleibt die Mail.
    static func istErledigteMeldung(_ subject: String, address: String, date: Date) -> Bool {
        let lower = subject.lowercased(), alter = Date().timeIntervalSince(date), tag = 24.0 * 3600
        let absender = groupKey(for: address)
        if absender == "kisseo.de" { return alter > tag }
        guard absender == "dhl.de",
              !["nicht", "filiale", "packstation", "abhol", "nachbar", "ablageort", "retoure", "rücksendung", "zoll"].contains(where: { lower.contains($0) }) else { return false }
        if lower.contains("zugestellt") || lower.contains("kommt heute") { return alter > tag }
        return lower.contains("ist unterwegs") && alter > 7 * tag
    }

    /// Kurze englische Werbewörter zählen nur als ganzes Wort („Win Gift Cards“ ja, „Windows“ nein).
    private static let promoWholeWords: [NSRegularExpression] = ["win", "free"].compactMap {
        try? NSRegularExpression(pattern: "(?<![\\p{L}\\p{N}])\($0)(?![\\p{L}\\p{N}])", options: [.caseInsensitive])
    }

    /// - Parameter streng: für Mails ohne Abmelde-Link. Dann zählt „Angebot“ allein nicht
    ///   (oft ein echtes Angebot vom Handwerker), nur „Angebote“, „Kreditangebote“ usw.
    static func looksPromo(_ subject: String, streng: Bool = false) -> Bool {
        // „Transaktion“ und „Redaktion“ sind keine „Aktion“
        var lower = subject.lowercased()
            .replacingOccurrences(of: "transaktion", with: "")
            .replacingOccurrences(of: "redaktion", with: "")
        if streng {
            lower = lower.replacingOccurrences(of: #"angebot(?!e)"#, with: "", options: .regularExpression)
        }
        if promoWords.contains(where: { lower.contains($0) }) { return true }
        // Preisvergleich wie „Nur 2,99 statt 29,90 EUR“ oder „0,- statt 440,48 EUR“
        if lower.range(of: #"\d[\d.,]*[-–]*\s*(€|eur|euro)?\s*statt\s*\d"#, options: .regularExpression) != nil { return true }
        // „25 € Weihnachtsgeld“, „10€ Dankeschön Bonus“
        if lower.range(of: #"\d\s*(€|eur|euro)\s+(\S+\s+)?(bonus|weihnachtsgeld|cashback|startguthaben)"#, options: .regularExpression) != nil { return true }
        // „… kann jetzt auf ooni.com bestellt werden“
        if lower.range(of: #"jetzt (auf|bei|im) .{1,40}bestellt werden"#, options: .regularExpression) != nil { return true }
        let range = NSRange(subject.startIndex..., in: subject)
        return promoWholeWords.contains { $0.firstMatch(in: subject, range: range) != nil }
    }

    /// Absender-Adressen, die nur für Werbung benutzt werden (news.delonghi.com, email-telekom.de, newsletter@…).
    /// Mails von dort gelten als Werbung, außer im Betreff steht etwas Wichtiges wie „Rechnung“.
    static func werbeAbsender(_ address: String) -> Bool {
        let lower = address.lowercased()
        guard let at = lower.lastIndex(of: "@") else { return false }
        let lokal = String(lower[..<at]), domain = String(lower[lower.index(after: at)...])
        let lokalWoerter = ["newsletter", "news", "marketing", "angebot", "angebote", "deals", "promo", "aktionen"]
        if lokalWoerter.contains(lokal) { return true }
        let labels = domain.split(separator: ".").map(String.init)
        let werbeTeile = ["news", "newsletter", "mailing", "marketing", "promo", "angebote", "nl", "e-news", "customer-mail"]
        if labels.dropLast(2).contains(where: { werbeTeile.contains($0) }) { return true }
        // z. B. email-telekom.de, newsletter-shop.de
        return labels.contains { $0.hasPrefix("email-") || $0.hasPrefix("newsletter-") || $0.hasPrefix("news-") }
    }

    /// Typisch für gefälschte Absender: unsichtbare Zeichen oder kyrillische Buchstaben,
    /// die wie lateinische aussehen (z. B. „Dоϲto⁠l‍і⁠b“ statt „Doctolib“).
    static func looksFake(_ name: String) -> Bool {
        let unsichtbar: Set<UInt32> = [0x200B, 0x200C, 0x200D, 0x2060, 0xFEFF, 0x00AD]
        var latein = false, fremd = false
        for u in name.unicodeScalars {
            if unsichtbar.contains(u.value) { return true }
            if (0x41...0x5A).contains(u.value) || (0x61...0x7A).contains(u.value) { latein = true }
            if (0x0370...0x03FF).contains(u.value) || (0x0400...0x04FF).contains(u.value) { fremd = true }
        }
        return latein && fremd
    }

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
        let promo = looksPromo(raw.subject)
        let keyword = importantKeyword(in: subject)
        let looksImportant = keyword != nil && !promo
        let precedenceBulk = ["bulk", "list"].contains((headers["precedence"] ?? "").lowercased().trimmingCharacters(in: .whitespaces))
        // Viele Werbe-Mails (und fast alle Spam-Mails) haben keinen Abmelde-Link im Kopf.
        // Die erkennt die App am Betreff – aber nur, wenn darin nichts Wichtiges wie „Anfrage“ oder „Rechnung“ steht.
        let umfrage = umfrageWoerter.contains { subject.contains($0) }
        let werbungAmBetreff = !istAntwort(raw.subject) && keyword == nil && (umfrage || looksPromo(raw.subject, streng: true))
        let immer = immerWerbung.contains { subject.contains($0) }
        let isAd = immer || istAbgelaufeneAnmeldung(raw.subject, date: raw.date) || istErledigteMeldung(raw.subject, address: address, date: raw.date) || !looksImportant && (!urls.isEmpty || precedenceBulk || werbungAmBetreff || looksFake(name) || werbeAbsender(address))
        return MailItem(
            id: "\(raw.account)|\(raw.mailbox)|\(raw.mailID)",
            mailID: raw.mailID, account: raw.account, mailbox: raw.mailbox,
            senderName: name, senderAddress: address, subject: raw.subject, date: raw.date,
            listID: listID, unsubscribeURLs: urls, oneClick: oneClick, isAd: isAd,
            messageIDHeader: (headers["message-id"] ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "<> ")))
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
