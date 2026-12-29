import AppKit
import SwiftUI

/// Kurze Anleitung (Menü Hilfe → Anleitung, ⌘ ?). Daraus entsteht auch das Anleitung-PDF im DMG.
enum Anleitung {
    struct Abschnitt: Identifiable {
        let id = UUID(); let titel: String; let symbol: String; var nummeriert = false; let punkte: [String]
    }

    static let abschnitte: [Abschnitt] = [
        Abschnitt(titel: "Wozu ist die App?", symbol: "tray.full", punkte: [
            "Sie zeigt alle Newsletter und Abos aus deinem Eingang in Apple Mail in einer Liste, sortiert nach Absender.",
            "Pro Abo entscheidest du: behalten, Werbung löschen oder abmelden und löschen. Mit „Auswahl ausführen“ wird alles in einem Rutsch erledigt.",
            "Bestellungen, Rechnungen, Versand- und Support-Mails bleiben im Postfach. Sie sind nicht angehakt und stehen unter „Keine Werbung – bleibt im Postfach“.",
            "Gelöscht wird nur in den Papierkorb von Apple Mail. Von dort lässt sich alles wiederherstellen.",
        ]),
        Abschnitt(titel: "Schritt für Schritt", symbol: "1.circle", nummeriert: true, punkte: [
            "„Eingang scannen“ klicken. Die App liest den Eingang aller Konten in Apple Mail, das dauert nur ein paar Sekunden.",
            "Links einen Newsletter anklicken. Rechts siehst du seine Mails, oben Werbung, darunter, was im Postfach bleibt.",
            "Rechts bei „Aktion“ wählen: Behalten, Werbung löschen oder Abmelden & löschen.\u{2028}→ Links erscheint ein farbiges Schild: grün Behalten, orange Löschen, rot Abmelden.",
            "So weiter mit den anderen Newslettern. Unten steht immer, was passieren wird, z. B. „2 Newsletter abmelden · 85 Mails in den Papierkorb“.",
            "„Auswahl ausführen“ klicken und die Rückfrage bestätigen.\u{2028}→ Danach zeigt die App, was erledigt ist und was du noch selbst bestätigen musst.",
        ]),
        Abschnitt(titel: "Liste links", symbol: "sidebar.left", punkte: [
            "Oben die Suche: nach Name oder Domain filtern.",
            "Die Knöpfe „Alle behalten“, „Alle löschen“, „Alle abmelden“ setzen die Aktion für alle Newsletter in der Liste auf einmal (bei einer Suche nur für die Treffer).",
            "Auf das farbige Schild in einer Zeile klicken (oder Rechtsklick auf die Zeile): Aktion direkt dort ändern.",
            "Mehrere markieren: Command-Taste (⌘) gedrückt halten und nacheinander anklicken. Noch einmal ⌘-Klick nimmt einen wieder heraus. Mit der Umschalttaste (⇧) markierst du alles dazwischen, mit ⌘ A oder dem Knopf „Alle markieren“ alle. Rechts wählst du dann eine Aktion für alle markierten zusammen.",
            "Ein grünes Schild „Behalten“ heißt: Diesen Newsletter hast du schon angesehen. So siehst du, wo du schon warst.",
            "„abgemeldet“ steht bei Newslettern, bei denen die Abmeldung schon ausgeführt wurde.",
            "„Neu einlesen“ oben rechts scannt den Eingang noch einmal, z. B. nachdem neue Mails gekommen sind.",
        ]),
        Abschnitt(titel: "Mails rechts und Vorschau", symbol: "eye", punkte: [
            "Angehakte Mails kommen in den Papierkorb, wenn die Aktion Löschen oder Abmelden ist. Jede Mail lässt sich einzeln an- oder abhaken.",
            "„Werbung anhaken“, „Alle anhaken“ und „Keine“ setzen die Häkchen für diesen Newsletter auf einmal.",
            "Auch hier lassen sich mit ⌘ oder ⇧ mehrere Mails markieren, nach einem Klick auf eine Mail mit ⌘ A alle. Sind mehrere markiert, schließt sich die Vorschau, damit du die ganze Liste siehst. Ein Klick auf das Kästchen einer markierten Mail setzt das Häkchen dann bei allen markierten.",
            "Mail anklicken oder Leertaste drücken: Die Mail erscheint mit Layout unter der Liste. Leertaste oder das rote ✕ schließt sie wieder.",
            "Die Vorschau öffnet keinen Browser und keine Links und lädt keine Bilder aus dem Internet. So erfährt der Absender nicht, dass du die Mail gelesen hast. „Bilder laden“ anhaken, wenn du die Bilder doch sehen willst.",
            "In der Vorschau: „In den Papierkorb“ legt nur diese eine Mail weg, „In Mail öffnen“ zeigt sie in Apple Mail.",
        ]),
        Abschnitt(titel: "Werbung oder wichtig?", symbol: "checkmark.shield", punkte: [
            "Als Werbung gilt eine Mail, wenn sie einen Abmelde-Link im Kopf hat (wie fast jeder Newsletter).",
            "Viele Werbe- und Spam-Mails haben keinen Abmelde-Link. Die erkennt die App am Betreff, z. B. an „Neuheiten“, „exklusiv“, „Geschenk“, „Black Week“ oder „%“. Antworten („Re:“, „AW:“) und ein einzelnes „Angebot“ (z. B. vom Handwerker) zählen dabei nicht als Werbung.",
            "Verrät der Betreff nichts, liest die App den Mailtext und sucht unten nach einem Link wie „Abmelden“, „Abbestellen“ oder „Unsubscribe“. Beim ersten Mal dauert das etwas länger, danach wird jede Mail nur einmal gelesen.",
            "Umfragen und Bitten um eine Bewertung („Wie zufrieden bist du …“) gelten auch als Werbung. Hinweise auf einen Sicherheitsvorfall bleiben im Postfach.",
            "Mails von reinen Werbe-Adressen (z. B. news.…, newsletter@…, email-telekom.de) gelten ebenfalls als Werbung, außer im Betreff steht etwas Wichtiges wie „Rechnung“ oder „Garantie“.",
            "Auch gefälschte Absender werden erkannt, deren Name mit versteckten oder fremden Buchstaben geschrieben ist (z. B. ein falsches „Doctolib“).",
            "Steht im Betreff z. B. „Bestellung“, „Rechnung“, „Versand“, „Lieferung“, „Konto“ oder „Support“, bleibt die Mail im Postfach und ist nicht angehakt.",
            "Werbewörter wie „Rabatt“, „Gutschein“, „gratis“ oder „%“ gehen vor: „10 % auf deine Bestellung“ ist Werbung.",
            "Mails mit einem Anmelde-Link oder Einmal-Code (z. B. „Dein sicherer Link zu Claude ist da“) und die täglichen FRITZ!Box-/FRITZ!Repeater-Berichte gelten nach einem Tag als überflüssig und werden mit der Werbung zum Löschen vorgeschlagen – der Link funktioniert dann ohnehin nicht mehr, und der neue Bericht ist schon da.",
            "Auch erledigte DHL-Meldungen („zugestellt“, „kommt heute“) und Kisseo-Grußkarten werden nach einem Tag vorgeschlagen, „Sendung ist unterwegs“ nach einer Woche. Meldungen zu Abholung, Filiale, Packstation oder Problemen bleiben.",
            "Download-Meldungen von Cults und „Neues Design veröffentlicht“ sind immer Werbung; Verkäufe, Zahlungen und Nachrichten bleiben.",
            "Die App kann sich irren. Vor dem Ausführen kurz rechts nachsehen, was angehakt ist.",
        ]),
        Abschnitt(titel: "Abmelden", symbol: "hand.raised", punkte: [
            "Die App versucht in dieser Reihenfolge: 1. Abmeldung mit einem Klick direkt beim Absender (ohne Browser), 2. eine Abmelde-Mail über Apple Mail, 3. die Abmeldeseite im Browser öffnen.",
            "Bei 3. steht der Newsletter im Ergebnis unter „Noch auf der Webseite bestätigen“: Im Browser auf der Abmeldeseite einmal auf „Abmelden“ bzw. „Bestätigen“ klicken.",
            "Hat ein Absender gar keinen Abmelde-Link im Mailkopf, sucht die App im Mailtext nach „Abmelden“, „Abbestellen“, „Kündigen“ oder „Unsubscribe“ und öffnet diese Seite. Gibt es das nicht, öffnet sie die Seite „E-Mail-Einstellungen“ des Absenders – dort die Werbe-Mails abschalten.",
            "„Mail öffnen“ im Ergebnis findet die Mail auch dann, wenn sie schon im Papierkorb liegt.",
            "Findet sie auch dort nichts, steht der Absender unter „Selbst abmelden“: „Mail öffnen“ klicken, ganz nach unten scrollen und dort auf „Abmelden“ klicken. Seine Werbung wird ab dann jedes Mal zum Löschen vorgeschlagen.",
            "Schließt du das Fenster, wird das Programm ganz beendet. Beim nächsten Öffnen liest es neu ein.",
            "Hat ein Absender mehrere Adressen mit gleichem Namen (z. B. holy.com und weareholy.com), meldet die App nur einmal ab und merkt sich das für alle Adressen.",
            "Manche Absender brauchen ein paar Tage, bis wirklich keine Mails mehr kommen.",
            "Die App merkt sich jede Abmeldung. Kommt mehr als 3 Tage danach trotzdem Werbung, steht der Absender ganz oben mit rotem Schild „kommt trotz Abmeldung“. Seine Werbung ist dann schon zum Löschen vorgeschlagen – auch bei jedem weiteren Mal.",
            "Mit dem Schalter „künftig immer zum Löschen vorschlagen“ (rechts) lässt sich das für jeden Absender selbst ein- oder ausschalten.",
            "Wurde ein solcher Absender noch nie abgemeldet und geht das ohne Webseite, schlägt die App gleich „Abmelden & löschen“ vor. Nur Löschen reicht nicht: Der Absender schickt sonst weiter.",
        ]),
        Abschnitt(titel: "Jeden Tag beim Hochfahren", symbol: "power", punkte: [
            "Oben links ist „Beim Hochfahren starten“ angehakt: Die App startet dann beim Anmelden am Mac von selbst.",
            "Sie wartet kurz, bis Mail die neuen Mails abgeholt hat, liest den Eingang ein und kommt nach vorne.",
            "Neue Mails seit dem letzten Mal sind mit „neu“ markiert und stehen oben. Du entscheidest dann gleich: abmelden, löschen oder behalten – und klickst „Auswahl ausführen“.",
            "Gelöscht wird nie ohne dich: Ohne „Auswahl ausführen“ passiert nichts.",
        ]),
        Abschnitt(titel: "Sicherheit", symbol: "lock", punkte: [
            "Zu Beginn ist überall „Behalten“ eingestellt. Ohne deine Auswahl passiert nichts.",
            "Vor dem Ausführen kommt immer eine Rückfrage. Bei vielen Mails (ab 100 oder ab 5 Newslettern) zeigt die App eine Liste und will erst ein Häkchen „Ich habe die Liste geprüft“.",
            "Alles Gelöschte liegt im Papierkorb von Apple Mail und lässt sich dort zurückholen.",
        ]),
        Abschnitt(titel: "Zugriffe (Erlaubnis von macOS)", symbol: "lock.shield", punkte: [
            "Die App braucht die Erlaubnis, Apple Mail zu steuern. Beim ersten Start zeigt sie dafür das Fenster „Zugriffe erlauben“ mit Ampel: grün = erledigt, orange = noch offen, rot = abgelehnt.",
            "„Zugriff erlauben“ klicken, dann im Fenster von macOS „OK“ bzw. „Erlauben“.",
            "Aus Versehen abgelehnt? Im Fenster „Einstellungen öffnen“ klicken und bei „Werbung & Abos-Aufräumer in E-Mails“ den Schalter „Mail“ einschalten. Das Fenster wird von selbst grün.",
            "Das Fenster ist jederzeit wieder zu finden: Menü „Hilfe → Zugriffe prüfen …“.",
        ]),
    ]

