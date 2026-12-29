import Foundation

/// Eine Mail im Eingang.
struct MailItem: Identifiable, Hashable {
    let id: String
    let mailID: Int
    let account: String
    let mailbox: String
    let senderName: String
    let senderAddress: String
    let subject: String
    let date: Date
    let listID: String?
    let unsubscribeURLs: [URL]
    let oneClick: Bool
    /// true = Werbung/Newsletter, false = vermutlich wichtig (Bestellung, Rechnung, Support …)
    var isAd: Bool
    /// „Message-ID“ aus dem Mailkopf – findet die Mail auch nach dem Verschieben in den Papierkorb wieder
    var messageIDHeader: String = ""

    var hasUnsubscribe: Bool { !unsubscribeURLs.isEmpty }
}

enum AboAction: String, CaseIterable, Identifiable {
    case behalten = "Behalten"
    case werbungLoeschen = "Werbung löschen"
    case abmeldenUndLoeschen = "Abmelden & löschen"
    var id: String { rawValue }

    var short: String {
        switch self {
        case .behalten: "Behalten"
        case .werbungLoeschen: "Löschen"
        case .abmeldenUndLoeschen: "Abmelden"
        }
    }
}

/// Eine Mailingliste, über die abgemeldet werden kann.
struct UnsubscribeTarget: Hashable {
    let listKey: String
    let urls: [URL]
    let oneClick: Bool

    var httpsURL: URL? { urls.first { $0.scheme?.lowercased() == "https" || $0.scheme?.lowercased() == "http" } }
    var mailtoURL: URL? { urls.first { $0.scheme?.lowercased() == "mailto" } }

    var methodLabel: String {
        if oneClick, httpsURL != nil { return "Ein-Klick-Abmeldung" }
        if mailtoURL != nil { return "Abmeldung per E-Mail" }
        if httpsURL != nil { return "Abmeldung über Webseite" }
        return "Keine Abmeldeadresse"
    }

    /// Muss der Nutzer auf einer Webseite noch etwas bestätigen?
    var needsWebsite: Bool { !(oneClick && httpsURL != nil) && mailtoURL == nil && httpsURL != nil }
}

/// Ein Absender/Newsletter mit allen zugehörigen Mails.
struct Subscription: Identifiable {
    let id: String
    var name: String
    var domain: String
    var items: [MailItem]          // neueste zuerst
    var selected: Set<String>      // Mails, die in den Papierkorb sollen
    var action: AboAction = .behalten
    var unsubscribed = false
    /// Aus dem Gedächtnis: wann zuletzt abgemeldet
    var abgemeldetAm: Date?
    /// Nach der Abmeldung (plus ein paar Tage Frist) kam trotzdem wieder Werbung
    var trotzAbmeldung = false
    /// Wird bei jedem Einlesen automatisch zum Löschen vorgeschlagen
    var immerLoeschen = false
    /// Mails seit dem letzten Einlesen
    var neu = 0

    var ads: [MailItem] { items.filter(\.isAd) }
    var others: [MailItem] { items.filter { !$0.isAd } }
    var selectedItems: [MailItem] { items.filter { selected.contains($0.id) } }

    /// Je Mailingliste die neueste Abmeldeadresse.
    var unsubscribeTargets: [UnsubscribeTarget] {
        var seen = Set<String>()
        var result: [UnsubscribeTarget] = []
        for mail in items where mail.hasUnsubscribe && mail.isAd {
            let key = mail.listID ?? mail.senderAddress
            if seen.insert(key).inserted {
                result.append(UnsubscribeTarget(listKey: key, urls: mail.unsubscribeURLs, oneClick: mail.oneClick))
            }
        }
        return result
    }

    /// Vorschlag bei „immer löschen“: Wer noch nie abgemeldet wurde und sich ohne Webseite abmelden lässt,
    /// wird auch abgemeldet. Nur Löschen hilft sonst nicht, die Werbung kommt jeden Tag neu.
    var vorschlag: AboAction {
        let ziele = unsubscribeTargets
        return abgemeldetAm == nil && !ziele.isEmpty && !ziele.contains(where: \.needsWebsite) ? .abmeldenUndLoeschen : .werbungLoeschen
    }

    var methodSummary: String {
        let targets = unsubscribeTargets
        if targets.isEmpty { return "Keine Abmeldeadresse gefunden" }
        let labels = Set(targets.map(\.methodLabel))
        return labels.sorted().joined(separator: " · ")
    }
}

/// Ergebnis eines Durchlaufs.
struct RunReport {
    struct Entry: Identifiable {
        let id = UUID()
        let name: String
        let detail: String
        let url: URL?
        /// Mail, in der man selbst unten auf „Abmelden“ klicken kann
        var mail: MailItem? = nil
    }
    var done: [Entry] = []
    var pending: [Entry] = []    // „Noch zu bestätigen“
    var failed: [Entry] = []
    var trashed = 0
    var trashError: String?
}
