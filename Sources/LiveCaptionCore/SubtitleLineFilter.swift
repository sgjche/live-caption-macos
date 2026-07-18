import CoreGraphics

public struct SubtitleLineCandidate: Equatable {
    public let text: String
    public let confidence: Float
    public let boundingBox: CGRect

    public init(text: String, confidence: Float, boundingBox: CGRect) {
        self.text = text
        self.confidence = confidence
        self.boundingBox = boundingBox
    }
}

public enum SubtitleLineFilter {
    public static func selectSubtitleLines(
        from candidates: [SubtitleLineCandidate],
        isEnabled: Bool = true
    ) -> [SubtitleLineCandidate] {
        guard isEnabled else { return candidates }

        let eligible = candidates.filter {
            !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && $0.confidence >= 0.35
                && $0.boundingBox.width > 0
                && $0.boundingBox.height > 0
        }
        guard !eligible.isEmpty else { return [] }

        // Generate connected text blocks instead of globally anchoring on the
        // largest word. Subtitle lines are normally similar in height, close
        // vertically, and aligned around the same horizontal band.
        let clusters = connectedClusters(in: eligible)
        guard let selected = clusters.max(by: {
            clusterScore($0, candidates: eligible) < clusterScore($1, candidates: eligible)
        }) else {
            return []
        }

        return selected.sorted().map { eligible[$0] }
    }

    private static func connectedClusters(
        in candidates: [SubtitleLineCandidate]
    ) -> [[Int]] {
        var unvisited = Set(candidates.indices)
        var clusters: [[Int]] = []

        while let start = unvisited.first {
            unvisited.remove(start)
            var cluster = [start]
            var frontier = [start]

            while let current = frontier.popLast() {
                let neighbors = unvisited.filter {
                    linesBelongToSameBlock(candidates[current], candidates[$0])
                }
                for neighbor in neighbors {
                    unvisited.remove(neighbor)
                    cluster.append(neighbor)
                    frontier.append(neighbor)
                }
            }

            clusters.append(cluster)
        }

        return clusters
    }

    private static func linesBelongToSameBlock(
        _ lhs: SubtitleLineCandidate,
        _ rhs: SubtitleLineCandidate
    ) -> Bool {
        let smallerHeight = min(lhs.boundingBox.height, rhs.boundingBox.height)
        let largerHeight = max(lhs.boundingBox.height, rhs.boundingBox.height)
        guard smallerHeight / largerHeight >= 0.55 else { return false }

        let verticalGap = max(
            0,
            max(lhs.boundingBox.minY, rhs.boundingBox.minY)
                - min(lhs.boundingBox.maxY, rhs.boundingBox.maxY)
        )
        guard verticalGap <= max(0.025, smallerHeight * 1.5) else { return false }

        let centerDistance = abs(lhs.boundingBox.midX - rhs.boundingBox.midX)
        return centerDistance <= max(lhs.boundingBox.width, rhs.boundingBox.width) * 0.6
    }

    private static func clusterScore(
        _ cluster: [Int],
        candidates: [SubtitleLineCandidate]
    ) -> CGFloat {
        let lines = cluster.map { candidates[$0] }
        let bounds = lines.reduce(CGRect.null) { $0.union($1.boundingBox) }
        let distanceFromSelectionCenter = hypot(bounds.midX - 0.5, bounds.midY - 0.5)
        let centerWeight = 1 / (1 + 6 * distanceFromSelectionCenter * distanceFromSelectionCenter)
        let lineStrength = lines.reduce(CGFloat.zero) { result, line in
            result + CGFloat(line.confidence) * (0.35 + min(line.boundingBox.width, 1))
        }
        return lineStrength * centerWeight
    }
}