    /// Für den Ausdruck als formatierter Text.
    static func alsText() -> NSAttributedString {
        let aus = NSMutableAttributedString()
        let blau = NSColor(calibratedRed: 0.10, green: 0.38, blue: 0.78, alpha: 1)
        func zeile(_ s: String, _ schrift: NSFont, abstand: CGFloat = 4, einzug: CGFloat = 0, farbe: NSColor = .black, vorne: CGFloat = 0) {
            let p = NSMutableParagraphStyle()
            p.paragraphSpacing = abstand; p.paragraphSpacingBefore = vorne
            p.headIndent = einzug; p.firstLineHeadIndent = einzug > 0 ? einzug - 16 : 0
            if einzug > 0 { p.tabStops = [NSTextTab(textAlignment: .left, location: einzug)] }
            aus.append(NSAttributedString(string: s + "\n", attributes: [.font: schrift, .paragraphStyle: p, .foregroundColor: farbe]))
        }
        zeile("Werbung & Abos-Aufräumer in E-Mails – Anleitung", .boldSystemFont(ofSize: 20), abstand: 2, farbe: blau)
        zeile("Version \(version) · Newsletter und Abos aus Apple Mail in einem Rutsch aufräumen", .systemFont(ofSize: 11), abstand: 10, farbe: .darkGray)
        for a in abschnitte {
            zeile(a.titel, .boldSystemFont(ofSize: 13.5), abstand: 5, farbe: blau, vorne: 8)
            for (i, p) in a.punkte.enumerated() {
                zeile((a.nummeriert ? "\(i + 1)." : "•") + "\t" + p, .systemFont(ofSize: 10.5), abstand: 4, einzug: 18)
            }
        }
        return aus
    }

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    /// ziel != nil: ohne Dialog als PDF-Datei sichern.
    static func drucken(nach ziel: URL? = nil) {
        let info = NSPrintInfo.shared.copy() as! NSPrintInfo
        if let ziel {
            info.paperSize = NSSize(width: 595.28, height: 841.89)
            info.jobDisposition = .save
            info.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = ziel
        }
        info.orientation = .portrait
        info.topMargin = 40; info.bottomMargin = 40; info.leftMargin = 45; info.rightMargin = 45
        info.horizontalPagination = .fit; info.verticalPagination = .automatic
        let breite = info.paperSize.width - info.leftMargin - info.rightMargin
        let tv = NSTextView(frame: NSRect(x: 0, y: 0, width: breite, height: 100))
        tv.textStorage?.setAttributedString(alsText())
        tv.sizeToFit()
        // Überschriften nicht allein unten auf einer Seite stehen lassen
        let seite = info.paperSize.height - info.topMargin - info.bottomMargin
        if let lm = tv.layoutManager, let tc = tv.textContainer, let ts = tv.textStorage {
            let titel = Set(abschnitte.map(\.titel))
            var pos = 0
            let text = ts.string as NSString
            while pos < text.length {
                let absatz = text.paragraphRange(for: NSRange(location: pos, length: 0))
                let inhalt = text.substring(with: absatz).trimmingCharacters(in: .newlines)
                if titel.contains(inhalt) {
                    lm.ensureLayout(for: tc)
                    let r = lm.boundingRect(forGlyphRange: lm.glyphRange(forCharacterRange: absatz, actualCharacterRange: nil), in: tc)
                    let rest = seite - r.minY.truncatingRemainder(dividingBy: seite)
                    if rest < 90, let p = (ts.attribute(.paragraphStyle, at: absatz.location, effectiveRange: nil) as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle {
                        p.paragraphSpacingBefore += rest
                        ts.addAttribute(.paragraphStyle, value: p, range: absatz)
                    }
                }
                pos = NSMaxRange(absatz)
            }
            tv.sizeToFit()
        }
        let op = NSPrintOperation(view: tv, printInfo: info)
        if ziel != nil { op.showsPrintPanel = false; op.showsProgressPanel = false }
        op.run()
    }
}

struct AnleitungAnsicht: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("Anleitung").font(.largeTitle.bold())
                    Spacer()
                    Button { Anleitung.drucken() } label: { Label("Drucken / als PDF", systemImage: "printer") }
                }
                ForEach(Anleitung.abschnitte) { a in
                    VStack(alignment: .leading, spacing: 6) {
                        Label(a.titel, systemImage: a.symbol).font(.title3.bold()).foregroundStyle(.blue)
                        ForEach(Array(a.punkte.enumerated()), id: \.offset) { i, p in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(a.nummeriert ? "\(i + 1)." : "•")
                                    .font(a.nummeriert ? .body.bold() : .body)
                                    .foregroundStyle(a.nummeriert ? AnyShapeStyle(.blue) : AnyShapeStyle(.secondary))
                                    .frame(minWidth: 16, alignment: .trailing)
                                Text(p).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
                }
                Text("Version \(Anleitung.version)").font(.caption).foregroundStyle(.tertiary)
            }
            .padding(24)
        }
        .frame(minWidth: 560, idealWidth: 680, minHeight: 500, idealHeight: 760)
    }
}

/// Menüpunkte unter „Hilfe“.
struct HilfeMenue: View {
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        Button("Anleitung") { openWindow(id: "anleitung") }.keyboardShortcut("?", modifiers: .command)
        Button("Zugriffe prüfen …") { MailZugriff.shared.zeigen = true }
    }
}
