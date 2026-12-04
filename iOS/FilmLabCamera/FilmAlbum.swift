// SPDX-License-Identifier: GPL-3.0-only
import Combine
import CoreImage
import FilmLabCore
import ImageIO
import Photos
import UIKit

struct PrintRecipe: Codable, Sendable {
    let stock: String
    let filmEV: Double
    let frameStock: String?
    let frameNumber: Int
    let format: FilmFormat
    var printEV: Double

    func lut(at ev: Double) throws -> CubeLUT {
        try PrintExposureLUT.resolve(ev: ev) { stop in
            try PrintLUTCache.load(stock: stock, ev: stop)
        }
    }
}

private enum PrintLUTCache {
    private final class Entry {
        let lut: CubeLUT
        init(_ lut: CubeLUT) { self.lut = lut }
    }
    private static let cache: NSCache<NSString, Entry> = {
        let cache = NSCache<NSString, Entry>()
        cache.countLimit = 30
        return cache
    }()
    static func load(stock: String, ev: Double) throws -> CubeLUT {
        let key = stock + (ev == 0 ? "" : String(format: "__print_%+.1f", ev))
        if let cached = cache.object(forKey: key as NSString) { return cached.lut }
        guard let url = Bundle.main.url(forResource: key, withExtension: "cube") else {
            throw CubeError.invalid("缺少印相预设")
        }
        let lut = try CubeLUT(text: String(contentsOf: url, encoding: .utf8))
        cache.setObject(Entry(lut), forKey: key as NSString)
        return lut
    }
}

enum CaptureSource: String, Codable, Sendable {
    case raw = "original.dng"
    case sample = "sample.tiff"

    func develop(_ data: Data, filmEV: Double, previewSize: CGFloat? = nil) -> CIImage? {
        switch self {
        case .raw:
            guard let filter = CIRAWFilter(imageData: data, identifierHint: "com.adobe.raw-image") else { return nil }
            filter.exposure = Float(filmEV)
            if let previewSize {
                let size = max(filter.nativeSize.width, filter.nativeSize.height)
                if size.isFinite, size > 0 { filter.scaleFactor = Float(min(1, previewSize / size)) }
            }
            return filter.outputImage
        case .sample:
            return CIImage(data: data, options: [.applyOrientationProperty: true])
        }
    }
}

struct LoadedRoll: Codable, Sendable, Equatable {
    var id = UUID()
    var date = Date()
    let stock: String?
    let format: FilmFormat
    var frame = 1
    var capturedFraming: FilmFraming? = nil
    var framing: FilmFraming { capturedFraming ?? .landscape }
}

struct FilmPhoto: Codable, Identifiable, Sendable {
    let id: UUID
    let date: Date
    var imageFile: String
    var recipe: PrintRecipe?
    var source: CaptureSource? = nil
    var roll: LoadedRoll? = nil
    var capturedFormat: FilmFormat? = nil
    var captureZoom: Double? = nil
    var capturedRebate: Bool? = nil
    var filmFormat: FilmFormat { capturedFormat ?? recipe?.format ?? .film135 }
    var framing: FilmFraming { roll?.framing ?? .landscape }
    var canReprint: Bool { source != nil && recipe != nil }
    var hasJPEG: Bool { imageFile.hasSuffix(".jpg") }
    var systemID: String?
    var systemImageFile: String?
    let autoSave: Bool

    func containsRebate(size: CGSize) -> Bool {
        if let recorded = capturedRebate ?? recipe.map({ $0.frameStock != nil }) {
            return recorded
        }
        let aperture = FilmStripLayout.geometry(for: filmFormat, framing: framing).aperture
        let ratio = aperture.width / aperture.height
        let gaugeFactor = min(1, ratio)
        let borderedRatio = (ratio + 0.05 * gaugeFactor) / (1 + (filmFormat == .film135 ? 0.4 : 0.16) * gaugeFactor)
        let imageRatio = size.width / size.height
        return abs(imageRatio - borderedRatio) < abs(imageRatio - ratio)
    }
}

struct PhotoShareFile: Identifiable, Sendable {
    var id: URL { url }
    let url: URL
    var temporaryFolder: URL? = nil
}

final class FilmAlbum: ObservableObject, @unchecked Sendable {
    @Published private(set) var photos: [FilmPhoto] = []
    @Published private(set) var syncMessage: String?
    private let files = FileManager.default
    private let root: URL
    private let sample: Bool
    private let disk = DispatchQueue(label: "filmlab.album.disk")
    private let system = DispatchQueue(label: "filmlab.album.photos")
    private var systemTail: Task<Void, Never>?
    private var started = false
    private let printPreview = PrintPreview()

