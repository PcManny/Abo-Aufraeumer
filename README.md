# Werbung & Abos-Aufräumer in E-Mails

<img src="Icon/AppIcon.png" width="128" align="right" alt="App-Symbol">

Ein kostenloses Mac-Programm, das alle Newsletter und Abos aus dem Eingang von **Apple Mail** in **einer** Liste zeigt.
Pro Abo entscheidest du: behalten, Werbung löschen oder abmelden und löschen. Dann erledigt „Auswahl ausführen“ alles in einem Rutsch.
Bestellungen, Rechnungen, Versand- und Support-Mails bleiben im Postfach.
Selbst gebaut, für Familie und Freunde gedacht, für alle freigegeben.

*English summary below.*

## Was die App kann

| Aktion | Was passiert |
|---|---|
| **Behalten** | Das Abo bleibt, nichts wird gelöscht. |
| **Werbung löschen** | Die angehakten Mails kommen in den Papierkorb, das Abo bleibt. |
| **Abmelden & löschen** | Die App meldet dich ab und legt die angehakten Mails in den Papierkorb. |

- **Alles auf einen Blick:** Newsletter nach Absender gruppiert, mit Anzahl der Werbe-Mails. Farbige Schilder zeigen, was du gewählt hast und wo du schon warst.
- **Wichtiges bleibt:** Mails mit „Bestellung“, „Rechnung“, „Versand“, „Konto“ & Co. im Betreff sind nicht angehakt. Werbewörter wie „Rabatt“ oder „Gutschein“ gehen vor („10 % auf deine Bestellung“ ist Werbung).
- **Vorschau ohne Spuren:** Mail anklicken oder **Leertaste**: Die Mail erscheint mit Layout, aber ohne Browser, ohne JavaScript, ohne Links und ohne Bilder aus dem Internet. So erfährt der Absender nicht, dass du sie gelesen hast.
- **Abmelden, so einfach wie möglich:** zuerst mit einem Klick direkt beim Absender (RFC 8058, ohne Browser), sonst per Abmelde-Mail, sonst öffnet sich die Abmeldeseite und steht unter „Noch zu bestätigen“.
- **Sicher:** Zu Beginn steht alles auf „Behalten“. Vor dem Ausführen kommt immer eine Rückfrage, bei vielen Mails mit Liste zum Prüfen. Gelöscht wird nur in den Papierkorb von Apple Mail, also wiederherstellbar.
- **Schnell:** Der ganze Eingang ist in wenigen Sekunden gescannt.

## Installieren

Voraussetzung: **macOS 14 (Sonoma) oder neuer**, Apple Mail mit eingerichtetem Postfach.

1. Unter **Releases** (rechts auf dieser Seite) **`Abo-Aufraeumer.dmg`** laden und doppelklicken.
2. Im Fenster die App auf den Ordner **Programme** ziehen.
3. Die App starten. Im Fenster „Zugriffe erlauben“ auf **„Zugriff erlauben“** klicken und bei macOS **„OK“** wählen. Die App braucht das, um Apple Mail zu steuern.

Die Anleitung liegt als PDF im DMG und ist in der App unter **Hilfe › Anleitung** (⌘ ?).
Die App ist mit einer Apple-Developer-ID signiert und bei Apple beglaubigt (notarisiert).

## Selbst bauen

Braucht die Xcode-Befehlszeilenwerkzeuge (Swift 5.10).

```bash
./build.sh && open "Werbung & Abos-Aufräumer in E-Mails.app"
```

Weitergabe (signiert und beglaubigt, braucht eine Developer ID und ein `notarytool`-Profil):

```bash
./release.sh            # legt DMG, ZIP und Anleitung in Installation/ ab
./release.sh --install  # zusätzlich nach /Applications
```

Nur lesen, nichts verändern (zeigt die Gruppierung als Text):

```bash
"Werbung & Abos-Aufräumer in E-Mails.app/Contents/MacOS/AboAufraeumer" --report
```

## Technik

Die App spricht per AppleScript mit Apple Mail und liest dabei nur den Eingang. Werbung erkennt sie am
`List-Unsubscribe`-Header der Mails, bei Mails ohne diesen Header an Werbewörtern im Betreff oder an einem Link „Abmelden“ im Mailtext. Ins Internet geht nur die Abmeldung selbst, sonst sendet die App keine Daten.

- `Sources/AboAufraeumer/MailBridge.swift`: Anbindung an Mail (lesen, Papierkorb, Abmelde-Mail)
- `Classifier.swift`: Header auswerten, Werbung erkennen, gruppieren
- `TextPruefung.swift`: Abmelde-Link im Mailtext suchen, Ergebnis merken
- `Unsubscriber.swift`: Abmelden
- `Mime.swift`, `Preview.swift`: Vorschau
- `AppModel.swift`, `Views.swift`: Zustand und Oberfläche
- `Zugriffe.swift`: Fenster „Zugriffe erlauben“
- `Anleitung.swift`: Anleitung in der App und als PDF
- `Icon/make_icon.swift`: zeichnet das App-Symbol
- `release.sh`, `Tools/`: beglaubigte Weitergabe mit DMG

## Fragen, Fehler, Ideen

Gern unter **Issues** melden. Das ist ein Freizeitprojekt, Antworten können dauern, Verbesserungen sind willkommen.

## Lizenz

MIT: frei nutzbar und veränderbar, ohne Gewähr. Siehe [LICENSE](LICENSE).
Entstanden mit Hilfe von Claude (KI-Assistent von Anthropic).

---

## English summary

A free, open-source macOS app (14+) that lists every newsletter and subscription in your Apple Mail inbox, grouped by sender.
For each one choose *keep*, *delete ads* or *unsubscribe & delete*, then run everything in one go.
Orders, invoices, shipping and support mails stay in the inbox. Unsubscribing uses RFC 8058 one-click where possible,
otherwise an unsubscribe e-mail or the sender's web page. Mails only go to Mail's trash, so everything can be restored.
Private preview without remote images, scripts or links. German user interface. Signed and notarized.
