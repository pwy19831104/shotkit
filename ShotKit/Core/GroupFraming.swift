import CoreGraphics
import Foundation

/// 场景语义：用 `VNClassifyImageRequest` 的 ImageNet 标签做零训练场景分流。
/// 标签匹配是启发式子串匹配，阈值保守——宁可不分流，也不能分错模式。
enum SceneClassifier {
    enum Category {
        case food
        case pet
        case architecture
        case landscape
    }

    static let keywordSets: [(Category, [String])] = [
        (.food, ["dish", "food", "meal", "cuisine", "dessert", "cake", "pizza",
                 "burger", "sushi", "pasta", "salad", "soup", "sandwich",
                 "breakfast", "coffee", "cocktail", "drink", "ice_cream", "hotdog",
                 "guacamole", "carbonara", "consomme", "trifle"]),
        (.pet, ["dog", "cat", "puppy", "kitten", "rabbit", "hamster", "pet",
                "poodle", "bulldog", "tabby", "golden_retriever", "persian_cat",
                "basset", "beagle", "chihuahua", "siamese"]),
        (.architecture, ["building", "tower", "bridge", "church", "castle",
                         "skyscraper", "monastery", "mosque", "palace", "stadium",
                         "lighthouse", "viaduct", "dome", "arch"]),
        (.landscape, ["mountain", "lake", "beach", "valley", "forest", "ocean",
                      "waterfall", "cliff", "sky", "sunset", "sunrise",
                      "seashore", "promontory", "sandbar", "alp", "fjord",
                      "geyser", "volcano", "coast", "coral_reef"])
    ]

    /// 前 N 个分类标签累计投票，最高类别超过 0.35 才采信。
    /// 匹配按「词条」进行：单关键词要等于某个完整词（如 "sky" 不能命中 "skyscraper"），
    /// 带下划线的短语关键词才做子串匹配（如 "golden_retriever"）。
    static func category(from labels: [(identifier: String, confidence: CGFloat)]) -> Category? {
        var scores: [Category: CGFloat] = [:]

        for (identifier, confidence) in labels {
            let tokens = identifier
                .split { !$0.isLetter && !$0.isNumber }
                .map { $0.lowercased() }
            for (category, keywords) in keywordSets {
                if keywords.contains(where: { keyword in
                    keyword.contains("_") ? identifier.contains(keyword) : tokens.contains(keyword)
                }) {
                    scores[category, default: 0] += confidence
                }
            }
        }

        guard let best = scores.max(by: { $0.value < $1.value }),
              best.value >= 0.35 else { return nil }
        return best.key
    }
}

/// 多人合影构图。
/// 摄影上合影的规矩：头部要统一、不能切掉任何人、两侧留一点呼吸。
struct GroupSubject: Equatable {
    var rect: CGRect
    var targetFill: CGFloat
    var memberCount: Int
}

enum GroupFraming {
    /// 群像目标占比：比单人略小，给群体留呼吸空间。
    static let groupTargetFill: CGFloat = 0.62

    static func subject(faces: [CGRect]) -> GroupSubject? {
        guard faces.count >= 2,
              let largest = faces.max(by: { $0.area < $1.area }) else { return nil }

        // 排除远处路人：面积不足最大脸 12% 的脸不进入合影。
        let members = faces.filter { $0.area >= largest.area * 0.12 }
        guard members.count >= 2 else { return nil }

        let minX = members.map(\.minX).min() ?? 0
        let maxX = members.map(\.maxX).max() ?? 0
        let minY = members.map(\.minY).min() ?? 0
        let maxY = members.map(\.maxY).max() ?? 0

        // 左右 6%（呼吸空间）、头顶 5%（统一发顶）、下巴下 2%。
        let left = max(0, minX - 0.06)
        let right = min(1, maxX + 0.06)
        let top = max(0, minY - 0.05)
        let bottom = min(1, maxY + 0.02)
        guard right > left, bottom > top else { return nil }

        return GroupSubject(rect: CGRect(x: left, y: top, width: right - left, height: bottom - top),
                            targetFill: groupTargetFill,
                            memberCount: members.count)
    }

    /// 裁切框是否切到了任何一位成员的脸。
    static func clippedMembers(faces: [CGRect], crop: CGRect) -> Int {
        let members = GroupFraming.subject(faces: faces)?.memberCount ?? 0
        guard members >= 2 else { return 0 }
        let margin = crop.width * 0.01
        return faces.filter { face in
            face.minX < crop.minX + margin || face.maxX > crop.maxX - margin
                || face.maxY > crop.maxY - margin
        }.count
    }
}

private extension CGRect {
    var area: CGFloat { width * height }
}
