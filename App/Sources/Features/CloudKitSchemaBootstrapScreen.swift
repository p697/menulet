#if DEBUG
import SwiftUI

/// Diagnostic UI for the explicit DEBUG launch arguments only. There is no entry point in the product UI.
struct CloudKitSchemaBootstrapScreen: View {
    @State private var started = false
    @State private var status = "Preparing isolated Development schema operation…"
    @State private var finished = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(verbatim: "CloudKit Schema Bootstrap").font(.title2)
            Text(verbatim: "Development · 7 model types").font(.headline)
            if !finished { ProgressView() }
            Text(verbatim: status).font(.system(.body, design: .monospaced)).textSelection(.enabled)
            Text(verbatim: "Normal app storage, onboarding, journal, widgets and search indexing are not opened in this launch mode.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .padding(28)
        .task {
            guard !started else { return }
            started = true
            do {
                let receipt = try await CloudKitSchemaBootstrap.run(arguments: ProcessInfo.processInfo.arguments)
                status = "COMPLETED: \(receipt.mode.rawValue), \(receipt.entityCount) model types. Temporary store removed.\nVerify Development in CloudKit Console before any Production deployment."
            } catch {
                let failure = (error as? CloudKitSchemaBootstrap.Failure)
                    ?? CloudKitSchemaBootstrap.Failure("bootstrap-failed", underlying: error)
                status = "FAILED: \(failure.diagnostic).\nNo normal app store was opened."
            }
            finished = true
        }
    }
}
#endif
