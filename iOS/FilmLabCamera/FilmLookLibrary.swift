// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import FilmLabCore

struct FilmLook: Identifiable {
    let id = UUID()
    let name: String
    let cube: CubeLUT

    var supportsPrintExposure: Bool {
        Bundle.main.url(forResource: name + "__print_+0.5", withExtension: "cube") != nil
    }
}

enum FilmLookLibrary {
    private static let preferredOrder = ["Portra 400", "Pro 400H", "Gold 200", "Ektar 100", "C200", "Vision3 500T"]

    static func load() -> [FilmLook] {
        var urls = Bundle.main.urls(forResourcesWithExtension: "cube", subdirectory: nil) ?? []
        if let directory = try? importDirectory(),
           let imported = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
            urls += imported.filter { $0.pathExtension == "cube" }
        }

        return urls
            .filter { !$0.lastPathComponent.contains("__print_") }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .compactMap { url in
                guard let text = try? String(contentsOf: url, encoding: .utf8),
                      let cube = try? CubeLUT(text: text) else { return nil }
                return FilmLook(name: url.deletingPathExtension().lastPathComponent, cube: cube)
            }
            .sorted { lhs, rhs in
                (preferredOrder.firstIndex(of: lhs.name) ?? Int.max) < (preferredOrder.firstIndex(of: rhs.name) ?? Int.max)
            }
    }

    static func importLook(from url: URL) throws -> FilmLook {
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }

        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        guard data.count < 12_000_000, let text = String(data: data, encoding: .utf8) else {
            throw CubeError.invalid("请选择小于 12 MB 的文本 .cube 文件")
        }
        let cube = try CubeLUT(text: text)
        let name = url.deletingPathExtension().lastPathComponent + "-" + UUID().uuidString.prefix(6)
        let destination = try importDirectory().appendingPathComponent(name + ".cube")
        try data.write(to: destination, options: .atomic)
        return FilmLook(name: name, cube: cube)
    }

    private static func importDirectory() throws -> URL {
        let url = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                              appropriateFor: nil, create: true).appendingPathComponent("Looks")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
