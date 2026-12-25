import Foundation

/// Spricht per AppleScript (osascript) mit Apple Mail.
/// Liest Mails, verschiebt Mails in den Papierkorb und verschickt Abmelde-Mails.
enum MailBridge {
    struct BridgeError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    struct Inbox {
        let account: String
        let mailbox: String
        let count: Int
    }

    /// Rohdaten einer Mail, so wie sie aus Apple Mail kommen.
    struct RawMail {
        let mailID: Int
        let account: String
        let mailbox: String
        let sender: String
        let subject: String
        let date: Date
        let headers: String
    }

    // MARK: - osascript

    static func run(_ script: String, args: [String] = []) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-"] + args
        let input = Pipe(), output = Pipe(), errors = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = errors
        try process.run()
        input.fileHandleForWriting.write(script.data(using: .utf8)!)
        try input.fileHandleForWriting.close()
        // Erst vollständig lesen, dann warten – sonst blockiert eine volle Pipe.
        let outData = output.fileHandleForReading.readDataToEndOfFile()
        let errData = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let text = String(data: errData, encoding: .utf8) ?? ""
            if text.contains("-1743") || text.localizedCaseInsensitiveContains("not authorized") {
                throw BridgeError(message: "Kein Zugriff auf Mail. Bitte in Systemeinstellungen › Datenschutz & Sicherheit › Automation der App „Werbung & Abos-Aufräumer in E-Mails“ den Zugriff auf Mail erlauben.")
            }
            throw BridgeError(message: "Apple Mail meldet einen Fehler: \(text.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
        var text = String(data: outData, encoding: .utf8) ?? ""
        if text.hasSuffix("\n") { text.removeLast() }
        return text
    }

    // MARK: - Lesen

    static func listInboxes() throws -> [Inbox] {
        let script = """
        tell application "Mail"
          set out to ""
          repeat with mb in (mailboxes of inbox)
            set out to out & (name of account of mb) & tab & (name of mb) & tab & (count of messages of mb) & linefeed
          end repeat
          return out
        end tell
        """
        return try run(script)
            .split(separator: "\n")
            .compactMap { line in
                let parts = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
                guard parts.count == 3, let count = Int(parts[2]) else { return nil }
                return Inbox(account: parts[0], mailbox: parts[1], count: count)
            }
    }

    /// Liest Mails einer Mailbox. Ohne Bereich (from/to = 0) wird die ganze Mailbox auf einmal gelesen –
    /// bei Apple Mail ist das um ein Vielfaches schneller als Bereiche („messages 1 thru 150“).
    private static let scanScript = """
    on run argv
      set accName to item 1 of argv
      set mbName to item 2 of argv
      set i1 to (item 3 of argv) as integer
      set i2 to (item 4 of argv) as integer
      set FS to character id 31
      set RS to character id 30
      set nowD to current date
      tell application "Mail"
        set mb to mailbox mbName of account accName
        if i1 is 0 then
          set {ids, snds, subjs, dts} to {id, sender, subject, date received} of messages of mb
          set hs to all headers of messages of mb
        else
          set {ids, snds, subjs, dts} to {id, sender, subject, date received} of messages i1 thru i2 of mb
          set hs to missing value
          try
            set hs to all headers of messages i1 thru i2 of mb
          end try
          if hs is missing value then
            set hs to {}
            repeat with k from i1 to i2
              set h to ""
              try
                set h to all headers of message k of mb
              end try
              set end of hs to h
            end repeat
          end if
        end if
      end tell
      if (count of hs) is not (count of ids) then error "Header-Anzahl passt nicht"
      set out to {}
      repeat with k from 1 to count of ids
        set h to ""
        try
          set h to (item k of hs) as string
        end try
        set s to ""
        try
          set s to (item k of subjs) as string
        end try
        set snd to ""
        try
          set snd to (item k of snds) as string
        end try
        set dd to 0
        try
          set dd to ((item k of dts) - nowD)
        end try
        set end of out to ((item k of ids) as string) & FS & snd & FS & s & FS & (dd as string) & FS & h
      end repeat
      set AppleScript's text item delimiters to RS
      return out as string
    end run
    """

    static func scanChunk(_ inbox: Inbox, from: Int, to: Int) throws -> [RawMail] {
        let now = Date()
        let text = try run(scanScript, args: [inbox.account, inbox.mailbox, String(from), String(to)])
        return text.split(separator: "\u{1E}").compactMap { record in
            let f = record.split(separator: "\u{1F}", maxSplits: 4, omittingEmptySubsequences: false).map(String.init)
            guard f.count == 5, let id = Int(f[0]) else { return nil }
            let offset = Double(f[3].replacingOccurrences(of: ",", with: ".")) ?? 0
            return RawMail(mailID: id, account: inbox.account, mailbox: inbox.mailbox,
                           sender: f[1], subject: f[2],
                           date: now.addingTimeInterval(offset), headers: f[4])
        }
    }

