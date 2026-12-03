import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    static let sulatBackup = UTType(exportedAs: "com.khenshi.sulat.backup", conformingTo: .package)
}
struct NativeDocumentTransfer: UIViewControllerRepresentable {
    enum Mode { case export(URL), openBackup }
    let mode: Mode
    let completion: @MainActor (Result<URL, any Error>) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(completion: completion) }
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker: UIDocumentPickerViewController
        switch mode {
        case .export(let url): picker = UIDocumentPickerViewController(forExporting: [url], asCopy: true)
        case .openBackup: picker = UIDocumentPickerViewController(forOpeningContentTypes: [.sulatBackup], asCopy: true)
        }
        picker.directoryURL = URL.documentsDirectory
        picker.allowsMultipleSelection = false; picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}
    @MainActor final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let completion: @MainActor (Result<URL, any Error>) -> Void
        private var finished = false
        private func finish(_ result: Result<URL, any Error>) { guard !finished else { return }; finished = true; completion(result) }
        init(completion: @escaping @MainActor (Result<URL, any Error>) -> Void) { self.completion = completion }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard urls.count == 1, let url = urls.first else { finish(.failure(CocoaError(.fileReadCorruptFile))); return }
            finish(.success(url))
        }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { finish(.failure(CancellationError())) }
    }
}
