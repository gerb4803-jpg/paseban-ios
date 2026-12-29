import SwiftUI
import PhotosUI
import Photos
import PDFKit
import ImageIO
import UniformTypeIdentifiers

enum ImportFailure: LocalizedError {
    case corrupt, tooLarge
    var errorDescription: String? {
        switch self {
        case .corrupt: String(localized:"Could not open the file. Choose a readable image or unlocked PDF.")
        case .tooLarge: String(localized:"Split the file first. A message can include up to 12 images, 20 MB of image data and 200,000 characters of PDF text.")
        }
    }
}

enum MediaReader {
    static func read(_ url: URL) throws -> Attachment {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard (try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0) <= 64_000_000 else { throw ImportFailure.tooLarge }
        if url.pathExtension.lowercased() == "pdf" {
            guard let pdf = PDFDocument(url:url), !pdf.isLocked, pdf.pageCount > 0 else { throw ImportFailure.corrupt }
            var item = Attachment(name:url.lastPathComponent)
            for index in 0..<pdf.pageCount {
                guard let page = pdf.page(at:index) else { throw ImportFailure.corrupt }
                if let text = page.string, !text.clean.isEmpty {
                    item.text += "\n" + text
                    guard item.text.count <= 200_000 else { throw ImportFailure.tooLarge }
                }
            }
            if item.text.clean.isEmpty {
                guard pdf.pageCount <= 12 else { throw ImportFailure.tooLarge }
                for i in 0..<pdf.pageCount {
                    let bytes: Data = try autoreleasepool {
                        guard let page = pdf.page(at:i) else { throw ImportFailure.corrupt }
                        let rect = page.bounds(for:.mediaBox)
                        let scale = 1600 / max(1,max(rect.width,rect.height))
                        let size = CGSize(width:rect.width*scale,height:rect.height*scale)
                        guard let data = page.thumbnail(of:size,for:.mediaBox).jpegData(compressionQuality:0.82) else {
                            throw ImportFailure.corrupt
                        }
                        return data
                    }
                    item.images.append(bytes)
                    try validate([item])
                }
            }
            return item
        }
        return try photo(Data(contentsOf:url, options:.mappedIfSafe), name:url.lastPathComponent)
    }

    static func photo(_ bytes:Data, name:String) throws -> Attachment {
        guard let source = CGImageSourceCreateWithData(bytes as CFData,nil) else { throw ImportFailure.corrupt }
        let opts: [CFString:Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true,
                                    kCGImageSourceThumbnailMaxPixelSize:2048,
                                    kCGImageSourceCreateThumbnailWithTransform:true]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source,0,opts as CFDictionary),
              let jpg = UIImage(cgImage:cg).jpegData(compressionQuality:0.84) else { throw ImportFailure.corrupt }
        return Attachment(name:name,images:[jpg])
    }

    static func validate(_ items:[Attachment]) throws {
        let images = items.flatMap(\.images)
        guard images.count <= 12, images.reduce(0, { $0 + $1.count }) <= 20_000_000,
              items.reduce(0, { $0 + $1.text.count }) <= 200_000 else { throw ImportFailure.tooLarge }
    }
}

struct AttachButton: View {
    @Bindable var chat: ChatSession
    @State private var showFiles = false
    @State private var showPhotos = false
    @State private var photo: PhotosPickerItem?
    @State private var loading = false

    var body: some View {
        Menu {
            Button("Photo library",systemImage:"photo") { showPhotos = true }
            Button("Image or PDF",systemImage:"folder") { showFiles = true }
        } label: {
            if loading { ProgressView().frame(width:40,height:40) }
            else { Image(systemName:"plus").frame(width:40,height:40) }
        }
        .disabled(loading || chat.pending != nil)
        .accessibilityLabel("Attach")
        .photosPicker(isPresented:$showPhotos, selection:$photo, matching:.images)
        .onChange(of:photo) {
            guard let photo else { return }
            load {
                guard let data = try await photo.loadTransferable(type:Data.self) else { throw ImportFailure.corrupt }
                return try await Task.detached(priority:.userInitiated) {
                    try MediaReader.photo(data,name:String(localized:"Photo"))
                }.value
            }
            self.photo = nil
        }
        .fileImporter(isPresented:$showFiles,allowedContentTypes:[.pdf,.image]) { result in
            guard case .success(let url) = result else { return }
            load { try await Task.detached(priority:.userInitiated) { try MediaReader.read(url) }.value }
        }
    }