    init(arguments: [String] = ProcessInfo.processInfo.arguments) {
        sample = arguments.contains("--sample")
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        if sample {
            let testID = arguments.firstIndex(of: "--album-id").flatMap { index in
                arguments.indices.contains(index + 1) ? UUID(uuidString: arguments[index + 1]) : nil
            } ?? UUID()
            root = support.appendingPathComponent("SampleAlbums/\(testID.uuidString)", isDirectory: true)
        } else {
            root = support.appendingPathComponent("FilmLab", isDirectory: true)
        }
    }

    // Keep sample albums independent, including their loaded roll.
    var loadedRoll: LoadedRoll? {
        get {
            guard let data = UserDefaults.standard.data(forKey: rollKey) else { return nil }
            return try? JSONDecoder().decode(LoadedRoll.self, from: data)
        }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: rollKey) }
    }
    private var rollKey: String { "loaded-roll." + root.lastPathComponent }

    func start() {
        disk.async {
            guard !self.started else { return }
            self.started = true
            if !self.sample { self.importLegacyCaptures() }
            self.refresh()
        }
        if !sample { retrySystemAlbum() }
    }

    func retrySystemAlbum() {
        guard !sample else { return }
        enqueueSystem {
            let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            guard status == .authorized else {
                self.report("在系统设置中允许完全访问照片，即可存入 FilmLab 相册。")
                return
            }
            self.report(nil)
            let pending = self.disk.sync { self.readAll().filter { $0.autoSave && $0.imageFile != $0.systemImageFile } }
            for photo in pending { await self.syncToPhotos(photo.id) }
        }
    }

    func imageURL(_ photo: FilmPhoto) -> URL {
        directory(photo.id).appendingPathComponent(photo.imageFile)
    }

    func prepareShare(_ id: UUID, includesRebate: Bool) async throws -> PhotoShareFile {
        try await withCheckedThrowingContinuation { continuation in
            disk.async {
                continuation.resume(with: Result {
                    let photo = try self.read(id)
                    let url = self.imageURL(photo)
                    guard photo.hasJPEG, let image = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) else {
                        throw CubeError.invalid("无法读取 JPEG 成片")
                    }
                    let size = image.extent.size
                    let hasRebate = photo.containsRebate(size: size)
                    guard hasRebate != includesRebate else { return PhotoShareFile(url: url) }

                    let output: CIImage
                    if includesRebate {
                        output = try ScanFrame.apply(to: image,
                            stock: photo.roll?.stock ?? photo.recipe?.frameStock ?? photo.recipe?.stock ?? "FILMLAB ORIGINAL",
                            number: photo.roll?.frame ?? photo.recipe?.frameNumber ?? 1, format: photo.filmFormat)
                    } else {
                        let aperture = ScanFrame.aperture(in: size, format: photo.filmFormat, framing: photo.framing)
                            ?? FilmStripLayout.aperture(in: size, format: photo.filmFormat, framing: photo.framing)
                        let cropped = image.cropped(to: aperture.offsetBy(dx: image.extent.minX, dy: image.extent.minY))
                        output = cropped.transformed(by: CGAffineTransform(translationX: -cropped.extent.minX, y: -cropped.extent.minY))
                    }

                    let context = CIContext(options: [.cacheIntermediates: false])
                    guard let jpeg = context.jpegRepresentation(of: output, colorSpace: ColorRenderer.sRGB,
                        options: [CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): 0.96]) else {
                        throw CubeError.invalid("无法生成分享成片")
                    }
                    let folder = self.files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
                    try self.files.createDirectory(at: folder, withIntermediateDirectories: true)
                    let copy = folder.appendingPathComponent(includesRebate ? "FilmLab-Scan.jpg" : "FilmLab-Photo.jpg")
                    do { try jpeg.write(to: copy, options: .atomic) }
                    catch { try? self.files.removeItem(at: folder); throw error }
                    return PhotoShareFile(url: copy, temporaryFolder: folder)
                })
            }
        }
    }

    func archive(_ image: Data?, original: Data, source: CaptureSource, recipe: PrintRecipe?, format: FilmFormat, hasRebate: Bool, roll: LoadedRoll, zoom: Double) throws {
        let photo = FilmPhoto(id: UUID(), date: .now, imageFile: image == nil ? source.rawValue : "capture.jpg", recipe: recipe, source: source, roll: roll, capturedFormat: format, captureZoom: zoom, capturedRebate: hasRebate,
                              systemID: nil, systemImageFile: nil, autoSave: !sample)
        try disk.sync {
            try writeNew(photo, image: image, original: original)
            refresh()
        }
        if !sample { enqueueSystem { await self.syncToPhotos(photo.id) } }
    }

    func previewExposure(_ id: UUID, ev: Double) async throws -> CGImage {
        let photo = try disk.sync { try read(id) }
        guard let source = photo.source else { throw CubeError.invalid("缺少原片") }
        let url = directory(id).appendingPathComponent(source.rawValue)
        return try await printPreview.render(photo: photo, original: url, ev: ev)
    }

    func adjustExposure(_ id: UUID, ev: Double) async throws {
        guard ev.isFinite, (-1...1).contains(ev) else { throw CubeError.invalid("曝光调整超出范围") }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            disk.async {
                do {
                    var photo = try self.read(id)
                    guard var recipe = photo.recipe, let source = photo.source else {
                        throw CubeError.invalid("需要 RAW 原片与内置胶片配方才能重新印相")
                    }
                    let data = try self.renderPrint(id: id, source: source, recipe: recipe, ev: ev,
                                                    zoom: photo.captureZoom ?? 1, framing: photo.framing)
                    recipe.printEV = ev
                    photo.recipe = recipe
                    let previous = self.imageURL(photo)
                    photo.imageFile = "print-\(UUID().uuidString).jpg"
                    let target = self.imageURL(photo)
                    try data.write(to: target, options: .atomic)
                    do { try self.writeMetadata(photo) }
                    catch { try? self.files.removeItem(at: target); throw error }
                    // Keep files already queued for a Photos transaction until that transaction completes.
                    if !photo.autoSave && previous.pathExtension == "jpg" { try? self.files.removeItem(at: previous) }
                    self.refresh()
                    if photo.autoSave { self.enqueueSystem { await self.syncToPhotos(id) } }
                    continuation.resume()
                } catch { continuation.resume(throwing: error) }
            }
        }
    }

    private func renderPrint(id: UUID, source: CaptureSource, recipe: PrintRecipe, ev: Double, zoom: Double, framing: FilmFraming) throws -> Data {
        let url = directory(id).appendingPathComponent(source.rawValue)
        let original = try Data(contentsOf: url)
        guard let image = source.develop(original, filmEV: recipe.filmEV) else {
            throw CubeError.invalid("无法读取 RAW 原片")
        }
        let lut = try recipe.lut(at: ev)
        return try ColorRenderer().jpeg(FilmGate.crop(image, format: recipe.format, zoom: zoom, framing: framing), lut: lut,
                                        exposureEV: source == .raw ? 0 : recipe.filmEV,
                                        frameStock: recipe.frameStock,
                                        frameNumber: recipe.frameNumber, format: recipe.format)
    }

    func delete(_ id: UUID) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            enqueueSystem {
                do {
                    let photo = try self.disk.sync { try self.read(id) }
                    if let identifier = photo.systemID {
                        guard PHPhotoLibrary.authorizationStatus(for: .readWrite) == .authorized else {
                            throw CubeError.invalid("需要照片访问权限才能同时删除系统相册中的成片")
                        }
                        let assets = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil)
                        if assets.count > 0 {
                            try await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.deleteAssets(assets) }
                        }
                    }
                    try self.disk.sync {
                        try self.files.removeItem(at: self.directory(id))
                        self.refresh()
                    }
                    continuation.resume()
                } catch { continuation.resume(throwing: error) }
            }
        }
    }

    private func enqueueSystem(_ operation: @escaping @Sendable () async -> Void) {
        system.async {
            let prior = self.systemTail
            self.systemTail = Task {
                await prior?.value
                await operation()
            }
        }
    }

    private func syncToPhotos(_ id: UUID) async {
        guard var photo = try? disk.sync(execute: { try read(id) }), photo.hasJPEG, photo.imageFile != photo.systemImageFile else { return }
        guard PHPhotoLibrary.authorizationStatus(for: .readWrite) == .authorized else {
            report("照片已保存在 App。允许照片访问后可同步到系统 FilmLab 相册。")
            return
        }
        do {
            let renderedFile = photo.imageFile
            let url = imageURL(photo)
            if let identifier = photo.systemID,
               let asset = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject {
                let options = PHContentEditingInputRequestOptions()
                options.isNetworkAccessAllowed = true
                let input = await withCheckedContinuation { continuation in
                    _ = asset.requestContentEditingInput(with: options) { input, _ in continuation.resume(returning: input) }
                }
                guard let input else { throw CubeError.invalid("无法打开系统相册里的原成片") }
                let output = PHContentEditingOutput(contentEditingInput: input)
                output.adjustmentData = PHAdjustmentData(formatIdentifier: "org.filmlab.print", formatVersion: "1",
                                                         data: try JSONEncoder().encode(photo.recipe))
                try Data(contentsOf: url).write(to: output.renderedContentURL, options: .atomic)
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest(for: asset).contentEditingOutput = output
                }
            } else {
                let options = PHFetchOptions()
                options.predicate = NSPredicate(format: "title == %@", "FilmLab")
                let album = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: options).firstObject
                var identifier: String?
                let date = photo.date
                try await PHPhotoLibrary.shared().performChanges {
                    let request = PHAssetCreationRequest.forAsset()
                    request.creationDate = date
                    request.addResource(with: .photo, fileURL: url, options: nil)
                    guard let placeholder = request.placeholderForCreatedAsset else { return }
                    let collection = album.flatMap { PHAssetCollectionChangeRequest(for: $0) }
                        ?? PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: "FilmLab")
                    collection.addAssets([placeholder] as NSArray)
                    identifier = placeholder.localIdentifier
                }
                guard let identifier else { throw CubeError.invalid("系统相册未返回成片标识") }
                photo.systemID = identifier
            }
            try disk.sync {
                var current = try read(id)
                current.systemID = photo.systemID
                current.systemImageFile = renderedFile
                try writeMetadata(current)
                // Preserve the current render and the file involved in this finished sync.
                if let urls = try? files.contentsOfDirectory(at: directory(id), includingPropertiesForKeys: nil) {
                    for old in urls where old.pathExtension == "jpg"
                        && !["original.jpg", "editing-base.jpg"].contains(old.lastPathComponent)
                        && old.lastPathComponent != current.imageFile && old.lastPathComponent != renderedFile {
                        try? files.removeItem(at: old)
                    }
                }
                refresh()
            }
            report(nil)
        } catch { report("系统 FilmLab 相册同步失败。\(error.localizedDescription)") }
    }

    private func report(_ message: String?) {
        DispatchQueue.main.async { self.syncMessage = message }
    }
    private func directory(_ id: UUID) -> URL {
        root.appendingPathComponent(id.uuidString, isDirectory: true)
    }
    private func read(_ id: UUID) throws -> FilmPhoto {
        let url = directory(id).appendingPathComponent("photo.json")
        return try JSONDecoder().decode(FilmPhoto.self, from: Data(contentsOf: url))
    }
    private func writeMetadata(_ photo: FilmPhoto) throws {
        try JSONEncoder().encode(photo).write(to: directory(photo.id).appendingPathComponent("photo.json"), options: .atomic)
    }
    private func writeNew(_ photo: FilmPhoto, image: Data?, original: Data?) throws {
        let folder = directory(photo.id)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            if let source = photo.source, let original {
                try original.write(to: folder.appendingPathComponent(source.rawValue), options: .atomic)
            }
            try image?.write(to: imageURL(photo), options: .atomic)
            try writeMetadata(photo)
        } catch { try? files.removeItem(at: folder); throw error }
    }
    private func readAll() -> [FilmPhoto] {
        let folders = (try? files.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        return folders.compactMap { folder in
            UUID(uuidString: folder.lastPathComponent).flatMap { try? read($0) }
        }.sorted { $0.date > $1.date }
    }
    private func refresh() {
        let loaded = readAll()
        DispatchQueue.main.async { self.photos = loaded }
    }
    private func importLegacyCaptures() {
        let legacy = files.temporaryDirectory.appendingPathComponent("Captures")
        let urls = (try? files.contentsOfDirectory(at: legacy, includingPropertiesForKeys: [.creationDateKey])) ?? []
        for url in urls where url.pathExtension.lowercased() == "jpg" && url.lastPathComponent.hasPrefix("FilmLab-") {
            guard let id = UUID(uuidString: String(url.deletingPathExtension().lastPathComponent.dropFirst(8))) else { continue }
            do {
                if (try? read(id)) == nil {
                    let date = (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .now
                    let photo = FilmPhoto(id: id, date: date, imageFile: "capture.jpg", recipe: nil,
                                          systemID: nil, systemImageFile: nil, autoSave: false)
                    try writeNew(photo, image: Data(contentsOf: url), original: nil)
                }
                try files.removeItem(at: url)
            } catch { continue }
        }
    }
}
