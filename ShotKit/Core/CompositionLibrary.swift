import UIKit

/// 非破坏编辑记录：构图作品的原图副本 + 风格/画幅选择 + 创建时间。
/// 打开时重新静态分析并生成变体（算法确定性），无需存中间渲染。
struct CompositionRecord: Codable, Identifiable, Equatable {
    var id: UUID
    var createdAt: Date
    var aspect: AspectRatio
    var look: LookPreset
    var fileName: String
    var thumbName: String
}

/// 作品库：Documents/Compositions 下存原图 + 缩略图 + index.json。
/// 目录可注入（测试用临时目录）。
final class CompositionLibrary {
    static let shared = CompositionLibrary()

    /// 作品库容量上限：超出时自动删最旧（文件+记录），防止无界增长。
    static let maxRecords = 100

    private let directory: URL
    private var indexURL: URL { directory.appendingPathComponent("index.json") }

    init(directory: URL? = nil) {
        let base = directory ?? FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Compositions")
        self.directory = base
        try? FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
    }

    /// 按创建时间倒序。
    func records() -> [CompositionRecord] {
        guard let data = try? Data(contentsOf: indexURL),
              let records = try? JSONDecoder().decode([CompositionRecord].self, from: data) else {
            return []
        }
        return records.sorted { $0.createdAt > $1.createdAt }
    }

    /// 保存原图与缩略图，追加记录。返回 nil 表示写盘失败。
    @discardableResult
    func add(image: UIImage, aspect: AspectRatio, look: LookPreset) -> CompositionRecord? {
        let id = UUID()
        let fileName = "\(id.uuidString).jpg"
        let thumbName = "\(id.uuidString)-thumb.jpg"

        guard let imageData = image.jpegData(compressionQuality: 0.92),
              let thumb = Self.makeThumbnail(image, maxPixel: 400),
              let thumbData = thumb.jpegData(compressionQuality: 0.8) else { return nil }

        do {
            try imageData.write(to: directory.appendingPathComponent(fileName), options: .atomic)
            try thumbData.write(to: directory.appendingPathComponent(thumbName), options: .atomic)
        } catch {
            return nil
        }

        let record = CompositionRecord(id: id,
                                       createdAt: Date(),
                                       aspect: aspect,
                                       look: look,
                                       fileName: fileName,
                                       thumbName: thumbName)
        var records = records()
        records.append(record)

        // 容量管理：超限删最旧（文件+记录）。
        if records.count > Self.maxRecords {
            let sorted = records.sorted { $0.createdAt > $1.createdAt }
            for old in sorted.dropFirst(Self.maxRecords) {
                try? FileManager.default.removeItem(at: directory.appendingPathComponent(old.fileName))
                try? FileManager.default.removeItem(at: directory.appendingPathComponent(old.thumbName))
            }
            records = Array(sorted.prefix(Self.maxRecords))
        }

        saveIndex(records)
        return record
    }

    func loadImage(for record: CompositionRecord) -> UIImage? {
        UIImage(contentsOfFile: directory.appendingPathComponent(record.fileName).path)
    }

    func thumbnail(for record: CompositionRecord) -> UIImage? {
        UIImage(contentsOfFile: directory.appendingPathComponent(record.thumbName).path)
    }

    func delete(_ record: CompositionRecord) {
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(record.fileName))
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(record.thumbName))
        saveIndex(records().filter { $0.id != record.id })
    }

    // MARK: - Helpers

    private func saveIndex(_ records: [CompositionRecord]) {
        guard let data = try? JSONEncoder().encode(records) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }

    private static func makeThumbnail(_ image: UIImage, maxPixel: CGFloat) -> UIImage? {
        let longest = max(image.size.width, image.size.height)
        guard longest > maxPixel else { return image }
        let scale = maxPixel / longest
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
