// SPDX-License-Identifier: GPL-3.0-only
import ImageIO
import SwiftUI
import FilmLabCore

struct AlbumButton: View {
    @ObservedObject var album: FilmAlbum
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "film").font(.title2)
                .frame(width: FilmLabDesign.Control.modeDiameter, height: FilmLabDesign.Control.modeDiameter)
        }
        .tint(FilmLabDesign.Palette.cameraText)
        .accessibilityLabel("观片台")
        .accessibilityValue("\(album.photos.count) 张")
    }
}

private enum RollKey: Hashable {
    case roll(UUID)
    case legacy(FilmFormat)
}

private extension FilmPhoto {
    var rollKey: RollKey { roll.map { .roll($0.id) } ?? .legacy(filmFormat) }
}

private struct TableStrip: Identifiable {
    let id: RollKey
    let format: FilmFormat
    let framing: FilmFraming
    let indices: [Int]
    var geometry: FilmStripLayout.Geometry { FilmStripLayout.geometry(for: format, framing: framing) }

    static func make(_ photos: [FilmPhoto]) -> [Self] {
        Dictionary(grouping: photos.indices, by: { photos[$0].rollKey }).map { key, indices in
            Self(id: key, format: photos[indices[0]].filmFormat,
                 framing: photos[indices[0]].framing, indices: indices)
        }.sorted { ($0.indices.last ?? -1) > ($1.indices.last ?? -1) }
    }
}

private struct TableLayout {
    struct Row: Identifiable {
        let strip: TableStrip
        let indices: ArraySlice<Int>
        let gap: CGFloat
        let top: CGFloat
        let scale: CGFloat
        var id: Int { indices[indices.startIndex] }
        var startsRoll: Bool { indices.endIndex == strip.indices.endIndex }
    }

    static let margin = FilmLabDesign.Spacing.screenInset
    static let endPadding = FilmLabDesign.Spacing.inline
    let size: CGSize
    let rows: [Row]

    init(strips: [TableStrip], viewport: CGSize, overviewZoom: CGFloat?) {
        var top: CGFloat = 72
        var rows: [Row] = []
        let canvasWidth = viewport.width / (overviewZoom ?? 1)
        let stripWidth = max(1, canvasWidth - 2 * (Self.margin + Self.endPadding))
        for strip in strips {
            let geometry = strip.geometry
            let scale: CGFloat
            let rowCapacity: Int
            if overviewZoom != nil {
                scale = min(1, stripWidth / (geometry.cellWidth * CGFloat(strip.indices.count)))
                rowCapacity = strip.indices.count
            } else {
                scale = strip.format == .film135 ? 1 : min(1, stripWidth / (2 * geometry.cellWidth))
                rowCapacity = max(1, Int(floor(stripWidth / (geometry.cellWidth * scale) + 0.0001)))
            }
            for end in stride(from: strip.indices.count, to: 0, by: -rowCapacity) {
                let start = max(0, end - rowCapacity)
                let gap: CGFloat = rows.isEmpty ? 0 : (end == strip.indices.count ? FilmLabDesign.Spacing.rollGap : FilmLabDesign.Spacing.group)
                top += gap
                rows.append(Row(strip: strip, indices: strip.indices[start..<end],
                                gap: gap, top: top, scale: scale))
                top += geometry.height * scale
            }
        }
        self.rows = rows
        size = CGSize(width: canvasWidth, height: max(viewport.height, top + 108))
    }
}

struct AlbumLightTable: View {
    @ObservedObject var album: FilmAlbum
    let returnButtonFrame: CGRect
    let close: () -> Void
    @State private var selectedID: UUID?
    @State private var sourceFrames: [UUID: CGRect] = [:]
    @State private var sourceRect: CGRect?
    @State private var shareFiles: ContactFiles?
    @State private var exportFolder: URL?
    @State private var picking: ContactSelection?
    @State private var contactPhotos: [FilmPhoto] = []
    @State private var showingContactOptions = false
    @State private var exportError: String?
    @State private var exporting = false
    @State private var showingSyncStatus = false
    @StateObject private var tableViewport = FilmTableViewport()

    private var orderedPhotos: [FilmPhoto] {
        album.photos.sorted {
            if $0.date == $1.date { return $0.id.uuidString < $1.id.uuidString }
            return $0.date < $1.date
        }
    }

