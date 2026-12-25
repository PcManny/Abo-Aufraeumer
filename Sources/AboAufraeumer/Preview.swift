import SwiftUI
import WebKit

// MARK: - Zeile einer Mail

struct MailRow: View {
    @Environment(AppModel.self) private var model
    let sub: Subscription
    let mail: MailItem

    var body: some View {
        HStack(spacing: 8) {
            Toggle("", isOn: Binding(get: { sub.selected.contains(mail.id) },
                                     set: { model.hakenSetzen(sub: sub.id, mail: mail.id, $0) }))
                .toggleStyle(.checkbox)
                .labelsHidden()
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(mail.subject.isEmpty ? "(kein Betreff)" : mail.subject).lineLimit(1)
                    Text(mail.senderAddress).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Text(dateFormatter.string(from: mail.date)).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                Image(systemName: "eye").font(.caption).foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
            // Klicks verarbeitet die Liste selbst – eine eigene Klick-Geste würde ⌘- und ⇧-Klick verschlucken
            .help("Klicken oder Leertaste für die Vorschau, mit ⌘ oder ⇧ mehrere markieren")
        }
        .opacity(sub.action == .behalten ? 0.55 : 1)
    }
}

// MARK: - Vorschau

struct MailPreview: View {
    @Environment(AppModel.self) private var model
    let sub: Subscription
    let mail: MailItem
    @State private var html: String?
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                Text(mail.subject.isEmpty ? "(kein Betreff)" : mail.subject)
                    .font(.headline).lineLimit(2).textSelection(.enabled)
                Spacer()
                Button { model.previewMailID = nil } label: {
                    Image(systemName: "xmark.circle.fill").font(.title3)
                }
                    .buttonStyle(.plain).foregroundStyle(.red)
                    .help("Vorschau schließen (Leertaste)")
            }
            HStack {
                Text("\(mail.senderName) <\(mail.senderAddress)>").lineLimit(1)
                Spacer()
                Text(dateFormatter.string(from: mail.date))
            }
            .font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Toggle("In den Papierkorb", isOn: model.mailBinding(sub: sub.id, mail: mail.id))
                    .toggleStyle(.checkbox)
                Toggle("Bilder laden", isOn: Binding(get: { model.previewLoadsImages },
                                                     set: { model.previewLoadsImages = $0 }))
                    .toggleStyle(.checkbox)
                    .help("Ohne Bilder erfährt der Absender nicht, dass du die Mail angesehen hast.")
                Spacer()
                Button("In Mail öffnen") {
                    let m = mail
                    Task.detached { try? MailBridge.openInMail(m) }
                }
            }
            .controlSize(.small)

            Group {
                if let html {
                    MailWebView(html: html, loadImages: model.previewLoadsImages)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))
                } else if let error {
                    Text(error).foregroundStyle(.red).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ProgressView("Mail wird geladen …").frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(minHeight: 0, maxHeight: .infinity)
            .layoutPriority(-1)

        }
        .padding(14)
        .task(id: mail.id) {
            html = nil; error = nil
            let m = mail
            do {
                let source = try await Task.detached { try MailBridge.source(of: m) }.value
                let body = Mime.body(fromSource: source)
                if let h = body.html, !h.isEmpty {
                    html = h
                } else {
                    html = Self.wrapPlainText(body.text ?? "")
                }
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    static func wrapPlainText(_ text: String) -> String {
        let escaped = text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
        return "<html><body style=\"font:14px -apple-system;white-space:pre-wrap;padding:12px\">\(escaped)</body></html>"
    }
}

// MARK: - HTML-Anzeige

/// Zeigt die Mail wie in Apple Mail an – ohne Browser, ohne JavaScript,
/// Links werden nicht geöffnet und Bilder aus dem Internet nur auf Wunsch geladen.
struct MailWebView: NSViewRepresentable {
    let html: String
    let loadImages: Bool

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        config.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        let key = "\(html.hashValue)-\(loadImages)"
        guard context.coordinator.loadedKey != key else { return }
        context.coordinator.loadedKey = key
        view.loadHTMLString(Self.withPolicy(html, loadImages: loadImages), baseURL: nil)
    }

    /// Fügt eine Content-Security-Policy ein, die Bilder/Styles/Schriften aus dem Netz sperrt.
    static func withPolicy(_ html: String, loadImages: Bool) -> String {
        let policy = loadImages
            ? "default-src 'none'; img-src * data: cid:; style-src * 'unsafe-inline'; font-src * data:"
            : "default-src 'none'; img-src data: cid:; style-src 'unsafe-inline'; font-src data:"
        let meta = "<meta http-equiv=\"Content-Security-Policy\" content=\"\(policy)\">"
        if let r = html.range(of: "<head[^>]*>", options: [.regularExpression, .caseInsensitive]) {
            var copy = html
            copy.insert(contentsOf: meta, at: r.upperBound)
            return copy
        }
        return "<html><head>\(meta)</head><body>\(html)</body></html>"
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var loadedKey: String?

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
            // Nur das Laden der Mail selbst erlauben – Klicks auf Links öffnen nichts.
            decisionHandler(action.navigationType == .other ? .allow : .cancel)
        }
    }
}