    private func load(_ work: @escaping @MainActor () async throws -> Attachment) {
        let original = chat.conversation?.uuid
        loading = true
        Task {
            defer { loading = false }
            do {
                let item = try await work()
                guard original == chat.conversation?.uuid else { return }
                try MediaReader.validate(chat.attachments + [item])
                chat.attachments.append(item)
                chat.notice = ""
            } catch { chat.notice = (error as? ImportFailure ?? .corrupt).localizedDescription }
        }
    }
}

struct FileStrip: View {
    let items: [Attachment]
    var remove: ((UUID) -> Void)?
    var body: some View {
        ScrollView(.horizontal,showsIndicators:false) {
            HStack {
                ForEach(items) { item in
                    HStack {
                        if let data = item.images.first, let image = UIImage(data:data) {
                            Image(uiImage:image).resizable().scaledToFill().frame(width:40,height:40).clipped()
                                .clipShape(RoundedRectangle(cornerRadius:8))
                        } else { Image(systemName:"doc.text") }
                        VStack(alignment:.leading) {
                            Text(item.name).lineLimit(1).frame(maxWidth:145,alignment:.leading)
                            if !item.images.isEmpty { Text("\(item.images.count) images").foregroundStyle(.secondary) }
                        }
                        if let remove {
                            Button("Remove",systemImage:"xmark.circle.fill") { remove(item.id) }.labelStyle(.iconOnly)
                        }
                    }.font(.caption).padding(9).background(Color.quiet,in:RoundedRectangle(cornerRadius:14))
                }
            }
        }
    }
}

struct OutputImage: View {
    let bytes: Data?
    let url: URL?
    @State private var download: Data?
    @State private var status = ""
    @State private var working = false

    var body: some View {
        VStack(alignment:.leading,spacing:6) {
            if let raw = bytes ?? download, let image = UIImage(data:raw) {
                Image(uiImage:image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius:14))
                Button("Save to Photos",systemImage:"square.and.arrow.down") {
                    Task { await save(raw) }
                }.disabled(working)
            } else if let url {
                Button("Load image from \(url.host ?? "")") {
                    Task { await load(url) }
                }.disabled(working)
            } else { Text("Unable to display this image.") }
            if working { ProgressView() }
            if !status.isEmpty { Text(status).font(.caption) }
        }
    }

    private func load(_ url:URL) async {
        working = true
        defer { working = false }
        do {
            let (data,response) = try await Endpoint.session.bytes(from:url)
            defer { data.task.cancel() }
            try Endpoint.check(response)
            guard response.mimeType?.hasPrefix("image/") == true else { throw ClientError.invalidResponse }
            var raw = Data()
            for try await byte in data {
                guard raw.count < 32_000_000 else { throw ClientError.invalidResponse }
                raw.append(byte)
            }
            guard UIImage(data:raw) != nil else { throw ClientError.invalidResponse }
            download = raw
            status = ""
        } catch { status = String(localized:"Unable to display this image.") }
    }

    private func save(_ data:Data) async {
        working = true
        defer { working = false }
        let permission = await PHPhotoLibrary.requestAuthorization(for:.addOnly)
        guard permission == .authorized || permission == .limited else {
            status = String(localized:"Allow adding photos in iPhone Settings.")
            return
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetCreationRequest.forAsset().addResource(with:.photo,data:data,options:nil)
            }
            status = String(localized:"Saved to Photos")
        } catch { status = String(localized:"Could not save image.") }
    }
}
