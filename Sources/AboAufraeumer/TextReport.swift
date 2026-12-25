import Foundation

/// Nur lesend: `AboAufraeumer --report` liest den Eingang ein und gibt die Gruppierung als Text aus.
enum TextReport {
    static func runAndExit() -> Never {
        do {
            var items: [MailItem] = []
            for inbox in try MailBridge.listInboxes() where inbox.count > 0 {
                items += try MailBridge.scanMailbox(inbox) { _ in }.map(Classifier.makeItem)
            }
            let (geprueft, ungeprueft) = TextPruefung.ergaenzen(items) { _, _ in }
            items = geprueft
            if ungeprueft > 0 { print("Text nicht lesbar: \(ungeprueft)") }
            let subs = Classifier.group(items)
            print("Mails: \(items.count) · Newsletter-Gruppen: \(subs.count) · Werbemails: \(subs.reduce(0) { $0 + $1.ads.count })")
            for sub in subs {
                print("\(sub.ads.count)\t\(sub.others.count)\t\(sub.name) [\(sub.domain)] – \(sub.methodSummary)")
                for o in sub.others.prefix(3) { print("\t\tbleibt: \(o.subject)") }
            }
            if CommandLine.arguments.contains("--all") {
                print("\n--- Alle Mails mit Abmelde-Header ---")
                for sub in subs { for m in sub.items where m.hasUnsubscribe {
                    print("\(m.isAd ? "WERBUNG" : "BLEIBT")\t\(sub.name)\t\(m.subject)")
                } }
            }
            print("\n--- Trotz Abmelde-Header als wichtig behalten (Stichwort im Betreff) ---")
            for sub in subs {
                for o in sub.others where o.hasUnsubscribe {
                    print("\(sub.name)\t[\(Classifier.importantKeyword(in: o.subject) ?? "-")]\t\(o.subject)")
                }
            }
            exit(0)
        } catch {
            FileHandle.standardError.write(Data("Fehler: \(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }
}