    var body: some View {
        GeometryReader { viewport in
            if album.photos.isEmpty {
                ContentUnavailableView("还没有胶片", systemImage: "film",
                                       description: Text("拍下的成片会出现在观片台。"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .foregroundStyle(FilmLabDesign.Palette.tableSecondary)
            } else {
                let photos = orderedPhotos
                let layout = TableLayout(strips: TableStrip.make(photos), viewport: viewport.size,
                                         overviewZoom: tableViewport.overviewZoom)
                ZoomableFilmTable(size: layout.size, viewport: tableViewport) {
                    FilmTableCanvas(photos: photos, layout: layout, viewport: tableViewport, open: { photo in
                        if let frame = sourceFrames[photo.id], let rect = tableViewport.rectInViewport(frame) {
                            let origin = viewport.frame(in: .named("film-table-stage")).origin
                            sourceRect = rect.offsetBy(dx: origin.x, dy: origin.y)
                        } else { sourceRect = nil }
                        selectedID = photo.id
                    }, albumURL: { album.imageURL($0) }, share: { photos, choose in
                        if choose { picking = ContactSelection(photos: photos) }
                        else { chooseContactStyle(photos) }
                    })
                    .onPreferenceChange(FilmFrameLocations.self) {
                        if sourceFrames != $0 { sourceFrames = $0 }
                    }
                    .environment(\.colorScheme, .light)
                }
            }
        }
        .allowsHitTesting(selectedID == nil)
        .accessibilityHidden(selectedID != nil)
        .background(FilmLabDesign.Palette.lightTable.ignoresSafeArea())
        .overlay(alignment: .topLeading) {
            if selectedID == nil {
                GeometryReader { surface in
                    let origin = surface.frame(in: .named("camera-stage")).origin
                    let radius = FilmLabDesign.Control.modeDiameter / 2
                    Button(action: close) {
                        Image(systemName: "camera").font(.title2)
                            .frame(width: FilmLabDesign.Control.modeDiameter, height: FilmLabDesign.Control.modeDiameter)
                            .foregroundStyle(FilmLabDesign.Palette.tableText)
                            .background(FilmLabDesign.Palette.tableControl, in: Circle())
                    }
                    .accessibilityLabel("继续拍摄")
                    .position(x: min(max(radius, returnButtonFrame.midX - origin.x), surface.size.width - radius),
                              y: min(max(radius, returnButtonFrame.midY - origin.y), surface.size.height - radius))
                }
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if selectedID == nil && album.syncMessage != nil {
                Button { showingSyncStatus = true } label: {
                    Image(systemName: "exclamationmark.icloud")
                        .padding(12).background(.thinMaterial, in: Circle())
                }
                .accessibilityLabel("相册同步状态")
                .padding(12)
            }
        }
        .alert("相册同步", isPresented: $showingSyncStatus) {
            Button("重试") { album.retrySystemAlbum() }
            Button("关闭", role: .cancel) {}
        } message: { Text(album.syncMessage ?? "") }
        .environment(\.colorScheme, .light)
        .toolbar(.hidden, for: .navigationBar)
        .overlay {
            if let selectedID {
                FilmLoupe(album: album, initialID: selectedID, sourceRect: sourceRect) {
                    self.selectedID = nil
                }
            }
        }
        .overlay { if exporting { ProgressView().padding().background(.regularMaterial, in: Capsule()) } }
        .sheet(item: $picking, onDismiss: {
            if let queued = selectedForExport { selectedForExport = nil; chooseContactStyle(queued) }
        }) { selection in
            ContactPicker(album: album, photos: selection.photos) { selected in
                selectedForExport = selected
                picking = nil
            }
        }
        .sheet(item: $shareFiles, onDismiss: {
            if let exportFolder { try? FileManager.default.removeItem(at: exportFolder) }
            exportFolder = nil
        }) { files in ContactShare(urls: files.urls) }
        .confirmationDialog("分享接触印样", isPresented: $showingContactOptions, titleVisibility: .visible) {
            Button("保留片边") { export(contactPhotos, includesRebate: true) }
            Button("仅画面") { export(contactPhotos, includesRebate: false) }
        }
        .alert("接触印样", isPresented: Binding(get: { exportError != nil }, set: { if !$0 { exportError = nil } })) {
            Button("关闭") { exportError = nil }
        } message: { Text(exportError ?? "") }
        .coordinateSpace(name: "film-table-stage")
    }
    @State private var selectedForExport: [FilmPhoto]?
    private func chooseContactStyle(_ photos: [FilmPhoto]) {
        contactPhotos = photos
        showingContactOptions = true
    }
    private func export(_ photos: [FilmPhoto], includesRebate: Bool) {
        guard !exporting, !photos.isEmpty else { return }
        exporting = true
        let items = photos.map { ($0, album.imageURL($0)) }
        Task {
            defer { exporting = false }
            do {
                let files = try await Task.detached(priority: .userInitiated) {
                    try ContactFiles.render(items, includesRebate: includesRebate)
                }.value
                exportFolder = files.urls.first?.deletingLastPathComponent()
                shareFiles = files
            } catch { exportError = error.localizedDescription }
        }
    }
}

private struct FilmTableCanvas: View {
    let photos: [FilmPhoto]
    let layout: TableLayout
    @ObservedObject var viewport: FilmTableViewport
    let open: (FilmPhoto) -> Void
    let albumURL: (FilmPhoto) -> URL
    let share: ([FilmPhoto], Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(layout.rows) { row in
                let strip = row.strip
                let geometry = strip.geometry
                HStack(spacing: 0) {
                    ForEach(Array(row.indices.enumerated()), id: \.element) { column, index in
                        let photo = photos[index]
                        let frame = CGRect(x: TableLayout.margin + TableLayout.endPadding + CGFloat(column) * geometry.cellWidth * row.scale, y: row.top,
                                           width: geometry.cellWidth * row.scale, height: geometry.height * row.scale)
                        let visible = viewport.visibleRect.insetBy(dx: -200, dy: -200).intersects(frame)
                        Button { open(photo) } label: {
                            FilmStripCell(photo: photo, url: albumURL(photo), number: index + 1,
                                          scale: row.scale, loadsThumbnail: visible,
                                          thumbnailPixels: viewport.zoomScale > 1.4 ? 1600 : 640)
                                .background {
                                    GeometryReader { frame in
                                        Color.clear.preference(key: FilmFrameLocations.self,
                                            value: [photo.id: frame.frame(in: .named("film-canvas"))])
                                    }
                                }
                        }
                        .contextMenu {
                            Button("分享接触印样", systemImage: "square.and.arrow.up") { share(strip.indices.map { photos[$0] }, false) }
                            Button("选帧制作印样", systemImage: "checkmark.circle") { share(strip.indices.map { photos[$0] }, true) }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("胶片")
                        .accessibilityValue("\(strip.format.rawValue):\(photo.id.uuidString)")
                        .accessibilityIdentifier("film-photo")
                    }
                }
                .padding(.horizontal, TableLayout.endPadding)
                .frame(height: geometry.height * row.scale)
                .background(FilmLabDesign.Palette.filmBase)
                .shadow(color: .black.opacity(0.16), radius: 3, x: 0, y: 2)
                .overlay(alignment: .topLeading) {
                    if row.startsRoll, let roll = photos[strip.indices[0]].roll {
                        Text("\(roll.stock ?? "原片")  ·  \(roll.date.formatted(date: .abbreviated, time: .omitted))")
                            .font(.caption2.monospaced()).foregroundStyle(.black.opacity(0.65))
                            .fixedSize().offset(y: -20)
                    }
                }
                .padding(.top, row.gap)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, TableLayout.margin).padding(.top, 72)
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        .coordinateSpace(name: "film-canvas")
    }
}

private struct FilmFrameLocations: PreferenceKey {
    static let defaultValue: [UUID: CGRect] = [:]
    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

struct FilmStripCell: View {
    let photo: FilmPhoto
    let url: URL
    let number: Int
    var scale: CGFloat = 1
    var preview: CGImage? = nil
    var imageLabel: String? = nil
    var loadsThumbnail = true
    var thumbnailPixels = 640
    @State private var image: UIImage?

    var body: some View {
        let geometry = FilmStripLayout.geometry(for: photo.filmFormat, framing: photo.framing)
        ZStack {
            FilmLabDesign.Palette.filmBase
            if let displayed = preview.map({ UIImage(cgImage: Self.apertureImage($0, photo: photo)) }) ?? image {
                Image(uiImage: displayed).resizable().scaledToFill()
                    .frame(width: geometry.aperture.width, height: geometry.aperture.height)
                    .clipped()
                    .accessibilityLabel(imageLabel ?? "胶片画面")
                    .accessibilityValue(photo.id.uuidString)
                    .accessibilityHidden(imageLabel == nil)
            }
            Canvas { context, size in
                if photo.filmFormat == .film135 {
                    for hole in FilmStripLayout.perforations(in: size, pixelsPerMillimeter: 4) {
                        context.fill(Path(roundedRect: hole, cornerRadius: 1), with: .color(FilmLabDesign.Palette.lightTable))
                    }
                }
                let labelY: CGFloat = photo.filmFormat == .film135 ? 18 : 5.5
                let ink = FilmLabDesign.Palette.rebateInk
                let stock = (photo.roll?.stock ?? photo.recipe?.stock ?? "FILMLAB").uppercased()
                context.draw(Text(stock).font(.system(size: 5, weight: .semibold, design: .monospaced)).foregroundColor(ink),
                             at: CGPoint(x: 5, y: labelY), anchor: .leading)
                context.draw(Text(String(format: "%02d  ▸", photo.roll?.frame ?? photo.recipe?.frameNumber ?? number))
                    .font(.system(size: 5, weight: .semibold, design: .monospaced)).foregroundColor(ink),
                             at: CGPoint(x: size.width - 5, y: size.height - labelY), anchor: .trailing)
            }
            .accessibilityHidden(true)
        }
        .frame(width: geometry.cellWidth, height: geometry.height)
        .scaleEffect(scale)
        .frame(width: geometry.cellWidth * scale, height: geometry.height * scale)
        .contentShape(Rectangle())
        .task(id: "\(url.path):\(imageLabel == "胶片成片"):\(loadsThumbnail):\(thumbnailPixels)") {
            guard loadsThumbnail else { image = nil; return }
            let photo = photo
            let pixels = imageLabel == "胶片成片" ? 1600 : thumbnailPixels
            let thumbnail = await Task.detached(priority: .utility) { () -> CGImage? in
                guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                      let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                        kCGImageSourceCreateThumbnailFromImageAlways: true,
                        kCGImageSourceCreateThumbnailWithTransform: true,
                        kCGImageSourceThumbnailMaxPixelSize: pixels
                      ] as CFDictionary) else { return nil }
                return Self.apertureImage(image, photo: photo)
            }.value
            if !Task.isCancelled, let thumbnail { image = UIImage(cgImage: thumbnail) }
        }
    }
    nonisolated static func apertureImage(_ image: CGImage, photo: FilmPhoto) -> CGImage {
        let format = photo.filmFormat
        let size = CGSize(width: image.width, height: image.height)
        guard photo.containsRebate(size: size) else { return image }
        let aperture = ScanFrame.aperture(in: size, format: format, framing: photo.framing)
            ?? FilmStripLayout.aperture(in: size, format: format, framing: photo.framing)
        return image.cropping(to: aperture.integral) ?? image
    }
}

private struct FilmLoupe: View {
    @ObservedObject var album: FilmAlbum
    let initialID: UUID
    let sourceRect: CGRect?
    let close: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var focusedID: UUID?
    @State private var expanded = false
    @State private var closing = false
    @State private var busy = false
    @State private var liveImage: CGImage?

    init(album: FilmAlbum, initialID: UUID, sourceRect: CGRect?, close: @escaping () -> Void) {
        self.album = album
        self.initialID = initialID
        self.sourceRect = sourceRect
        self.close = close
        _focusedID = State(initialValue: initialID)
    }

    private var strip: [FilmPhoto] {
        guard let key = album.photos.first(where: { $0.id == initialID })?.rollKey
                ?? album.photos.first(where: { $0.id == focusedID })?.rollKey else { return [] }
        return album.photos.filter { $0.rollKey == key }.sorted {
            if $0.date == $1.date { return $0.id.uuidString < $1.id.uuidString }
            return $0.date < $1.date
        }
    }

    var body: some View {
        let photos = strip
        let index = photos.firstIndex(where: { $0.id == focusedID }) ?? 0
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button(action: dismissLoupe) {
                    Image(systemName: "xmark").font(.system(size: 17, weight: .medium))
                        .padding(15).background(.thinMaterial, in: Circle())
                }
                .accessibilityLabel("返回观片台").disabled(busy || closing)
            }
            .padding(12).opacity(expanded ? 1 : 0)
            if photos.indices.contains(index) {
                let focused = photos[index]
                GeometryReader { stage in
                    let geometry = FilmStripLayout.geometry(for: focused.filmFormat, framing: focused.framing)
                    let cellWidth = max(80, min(stage.size.width * 0.76, stage.size.width - 88,
                        max(80, stage.size.height - 32) * geometry.cellWidth / geometry.height))
                    let scale = cellWidth / geometry.cellWidth
                    let height = geometry.height * scale
                    let bounds = stage.frame(in: .named("film-table-stage"))
                    let openingScale = reduceMotion ? 1 : (sourceRect?.width ?? cellWidth) / cellWidth
                    let offset = CGSize(width: (sourceRect?.midX ?? bounds.midX) - bounds.midX,
                                        height: (sourceRect?.midY ?? bounds.midY) - bounds.midY)
                    let travelsToSource = !reduceMotion && focusedID == initialID
                    ZStack {
                        FilmLabDesign.Palette.filmBase
                        ForEach(Array(max(0, index - 1)...min(photos.count - 1, index + 1)), id: \.self) { neighbor in
                            let photo = photos[neighbor]
                            FilmStripCell(photo: photo, url: album.imageURL(photo), number: neighbor + 1,
                                          scale: scale, preview: neighbor == index ? liveImage : nil,
                                          imageLabel: neighbor == index ? "胶片成片" : nil)
                                .id(photo.id)
                                .offset(x: CGFloat(neighbor - index) * cellWidth)
                        }
                    }
                    .frame(width: stage.size.width, height: height)
                    .clipped()
                    .overlay {
                        RoundedRectangle(cornerRadius: FilmLabDesign.Control.loupeRadius)
                            .stroke(FilmLabDesign.Palette.loupeRim, lineWidth: 6)
                            .shadow(color: .black.opacity(0.3), radius: 12, x: 0, y: 8)
                            .overlay {
                                RoundedRectangle(cornerRadius: FilmLabDesign.Control.loupeRadius)
                                    .inset(by: 3).stroke(.white.opacity(0.65), lineWidth: 1)
                            }
                            .frame(width: cellWidth + 10, height: height + 10)
                            .opacity(expanded ? 1 : 0)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                    .overlay {
                        HStack(spacing: 0) {
                            if index > 0 { frameButton(photo: photos[index - 1], previous: true) }
                            else { Color.clear.allowsHitTesting(false) }
                            Color.clear.frame(width: cellWidth).allowsHitTesting(false)
                            if index + 1 < photos.count { frameButton(photo: photos[index + 1], previous: false) }
                            else { Color.clear.allowsHitTesting(false) }
                        }
                        .disabled(busy || !expanded || closing)
                        .opacity(expanded ? 1 : 0)
                    }
                    .scaleEffect(expanded || !travelsToSource ? 1 : openingScale)
                    .offset(x: expanded || !travelsToSource ? 0 : offset.width,
                            y: expanded || !travelsToSource ? 0 : offset.height)
                    .opacity(expanded || travelsToSource ? 1 : 0)
                    .frame(maxHeight: .infinity)
                    .task {
                        await Task.yield()
                        withAnimation(reduceMotion ? FilmLabDesign.Motion.control : FilmLabDesign.Motion.loupeEnter) {
                            expanded = true
                        }
                    }
                }
                PhotoPrintControls(album: album, photo: focused, onPreview: { image in
                    guard focusedID == focused.id else { return }
                    liveImage = image
                }, onBusy: { busy = $0 }, onDeleted: {
                    let next = photos.indices.contains(index + 1) ? photos[index + 1].id
                        : (index > 0 ? photos[index - 1].id : nil)
                    if let next { focus(next) } else { dismissLoupe() }
                })
                .id(focused.id)
                .padding(16)
                .frame(minHeight: 180, alignment: .bottom)
                .opacity(expanded ? 1 : 0)
            }
        }
        .background(FilmLabDesign.Palette.lightTable.opacity(expanded ? 1 : 0).ignoresSafeArea())
        .contentShape(Rectangle())
        .environment(\.colorScheme, .light)
        .tint(FilmLabDesign.Palette.tableAccent)
        .statusBarHidden()
    }

    private func focus(_ id: UUID) {
        liveImage = nil
        focusedID = id
    }

    private func frameButton(photo: FilmPhoto, previous: Bool) -> some View {
        Button { focus(photo.id) } label: {
            Image(systemName: previous ? "chevron.left" : "chevron.right")
                .font(.system(size: 14, weight: .semibold))
                .frame(width: 32, height: 32)
                .foregroundStyle(FilmLabDesign.Palette.tableText)
                .background(FilmLabDesign.Palette.tableControl, in: Circle())
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(previous ? "上一张胶片" : "下一张胶片")
    }

    private func dismissLoupe() {
        guard !closing else { return }
        closing = true
        // After advancing the film, fade the lifted loupe rather than shrinking into another frame's slot.
        let animation: Animation = reduceMotion || focusedID != initialID
            ? FilmLabDesign.Motion.fade : FilmLabDesign.Motion.loupeExit
        withAnimation(animation, completionCriteria: .removed) { expanded = false } completion: { close() }
    }
}

private struct PhotoPrintControls: View {
    @ObservedObject var album: FilmAlbum
    let photo: FilmPhoto
    let onPreview: (CGImage) -> Void
    let onBusy: (Bool) -> Void
    let onDeleted: () -> Void
    @State private var printEV: Double
    @State private var previewEV: Double?
    @State private var busy = false
    @State private var choosingShareStyle = false
    @State private var shareFile: PhotoShareFile?
    @State private var shareFolder: URL?
    @State private var confirmDelete = false
    @State private var error: String?

    init(album: FilmAlbum, photo: FilmPhoto, onPreview: @escaping (CGImage) -> Void,
         onBusy: @escaping (Bool) -> Void, onDeleted: @escaping () -> Void) {
        self.album = album
        self.photo = photo
        self.onPreview = onPreview
        self.onBusy = onBusy
        self.onDeleted = onDeleted
        _printEV = State(initialValue: photo.recipe?.printEV ?? 0)
    }

    var body: some View {
        let appliedEV = photo.recipe?.printEV ?? 0
        VStack(spacing: 12) {
            if photo.source == .raw {
                Text(photo.hasJPEG ? "RAW 原片已保存" : "RAW 已保存，JPEG 尚未生成")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if photo.canReprint {
                Text("印相 \(appliedEV, specifier: "%+.1f") EV").font(FilmLabDesign.Typography.readout)
                if let previewEV, previewEV == printEV {
                    Text("印相预览 \(previewEV, specifier: "%+.1f") EV")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("印相预览 \(previewEV ?? appliedEV, specifier: "%+.1f") EV")
                        .font(.caption).foregroundStyle(.secondary)
                }
                HStack {
                    Slider(value: $printEV, in: -1...1).accessibilityLabel("重新印相")
                        .accessibilityValue(String(format: "%+.2f EV", printEV))
                    Text("\(printEV, specifier: "%+.1f")").monospacedDigit()
                    Button("应用印相") {
                        perform { try await album.adjustExposure(photo.id, ev: printEV) }
                    }.disabled(photo.hasJPEG && printEV == appliedEV)
                }
            } else if photo.source == nil {
                Text("此照片只保留了 JPEG 成片。").font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Button("分享成片", systemImage: "square.and.arrow.up") { choosingShareStyle = true }
                    .disabled(!photo.hasJPEG || printEV != appliedEV)
                Spacer()
                Button("删除照片", systemImage: "trash", role: .destructive) { confirmDelete = true }
            }
        }
        .disabled(busy)
        .task(id: printEV) {
            guard photo.canReprint else { return }
            let requestedEV = printEV
            do {
                try await Task.sleep(for: .milliseconds(8))
                let image = try await album.previewExposure(photo.id, ev: requestedEV)
                try Task.checkCancellation()
                onPreview(image)
                previewEV = requestedEV
            } catch is CancellationError {
                // A newer slider value or another film frame owns the preview.
            } catch { self.error = error.localizedDescription }
        }
        .confirmationDialog("分享成片", isPresented: $choosingShareStyle, titleVisibility: .visible) {
            Button("保留片边") { share(includesRebate: true) }
            Button("仅画面") { share(includesRebate: false) }
        }
        .sheet(item: $shareFile, onDismiss: {
            if let shareFolder { try? FileManager.default.removeItem(at: shareFolder) }
            shareFolder = nil
        }) { file in ContactShare(urls: [file.url]) }
        .alert("删除这张胶片？", isPresented: $confirmDelete) {
            Button("删除", role: .destructive) {
                perform { try await album.delete(photo.id); onDeleted() }
            }
            Button("取消", role: .cancel) {}
        } message: { Text("会移除观片台成片，以及已同步的系统 FilmLab 相册照片。") }
        .alert("FilmLab", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("好") { error = nil }
        } message: { Text(error ?? "") }
    }

    private func share(includesRebate: Bool) {
        perform {
            let file = try await album.prepareShare(photo.id, includesRebate: includesRebate)
            shareFolder = file.temporaryFolder
            shareFile = file
        }
    }

    private func perform(_ action: @escaping () async throws -> Void) {
        busy = true
        onBusy(true)
        Task { @MainActor in
            defer { busy = false; onBusy(false) }
            do { try await action() }
            catch { self.error = error.localizedDescription }
        }
    }
}
