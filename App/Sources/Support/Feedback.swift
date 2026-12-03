import Catalog
import MessageUI
import SwiftUI
import UIKit

/// Writing to us: the address, and the letters the app starts for the person.
@MainActor
enum Feedback {
    /// The one place the address is written.
    nonisolated static let address = "hello@menulet.app"

    struct Letter: Identifiable, Equatable {
        let id = UUID()
        let subject: String
        let body: String

        /// The same letter for the system's own mail app.
        var mailto: URL? {
            var components = URLComponents()
            components.scheme = "mailto"
            components.path = Feedback.address
            components.queryItems = [URLQueryItem(name: "subject", value: subject), URLQueryItem(name: "body", value: body)]
            return components.url
        }
    }

    static func general() -> Letter {
        Letter(subject: L10n.tr("小酒单意见反馈"), body: "\n\n" + footer())
    }

    /// Searched for something and found nothing.
    static func missing(_ query: String) -> Letter {
        Letter(subject: L10n.tr("小酒单缺了：{0}", query), body: L10n.tr("我搜了「{0}」，没找到。", query) + "\n\n" + footer())
    }

    static func problem(with recipe: Recipe) -> Letter {
        Letter(subject: L10n.tr("配方问题：{0}", recipe.name),
               body: L10n.tr("这款配方的问题：") + "\n\n\n" + footer(["recipe: \(recipe.id) · \(recipe.versionName) · \(recipe.name)"]))
    }

    /// What a reply needs to reproduce it, in no particular language: the app, the system, the app's language.
    static func footer(_ extra: [String] = []) -> String {
        (["—", AppInfo.title, "iOS \(UIDevice.current.systemVersion)", "language: \(L10n.language)"] + extra)
            .joined(separator: "\n")
    }
}

extension View {
    /// Sends `letter` once it is set: the system mail sheet when this device sends mail, else the mail app, else the
    /// address to copy.
    func feedback(_ letter: Binding<Feedback.Letter?>) -> some View {
        modifier(FeedbackPresenter(letter: letter))
    }
}

private struct FeedbackPresenter: ViewModifier {
    @Binding var letter: Feedback.Letter?
    @State private var composing: Feedback.Letter?
    @State private var showingAddress = false
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content
            .onChange(of: letter) { send() }
            .sheet(item: $composing) { letter in
                MailComposer(letter: letter) { composing = nil }.ignoresSafeArea()
            }
            .alert(L10n.tr("写信给我们"), isPresented: $showingAddress) {
                Button(L10n.tr("复制地址")) { UIPasteboard.general.string = Feedback.address }
                Button(L10n.tr("好的"), role: .cancel) {}
            } message: {
                Text(verbatim: L10n.tr("这台设备还没有设置邮件。可以把想说的发到 {0}。", Feedback.address))
            }
    }

    private func send() {
        guard let current = letter else { return }
        letter = nil
        if MFMailComposeViewController.canSendMail() {
            composing = current
        } else if let url = current.mailto {
            openURL(url) { opened in if !opened { showingAddress = true } }
        } else {
            showingAddress = true
        }
    }
}

/// The system's mail sheet with the letter written in.
private struct MailComposer: UIViewControllerRepresentable {
    let letter: Feedback.Letter
    let done: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(done: done) }

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let controller = MFMailComposeViewController()
        controller.mailComposeDelegate = context.coordinator
        controller.setToRecipients([Feedback.address])
        controller.setSubject(letter.subject)
        controller.setMessageBody(letter.body, isHTML: false)
        return controller
    }

    func updateUIViewController(_ controller: MFMailComposeViewController, context: Context) {}

    final class Coordinator: NSObject, MFMailComposeViewControllerDelegate {
        let done: () -> Void
        init(done: @escaping () -> Void) { self.done = done }

        func mailComposeController(_ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult, error: Error?) {
            done()
        }
    }
}
