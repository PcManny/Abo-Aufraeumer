import Foundation

/// Holt aus dem Quelltext einer Mail den HTML- bzw. Text-Teil und dekodiert ihn.
enum Mime {
    struct Body {
        var html: String?
        var text: String?
    }

    static func body(fromSource source: String) -> Body {
        let normalized = source.replacingOccurrences(of: "\r\n", with: "\n")
        var result = Body()
        walk(normalized, into: &result, depth: 0)
        return result
    }

    private static func walk(_ entity: String, into result: inout Body, depth: Int) {
        guard depth < 12 else { return }
        let (headerBlock, body) = splitHeader(entity)
        let headers = Classifier.parseHeaders(headerBlock)
        let (type, params) = parseContentType(headers["content-type"] ?? "text/plain")
        let disposition = (headers["content-disposition"] ?? "").lowercased()
        if disposition.hasPrefix("attachment") { return }

        if type.hasPrefix("multipart/"), let boundary = params["boundary"] {
            for part in splitMultipart(body, boundary: boundary) {
                walk(part, into: &result, depth: depth + 1)
            }
            return
        }
        guard type == "text/html" || type == "text/plain" else { return }
        let decoded = decode(body, transfer: (headers["content-transfer-encoding"] ?? "").lowercased(),
                             charset: params["charset"])
        if type == "text/html", result.html == nil { result.html = decoded }
        if type == "text/plain", result.text == nil { result.text = decoded }
    }

    private static func splitHeader(_ entity: String) -> (String, String) {
        if let r = entity.range(of: "\n\n") {
            return (String(entity[..<r.lowerBound]), String(entity[r.upperBound...]))
        }
        return (entity, "")
    }

    static func parseContentType(_ value: String) -> (String, [String: String]) {
        let pieces = value.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
        let type = (pieces.first ?? "text/plain").lowercased()
        var params: [String: String] = [:]
        for p in pieces.dropFirst() {
            guard let eq = p.firstIndex(of: "=") else { continue }
            let key = p[..<eq].trimmingCharacters(in: .whitespaces).lowercased()
            let val = p[p.index(after: eq)...].trimmingCharacters(in: CharacterSet(charactersIn: "\" "))
            params[key] = val
        }
        return (type, params)
    }

    private static func splitMultipart(_ body: String, boundary: String) -> [String] {
        let marker = "--" + boundary
        var parts: [String] = []
        var current: [Substring]? = nil
        for line in body.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed == marker + "--" {
                if let c = current { parts.append(c.joined(separator: "\n")) }
                current = nil
                break
            }
            if trimmed == marker {
                if let c = current { parts.append(c.joined(separator: "\n")) }
                current = []
                continue
            }
            current?.append(line)
        }
        if let c = current { parts.append(c.joined(separator: "\n")) }
        return parts
    }

    private static func decode(_ body: String, transfer: String, charset: String?) -> String {
        let encoding = stringEncoding(charset)
        if transfer.contains("base64") {
            let cleaned = body.filter { !$0.isWhitespace }
            if let data = Data(base64Encoded: cleaned, options: .ignoreUnknownCharacters) {
                return string(from: data, encoding)
            }
            return body
        }
        if transfer.contains("quoted-printable") {
            return string(from: quotedPrintable(body), encoding)
        }
        return body
    }

    private static func quotedPrintable(_ text: String) -> Data {
        var out = Data()
        let bytes = Array(text.utf8)
        var i = 0
        func hex(_ b: UInt8) -> UInt8? {
            switch b {
            case 48...57: return b - 48
            case 65...70: return b - 55
            case 97...102: return b - 87
            default: return nil
            }
        }
        while i < bytes.count {
            let b = bytes[i]
            if b == UInt8(ascii: "=") {
                if i + 1 < bytes.count, bytes[i + 1] == UInt8(ascii: "\n") { i += 2; continue }   // weicher Zeilenumbruch
                if i + 2 < bytes.count, let h = hex(bytes[i + 1]), let l = hex(bytes[i + 2]) {
                    out.append(h << 4 | l); i += 3; continue
                }
            }
            out.append(b); i += 1
        }
        return out
    }

    private static func stringEncoding(_ charset: String?) -> String.Encoding {
        guard let charset, !charset.isEmpty else { return .utf8 }
        let cf = CFStringConvertIANACharSetNameToEncoding(charset as CFString)
        if cf == kCFStringEncodingInvalidId { return .utf8 }
        return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cf))
    }

    private static func string(from data: Data, _ encoding: String.Encoding) -> String {
        String(data: data, encoding: encoding)
            ?? String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .windowsCP1252)
            ?? String(decoding: data, as: UTF8.self)
    }
}