    /// Ganze Mailbox lesen; schlägt das fehl, stückweise mit Fortschritt.
    static func scanMailbox(_ inbox: Inbox, progress: (Int) -> Void) throws -> [RawMail] {
        if let all = try? scanChunk(inbox, from: 0, to: 0), !all.isEmpty {
            progress(inbox.count)
            return all
        }
        var result: [RawMail] = []
        var start = 1
        while start <= inbox.count {
            let end = min(start + 299, inbox.count)
            result += try scanChunk(inbox, from: start, to: end)
            progress(end)
            start = end + 1
        }
        return result
    }

    // MARK: - Papierkorb

    private static let trashScript = """
    on run argv
      set accName to item 1 of argv
      set mbName to item 2 of argv
      set n to 0
      tell application "Mail"
        set mb to mailbox mbName of account accName
        repeat with k from 3 to count of argv
          try
            set mid to (item k of argv) as integer
            set m to first message of mb whose id is mid
            delete m
            set n to n + 1
          end try
        end repeat
      end tell
      return n as string
    end run
    """

    /// Verschiebt die Mails in den Papierkorb (wie „Löschen“ in Apple Mail). Gibt die Anzahl zurück.
    static func moveToTrash(_ mails: [MailItem]) throws -> Int {
        var total = 0
        let groups = Dictionary(grouping: mails) { "\($0.account)\u{1F}\($0.mailbox)" }
        for (_, items) in groups {
            guard let first = items.first else { continue }
            for chunk in stride(from: 0, to: items.count, by: 100).map({ Array(items[$0..<min($0 + 100, items.count)]) }) {
                let args = [first.account, first.mailbox] + chunk.map { String($0.mailID) }
                total += Int(try run(trashScript, args: args)) ?? 0
            }
        }
        return total
    }

    // MARK: - Vorschau

    private static let contentScript = """
    on run argv
      set mid to (item 3 of argv) as integer
      tell application "Mail"
        set mb to mailbox (item 2 of argv) of account (item 1 of argv)
        set m to first message of mb whose id is mid
        return content of m
      end tell
    end run
    """

    /// Reiner Text der Mail – ohne Bilder, so werden auch keine Zählpixel geladen.
    static func content(of mail: MailItem) throws -> String {
        try run(contentScript, args: [mail.account, mail.mailbox, String(mail.mailID)])
    }

    /// Sucht die Mail erst im Eingang, sonst (z. B. schon gelöscht) in allen Postfächern des Kontos über die Message-ID.
    private static let openScript = """
    on run argv
      set mid to (item 3 of argv) as integer
      set hid to item 4 of argv
      tell application "Mail"
        set acc to account (item 1 of argv)
        set m to missing value
        try
          set m to first message of mailbox (item 2 of argv) of acc whose id is mid
        end try
        if m is missing value and hid is not "" then
          repeat with mb in mailboxes of acc
            try
              set m to first message of mb whose message id is hid
              exit repeat
            end try
          end repeat
        end if
        if m is missing value then error "Die Mail wurde nicht gefunden – vielleicht ist der Papierkorb schon geleert."
        open m
        activate
      end tell
    end run
    """

    private static let sourceScript = """
    on run argv
      set mid to (item 3 of argv) as integer
      tell application "Mail"
        set mb to mailbox (item 2 of argv) of account (item 1 of argv)
        return source of (first message of mb whose id is mid)
      end tell
    end run
    """

    private static let sourcesScript = """
    on run argv
      set out to {}
      tell application "Mail"
        set mb to mailbox (item 2 of argv) of account (item 1 of argv)
        repeat with k from 3 to count of argv
          set s to ""
          try
            set s to source of (first message of mb whose id is ((item k of argv) as integer))
          end try
          set end of out to s
        end repeat
      end tell
      set AppleScript's text item delimiters to character id 30
      return out as string
    end run
    """

    /// Quelltexte mehrerer Mails derselben Mailbox auf einmal – viel schneller als einzeln. Nicht lesbare sind leer.
    static func sources(account: String, mailbox: String, ids: [Int]) throws -> [String] {
        let text = try run(sourcesScript, args: [account, mailbox] + ids.map(String.init))
        let parts = text.split(separator: "\u{1E}", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == ids.count else { throw BridgeError(message: "Anzahl der Mailtexte passt nicht") }
        return parts
    }

    /// Kompletter Quelltext der Mail (für die gerenderte Vorschau).
    static func source(of mail: MailItem) throws -> String {
        try run(sourceScript, args: [mail.account, mail.mailbox, String(mail.mailID)])
    }

    /// Öffnet die Mail in Apple Mail (mit Bildern und Layout).
    static func openInMail(_ mail: MailItem) throws {
        _ = try run(openScript, args: [mail.account, mail.mailbox, String(mail.mailID), mail.messageIDHeader])
    }

    // MARK: - Abmelde-Mail

    private static let sendScript = """
    on run argv
      tell application "Mail"
        set m to make new outgoing message with properties {subject:(item 2 of argv), content:(item 3 of argv), visible:false}
        tell m to make new to recipient at end of to recipients with properties {address:(item 1 of argv)}
        send m
      end tell
      return "ok"
    end run
    """

    static func sendMail(to address: String, subject: String, body: String) throws {
        _ = try run(sendScript, args: [address, subject, body])
    }
}
