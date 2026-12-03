import Foundation

struct JournalAttachment: Codable, Identifiable, Equatable, Sendable {
    enum Kind: String, Codable, CaseIterable, Sendable { case photo, video, audio, document, drawing, link }
    var id = UUID()
    var kind: Kind
    var name: String
    var type: String
    var size: Int = 0
    var objectID: UUID?
    // This entire descriptor, including the content key, lives inside the encrypted entry.
    var key: Data?
    var version: Int = 1
    var url: URL?
    var thumbnail: AttachmentThumbnail?
    var deletedAt: Date?
    static let maximumBytes = 100 * 1024 * 1024
    static let maximumCount = 20
    func validate() throws {
        guard version == 1, !name.isEmpty, name.utf8.count <= 1024, !type.isEmpty, type.utf8.count <= 512,
              size >= 0, size <= Self.maximumBytes else { throw AttachmentStore.Failure.invalid }
        if let thumbnail { try thumbnail.descriptor.validate() }
        if kind == .link {
            guard let url, ["https", "http"].contains(url.scheme?.lowercased() ?? ""),
                  url.host?.isEmpty == false, url.user == nil, url.password == nil,
                  url.absoluteString.utf8.count <= 8192, objectID == nil, key == nil, thumbnail == nil else { throw AttachmentStore.Failure.invalid }
        } else {
            guard objectID != nil, key?.count == 32, url == nil else { throw AttachmentStore.Failure.invalid }
        }
    }
}

struct AttachmentThumbnail: Codable, Equatable, Sendable {
    let id: UUID
    let key: Data
    let size: Int
    var descriptor: JournalAttachment {
        var value = JournalAttachment(kind: .photo, name: "Thumbnail.jpg", type: "public.jpeg")
        value.objectID = id; value.key = key; value.size = size; return value
    }
}

extension JournalEntry {
    mutating func attach(_ value: JournalAttachment, replacing id: UUID? = nil) throws {
        try value.validate()
        var items = attachments
        guard !items.contains(where: { $0.id == value.id }) else { throw AttachmentStore.Failure.invalid }
        if let id {
            guard let index = items.firstIndex(where: { $0.id == id && $0.deletedAt == nil }) else { throw AttachmentStore.Failure.invalid }
            var prior = items[index]; prior.deletedAt = Date()
            items[index] = value; items.append(prior)
        } else {
            guard activeAttachments.count < JournalAttachment.maximumCount else { throw AttachmentStore.Failure.tooLarge }
            items.append(value)
        }
        attachments = items
    }
    mutating func removeAttachment(_ id: UUID) {
        guard let index = attachments.firstIndex(where: { $0.id == id }) else { return }
        attachments[index].deletedAt = Date()
    }
    mutating func moveAttachment(_ id: UUID, by offset: Int) {
        let active = activeAttachments
        guard let index = active.firstIndex(where: { $0.id == id }), active.indices.contains(index + offset),
              let source = attachments.firstIndex(where: { $0.id == id }),
              let target = attachments.firstIndex(where: { $0.id == active[index + offset].id }) else { return }
        attachments.swapAt(source, target)
    }
}
