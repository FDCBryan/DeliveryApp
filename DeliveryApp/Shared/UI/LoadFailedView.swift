import SwiftUI

/// Shown in place of a list or order when it couldn't load, with a way to try again.
struct LoadFailedView: View {
    var title = "Couldn't load orders"
    let message: String
    let retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        } actions: {
            Button("Try again", action: retry)
                .buttonStyle(.borderedProminent)
        }
    }
}

#Preview {
    LoadFailedView(message: BackendError.missingIndex.localizedDescription) {}
}
