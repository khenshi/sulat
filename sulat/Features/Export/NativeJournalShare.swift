import SwiftUI

struct NativeJournalShare: UIViewControllerRepresentable {
    let url: URL
    let completion: @MainActor (Result<URL, any Error>) -> Void
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        controller.completionWithItemsHandler = { _, completed, _, error in
            Task { @MainActor in
                if completed { completion(.success(url)) }
                else { completion(.failure(error ?? CancellationError())) }
            }
        }
        return controller
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
