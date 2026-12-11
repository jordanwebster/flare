import Foundation

public struct FuzzyMatch: Equatable, Sendable {
    public let score: Double
    public let indices: [Int]

    public init(score: Double, indices: [Int]) {
        self.score = score
        self.indices = indices
    }
}

public enum FuzzyMatcher {
    /// Scores `query` (lowercased) against `target` (original casing, for camelCase bonus).
    /// Returns nil if `query` is not a subsequence of `target`.
    public static func match(query: String, target: String, targetLower: String? = nil) -> FuzzyMatch? {
        let q = query.lowercased()
        if q.isEmpty { return FuzzyMatch(score: 0, indices: []) }
        let tLower = targetLower ?? target.lowercased()

        // Fast exact match check.
        if tLower == q {
            let count = target.count
            return FuzzyMatch(score: 1000.0, indices: Array(0..<count))
        }

        let qChars = Array(q)
        let tOrigChars = Array(target)
        let tChars = Array(tLower)
        let qLen = qChars.count
        let tLen = tChars.count

        guard qLen <= tLen else { return nil }

        // Fast prefix match check (preserves exact sequential indices).
        if tLower.hasPrefix(q) {
            let tightness = Double(qLen) / Double(max(1, tLen))
            let score = 620.0 + tightness * 180.0
            return FuzzyMatch(score: score, indices: Array(0..<qLen))
        }

        // Quick subsequence viability check before DP / greedy scoring.
        var qi = 0
        for ti in 0..<tLen {
            if tChars[ti] == qChars[qi] {
                qi += 1
                if qi == qLen { break }
            }
        }
        if qi < qLen { return nil }

        // Dynamic programming Smith-Waterman-style alignment for optimal word-boundary & consecutive runs.
        // Keep matrices tiny: queries in a launcher are typically 1..40 chars, targets 1..120 chars.
        if qLen <= 64 && tLen <= 256 {
            return optimalMatch(qChars: qChars, tChars: tChars, tOrigChars: tOrigChars)
        }
        return greedyMatch(qChars: qChars, tChars: tChars, tOrigChars: tOrigChars)
    }

    private static func isBoundary(index: Int, tChars: [Character], tOrigChars: [Character]) -> Bool {
        if index == 0 { return true }
        let prev = tChars[index - 1]
        if prev == "/" || prev == "-" || prev == "_" || prev == " " || prev == "." {
            return true
        }
        // camelCase boundary: previous lowercase, current uppercase.
        let prevOrig = tOrigChars[index - 1]
        let currOrig = tOrigChars[index]
        if prevOrig.isLowercase && currOrig.isUppercase {
            return true
        }
        return false
    }

    private static func optimalMatch(
        qChars: [Character],
        tChars: [Character],
        tOrigChars: [Character]
    ) -> FuzzyMatch? {
        let qLen = qChars.count
        let tLen = tChars.count
        let negInf = -1e9

        // Precompute boundary bonuses per target index.
        var boundaryBonus = [Double](repeating: 0.0, count: tLen)
        for j in 0..<tLen {
            if isBoundary(index: j, tChars: tChars, tOrigChars: tOrigChars) {
                boundaryBonus[j] = (j == 0) ? 40.0 : 32.0
            }
        }

        // matchScore[i][j] = best score matching q[0...i] ending at t[j]
        // bestPrev[i][j] = best score matching q[0...i] ending at any k <= j
        var prevMatch = [Double](repeating: negInf, count: tLen)
        var currMatch = [Double](repeating: negInf, count: tLen)
        var backtrace = [[Int]](repeating: [Int](repeating: -1, count: tLen), count: qLen)

        for i in 0..<qLen {
            for j in 0..<tLen { currMatch[j] = negInf }

            var bestPrefixScore = negInf
            var bestPrefixIdx = -1

            for j in i..<tLen {
                if i > 0 {
                    let candidate = prevMatch[j - 1]
                    if candidate > bestPrefixScore {
                        bestPrefixScore = candidate
                        bestPrefixIdx = j - 1
                    }
                }

                if tChars[j] != qChars[i] { continue }

                if i == 0 {
                    // Mild penalty for starting deep inside the string.
                    let startPenalty = Double(j) * 1.5
                    currMatch[j] = 16.0 + boundaryBonus[j] - startPenalty
                    backtrace[i][j] = -1
                } else {
                    // Option 1: consecutive match from (i-1, j-1)
                    var best = negInf
                    var chosen = -1

                    if prevMatch[j - 1] > negInf / 2 {
                        let consecutive = prevMatch[j - 1] + 16.0 + 26.0 + boundaryBonus[j] * 0.5
                        best = consecutive
                        chosen = j - 1
                    }

                    // Option 2: gap jump from bestPrefixIdx < j - 1
                    if bestPrefixIdx >= 0 && bestPrefixScore > negInf / 2 {
                        let gap = Double(j - bestPrefixIdx - 1)
                        let jumped = bestPrefixScore + 16.0 + boundaryBonus[j] - min(gap * 2.5, 35.0)
                        if jumped > best {
                            best = jumped
                            chosen = bestPrefixIdx
                        }
                    }

                    if best > negInf / 2 {
                        currMatch[j] = best
                        backtrace[i][j] = chosen
                    }
                }
            }
            prevMatch = currMatch
        }

        // Pick best ending position for qLen - 1.
        var bestScore = negInf
        var endIdx = -1
        for j in (qLen - 1)..<tLen {
            if prevMatch[j] > bestScore {
                bestScore = prevMatch[j]
                endIdx = j
            }
        }
        guard endIdx >= 0 else { return nil }

        // Reconstruct matched character indices.
        var indices = [Int](repeating: 0, count: qLen)
        var cur = endIdx
        for i in stride(from: qLen - 1, through: 0, by: -1) {
            indices[i] = cur
            cur = backtrace[i][cur]
        }

        // Normalize into a clean positive range with tightness preference for shorter targets.
        let tightness = Double(qLen) / Double(max(1, tLen))
        let finalScore = max(10.0, bestScore + tightness * 60.0)
        return FuzzyMatch(score: finalScore, indices: indices)
    }

    private static func greedyMatch(
        qChars: [Character],
        tChars: [Character],
        tOrigChars: [Character]
    ) -> FuzzyMatch? {
        var indices: [Int] = []
        indices.reserveCapacity(qChars.count)
        var qi = 0
        var score = 0.0
        var lastIdx = -2

        for ti in 0..<tChars.count {
            if tChars[ti] == qChars[qi] {
                indices.append(ti)
                score += 14.0
                if ti == lastIdx + 1 { score += 20.0 }
                if isBoundary(index: ti, tChars: tChars, tOrigChars: tOrigChars) { score += 25.0 }
                lastIdx = ti
                qi += 1
                if qi == qChars.count { break }
            }
        }
        guard qi == qChars.count else { return nil }
        return FuzzyMatch(score: max(10.0, score), indices: indices)
    }
}
