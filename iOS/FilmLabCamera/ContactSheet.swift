// SPDX-License-Identifier: GPL-3.0-only
import FilmLabCore
import ImageIO
import SwiftUI

struct ContactSelection: Identifiable {
    let id = UUID()
    let photos: [FilmPhoto]
}

struct ContactPicker: View {
    let album: FilmAlbum
    let photos: [FilmPhoto]
    let finish: ([FilmPhoto]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selected = Set<UUID>()

    var body: some View {
        NavigationStack {
            List(Array(photos.enumerated()), id: \.element.id) { index, photo in
                Button {
                    if !selected.insert(photo.id).inserted { selected.remove(photo.id) }
                } label: {
                    HStack {
                        let shape = FilmStripLayout.geometry(for: photo.filmFormat, framing: photo.framing)
                        FilmStripCell(photo: photo, url: album.imageURL(photo), number: index + 1,
                                      scale: 96 / shape.cellWidth, thumbnailPixels: 240)
                        Text(String(format: "%02d", photo.roll?.frame ?? photo.recipe?.frameNumber ?? index + 1))
                            .monospacedDigit()
                        Spacer()
                        Image(systemName: selected.contains(photo.id) ? "checkmark.circle.fill" : "circle")
                    }.contentShape(Rectangle())
                }.foregroundStyle(.primary)
            }
            .navigationTitle("选择底片")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("下一步") { finish(photos.filter { selected.contains($0.id) }) }
                        .disabled(selected.isEmpty)
                }
            }
        }
    }
}

struct ContactShare: UIViewControllerRepresentable {
    let urls: [URL]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: urls, applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct ContactFiles: Identifiable, Sendable {
    let id = UUID()
    let urls: [URL]

    static func render(_ items: [(FilmPhoto, URL)], includesRebate: Bool) throws -> Self {
        guard let first = items.first?.0 else { throw CubeError.invalid("请选择底片") }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            var urls: [URL] = []
            for start in stride(from: 0, to: items.count, by: 24) {
                try autoreleasepool {
                    let page = Array(items[start..<min(start + 24, items.count)])
                    let data = try renderPage(page, first: first, offset: start, includesRebate: includesRebate)
                    let url = folder.appendingPathComponent(String(format: "FilmLab-Contact-%02d.jpg", urls.count + 1))
                    try data.write(to: url, options: .atomic)
                    urls.append(url)
                }
            }
            return Self(urls: urls)
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    private static func renderPage(_ items: [(FilmPhoto, URL)], first: FilmPhoto, offset: Int, includesRebate: Bool) throws -> Data {
        let columns = min(4, items.count)
        let rows = (items.count + columns - 1) / columns
        let geometry = FilmStripLayout.geometry(for: first.filmFormat, framing: first.framing)
        let scale = 480 / (includesRebate ? geometry.cellWidth : geometry.aperture.width)
        let stripHeight = ceil((includesRebate ? geometry.height : geometry.aperture.height) * scale)
        let gutter: CGFloat = includesRebate ? 0 : 16
        let size = CGSize(width: CGFloat(columns) * 480 + CGFloat(columns - 1) * gutter + 112,
                          height: 144 + CGFloat(rows) * (stripHeight + 32))
        let paper = UIColor(red: 0.90, green: 0.90, blue: 0.86, alpha: 1)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        var failed = false
        let data = UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.94) { renderer in
            let ctx = renderer.cgContext
            ctx.setFillColor(paper.cgColor)
            ctx.fill(CGRect(origin: .zero, size: size))
            let stock = first.roll?.stock ?? first.recipe?.stock ?? "FilmLab"
            let date = (first.roll?.date ?? first.date).formatted(date: .numeric, time: .omitted)
            let title = "\(stock)  ·  \(first.filmFormat.label(for: first.framing))  ·  \(date)"
            (title as NSString).draw(at: CGPoint(x: 56, y: 44), withAttributes: [
                .font: UIFont.monospacedSystemFont(ofSize: 19, weight: .medium), .foregroundColor: UIColor.black
            ])
            for (index, item) in items.enumerated() {
                autoreleasepool {
                    let (photo, url) = item
                    guard photo.hasJPEG, let src = CGImageSourceCreateWithURL(url as CFURL, nil),
                          let thumb = CGImageSourceCreateThumbnailAtIndex(src, 0, [
                            kCGImageSourceCreateThumbnailFromImageAlways: true,
                            kCGImageSourceCreateThumbnailWithTransform: true,
                            kCGImageSourceThumbnailMaxPixelSize: 900
                          ] as CFDictionary) else { failed = true; return }
                    let x = CGFloat(index % columns) * (480 + gutter) + 56
                    let y = CGFloat(index / columns) * (stripHeight + 32) + 104
                    if includesRebate {
                        ctx.setFillColor(UIColor(white: 0.04, alpha: 1).cgColor)
                        ctx.fill(CGRect(x: x, y: y, width: 480, height: stripHeight))
                    }
                    let aperture = CGSize(width: geometry.aperture.width * scale, height: geometry.aperture.height * scale)
                    UIImage(cgImage: FilmStripCell.apertureImage(thumb, photo: photo)).draw(in: CGRect(
                        x: x + (480 - aperture.width) / 2, y: y + (stripHeight - aperture.height) / 2,
                        width: aperture.width, height: aperture.height))
                    guard includesRebate else { return }
                    if first.filmFormat == .film135 {
                        ctx.setFillColor(paper.cgColor)
                        for hole in FilmStripLayout.perforations(in: CGSize(width: 480, height: stripHeight), pixelsPerMillimeter: 4 * scale) {
                            ctx.addPath(UIBezierPath(roundedRect: hole.offsetBy(dx: x, dy: y), cornerRadius: 2).cgPath)
                            ctx.fillPath()
                        }
                    }
                    let ink: [NSAttributedString.Key: Any] = [
                        .font: UIFont.monospacedSystemFont(ofSize: 12, weight: .semibold),
                        .foregroundColor: UIColor(red: 0.88, green: 0.66, blue: 0.34, alpha: 1)
                    ]
                    let labelY = (first.filmFormat == .film135 ? 18 : 5.5) * scale - 7
                    (stock.uppercased() as NSString).draw(at: CGPoint(x: x + 12, y: y + labelY), withAttributes: ink)
                    let number = photo.roll?.frame ?? photo.recipe?.frameNumber ?? offset + index + 1
                    (String(format: "%02d ▸", number) as NSString).draw(at: CGPoint(x: x + 414, y: y + stripHeight - labelY - 14), withAttributes: ink)
                }
            }
        }
        guard !failed else { throw CubeError.invalid("部分底片缺少成片，请重新印相或选择其他帧。") }
        return data
    }
}
