import Foundation
import Vision
import ImageIO
import CoreGraphics

struct PhotoResult {
    let path: String
    let folderPath: String
    var noFace: Bool = false
    var eyesClosed: Bool = false
    var notLooking: Bool = false
    var highSim: Bool = false
    var groupId: Int = 0
}

class UnionFind {
    var parent: [Int]
    init(_ n: Int) {
        parent = Array(0..<n)
    }
    func find(_ x: Int) -> Int {
        var r = x
        while parent[r] != r {
            parent[r] = parent[parent[r]]
            r = parent[r]
        }
        return r
    }
    func union(_ a: Int, _ b: Int) {
        let ra = find(a), rb = find(b)
        if ra != rb {
            if ra < rb { parent[rb] = ra } else { parent[ra] = rb }
        }
    }
}

func loadThumbnail(url: URL, maxPixelSize: Int = 1024) -> CGImage? {
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
    let options: [CFString: Any] = [
        kCGImageSourceCreateThumbnailFromImageIfAbsent: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
    ]
    if let img = CGImageSourceCreateThumbnailAtIndex(src, 0, options as CFDictionary) {
        return img
    }
    let fallback: [CFString: Any] = [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
    ]
    return CGImageSourceCreateThumbnailAtIndex(src, 0, fallback as CFDictionary)
}

func computeEAR(points: [CGPoint]) -> Double? {
    guard points.count >= 4 else { return nil }
    var minX = Double.infinity, maxX = -Double.infinity
    var minY = Double.infinity, maxY = -Double.infinity
    for p in points {
        let x = Double(p.x), y = Double(p.y)
        if x < minX { minX = x }
        if x > maxX { maxX = x }
        if y < minY { minY = y }
        if y > maxY { maxY = y }
    }
    let w = maxX - minX
    let h = maxY - minY
    guard w > 1e-6 else { return nil }
    return h / w
}

func computePupilOffset(eyePoints: [CGPoint], pupilPoints: [CGPoint]) -> (Double, Double)? {
    guard eyePoints.count >= 4, !pupilPoints.isEmpty else { return nil }
    var minX = Double.infinity, maxX = -Double.infinity
    var minY = Double.infinity, maxY = -Double.infinity
    for p in eyePoints {
        let x = Double(p.x), y = Double(p.y)
        if x < minX { minX = x }
        if x > maxX { maxX = x }
        if y < minY { minY = y }
        if y > maxY { maxY = y }
    }
    let w = maxX - minX
    let h = maxY - minY
    guard w > 1e-6, h > 1e-6 else { return nil }
    let cx = (minX + maxX) / 2.0
    let cy = (minY + maxY) / 2.0
    var px = 0.0, py = 0.0
    for p in pupilPoints {
        px += Double(p.x)
        py += Double(p.y)
    }
    px /= Double(pupilPoints.count)
    py /= Double(pupilPoints.count)
    return ((px - cx) / w, (py - cy) / h)
}

func extractPixelVector(_ img: CGImage, size: Int = 32) -> [Float] {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    var raw = [UInt8](repeating: 0, count: size * size * 4)
    guard let ctx = CGContext(
        data: &raw,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: size * 4,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return [] }
    ctx.interpolationQuality = .medium
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: size, height: size))

    let n = size * size * 3
    var vec = [Float](repeating: 0, count: n)
    var sum: Float = 0
    for i in 0..<(size * size) {
        let r = Float(raw[i * 4])
        let g = Float(raw[i * 4 + 1])
        let b = Float(raw[i * 4 + 2])
        vec[i * 3] = r
        vec[i * 3 + 1] = g
        vec[i * 3 + 2] = b
        sum += r + g + b
    }
    let mean = sum / Float(n)
    var normSq: Float = 0
    for i in 0..<n {
        vec[i] -= mean
        normSq += vec[i] * vec[i]
    }
    let norm = sqrt(normSq)
    if norm > 0 {
        for i in 0..<n { vec[i] /= norm }
    }
    return vec
}

@inline(__always)
func dotProduct(_ a: [Float], _ b: [Float]) -> Float {
    let count = a.count
    if count == 0 || count != b.count { return 0 }
    var s: Float = 0
    a.withUnsafeBufferPointer { pa in
        b.withUnsafeBufferPointer { pb in
            for i in 0..<count {
                s += pa[i] * pb[i]
            }
        }
    }
    return s
}

func luaEscape(_ s: String) -> String {
    return s
        .replacingOccurrences(of: "\\", with: "\\\\")
        .replacingOccurrences(of: "\"", with: "\\\"")
        .replacingOccurrences(of: "\n", with: "\\n")
}

let args = CommandLine.arguments
guard args.count >= 3 else {
    fputs("Usage: analyze_cli <paths_txt> <output_lua> [--group-only] [--threshold 0.90] [--progress <file>]\n", stderr)
    exit(1)
}

let pathsFile = args[1]
let outLuaFile = args[2]
let groupOnly = args.contains("--group-only")
var threshold: Float = 0.90
if let tIdx = args.firstIndex(of: "--threshold"), tIdx + 1 < args.count, let val = Float(args[tIdx + 1]) {
    threshold = val
}
var progressFile: String? = nil
if let pIdx = args.firstIndex(of: "--progress"), pIdx + 1 < args.count {
    progressFile = args[pIdx + 1]
}

func writeProgress(_ fraction: Double, _ caption: String) {
    guard let pf = progressFile else { return }
    let clamped = max(0.0, min(1.0, fraction))
    let txt = String(format: "%.4f\n%@\n", clamped, caption)
    let tmp = pf + ".tmp"
    if (try? txt.write(toFile: tmp, atomically: false, encoding: .utf8)) != nil {
        _ = rename(tmp, pf)
    }
}

guard let content = try? String(contentsOfFile: pathsFile, encoding: .utf8) else {
    fputs("Failed to read paths file: \(pathsFile)\n", stderr)
    exit(1)
}

let paths = content
    .components(separatedBy: .newlines)
    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    .filter { !$0.isEmpty }

let n = paths.count
if n == 0 {
    try? "return { tags = {}, groups = {} }\n".write(toFile: outLuaFile, atomically: true, encoding: .utf8)
    exit(0)
}

var results = paths.map { p -> PhotoResult in
    let folder = URL(fileURLWithPath: p).deletingLastPathComponent().path
    return PhotoResult(path: p, folderPath: folder)
}
var pixVecs = [[Float]](repeating: [], count: n)
let lock = NSLock()

let sem = DispatchSemaphore(value: 6)
let group = DispatchGroup()
let queue = DispatchQueue(label: "ai.analyze.queue", attributes: .concurrent)

let thumbSize = groupOnly ? 256 : 1024
var processedDone = 0
let reportStep = max(1, min(10, n / 25))
writeProgress(0.02, String(format: "正在讀取與分析相片：0 / %d 張...", n))

for i in 0..<n {
    sem.wait()
    group.enter()
    queue.async {
        defer {
            sem.signal()
            group.leave()
        }
        autoreleasepool {
            let url = URL(fileURLWithPath: paths[i])
            guard let img = loadThumbnail(url: url, maxPixelSize: thumbSize) else {
                lock.lock()
                processedDone += 1
                lock.unlock()
                return
            }

            let pv = extractPixelVector(img, size: 32)
            var noFace = false
            var eyesClosed = false
            var notLooking = false

            if !groupOnly {
                let handler = VNImageRequestHandler(cgImage: img, options: [:])
                let faceReq = VNDetectFaceLandmarksRequest()
                try? handler.perform([faceReq])

                let faces = (faceReq.results ?? []).filter { f in
                    let area = Double(f.boundingBox.width * f.boundingBox.height)
                    return area >= 0.0025 && f.confidence >= 0.5
                }

                if faces.isEmpty {
                    noFace = true
                } else {
                    var anyValidFeatures = false
                    for f in faces {
                        let lm = f.landmarks
                        let lEye = lm?.leftEye?.normalizedPoints ?? []
                        let rEye = lm?.rightEye?.normalizedPoints ?? []
                        let nose = lm?.nose?.normalizedPoints ?? []
                        let lips = lm?.outerLips?.normalizedPoints ?? []
                        let hasFeatures = (!lEye.isEmpty || !rEye.isEmpty) && (!nose.isEmpty || !lips.isEmpty)
                        if hasFeatures { anyValidFeatures = true }

                        let lEAR = computeEAR(points: lEye)
                        let rEAR = computeEAR(points: rEye)

                        var thisFaceClosed = false
                        if let le = lEAR, let re = rEAR {
                            if le < 0.26 && re < 0.26 && ((le + re) / 2.0) < 0.23 {
                                thisFaceClosed = true
                                eyesClosed = true
                            }
                        }

                        if !thisFaceClosed {
                            let yawDeg = abs(f.yaw.map { $0.doubleValue * 180.0 / .pi } ?? 0.0)
                            let pitchDeg = abs(f.pitch.map { $0.doubleValue * 180.0 / .pi } ?? 0.0)
                            let lPupil = lm?.leftPupil?.normalizedPoints ?? []
                            let rPupil = lm?.rightPupil?.normalizedPoints ?? []
                            let lOff = computePupilOffset(eyePoints: lEye, pupilPoints: lPupil)
                            let rOff = computePupilOffset(eyePoints: rEye, pupilPoints: rPupil)

                            var avgOffX: Double? = nil
                            var avgOffY: Double? = nil
                            if let lo = lOff, let ro = rOff {
                                avgOffX = (lo.0 + ro.0) / 2.0
                                avgOffY = (lo.1 + ro.1) / 2.0
                            } else if let lo = lOff {
                                avgOffX = lo.0; avgOffY = lo.1
                            } else if let ro = rOff {
                                avgOffX = ro.0; avgOffY = ro.1
                            }

                            if yawDeg >= 60.0 || pitchDeg >= 30.0 {
                                notLooking = true
                            } else if let ox = avgOffX, abs(ox) >= 0.165 {
                                notLooking = true
                            } else if let ox = avgOffX, yawDeg >= 44.0 && abs(ox) >= 0.135 {
                                notLooking = true
                            } else if let oy = avgOffY, abs(oy) >= 0.24 {
                                notLooking = true
                            }
                        }
                    }
                    if !anyValidFeatures {
                        noFace = true
                    }
                }
            }

            lock.lock()
            pixVecs[i] = pv
            results[i].noFace = noFace
            results[i].eyesClosed = eyesClosed
            results[i].notLooking = notLooking
            processedDone += 1
            let done = processedDone
            if done == n || done % reportStep == 0 {
                let frac = 0.02 + 0.80 * (Double(done) / Double(max(1, n)))
                let label = groupOnly
                    ? String(format: "計算圖片特徵中：%d / %d 張", done, n)
                    : String(format: "AI 分析人臉／眼神／閉眼中：%d / %d 張", done, n)
                writeProgress(frac, label)
            }
            lock.unlock()
        }
    }
}
group.wait()
writeProgress(0.84, String(format: "正在進行各資料夾相似度 > %.2f 分群計算...", threshold))

// Helper: compute folderChain per folder relative to common ancestor of all folders
let uniqueFolders = Array(Set(results.map { $0.folderPath })).sorted()
let splitFolders: [[String]] = uniqueFolders.map { fp in
    URL(fileURLWithPath: fp).pathComponents.filter { $0 != "/" }
}
var commonLen = splitFolders.first?.count ?? 0
for comps in splitFolders {
    var k = 0
    while k < commonLen && k < comps.count && splitFolders[0][k] == comps[k] {
        k += 1
    }
    commonLen = k
}
// Keep the common root folder itself if all photos are in the same folder or under one parent folder
// (unless commonLen == 0)
let dropCount: Int
if uniqueFolders.count == 1 {
    // Single folder: keep just its own folder name
    dropCount = max(0, commonLen - 1)
} else if commonLen >= 2 {
    // Multiple folders sharing a parent (e.g. .../Parent/ho & .../Parent/self):
    // If parent is Desktop/Pictures/Users/<user>, drop up to parent so sibling folders appear cleanly;
    // otherwise keep parent folder name too!
    let commonLast = splitFolders[0][commonLen - 1]
    let genericRoots: Set<String> = ["Desktop", "Pictures", "Documents", "Downloads", "Volumes", "Users"]
    if genericRoots.contains(commonLast) {
        dropCount = commonLen
    } else {
        dropCount = commonLen - 1
    }
} else {
    dropCount = 0
}

var folderToChain: [String: [String]] = [:]
for (idx, fp) in uniqueFolders.enumerated() {
    let comps = splitFolders[idx]
    let chain = Array(comps.dropFirst(min(dropCount, max(0, comps.count - 1))))
    folderToChain[fp] = chain.isEmpty ? [URL(fileURLWithPath: fp).lastPathComponent] : chain
}

// Group indices by folder so similarity > threshold is computed WITHIN each folder
var folderToIndices: [String: [Int]] = [:]
for i in 0..<n {
    folderToIndices[results[i].folderPath, default: []].append(i)
}

struct GroupOut {
    let folderPath: String
    let folderChain: [String]
    let id: Int
    let memberIndices: [Int]
}

var allGroups: [GroupOut] = []

for fp in uniqueFolders {
    let indices = folderToIndices[fp] ?? []
    let m = indices.count
    if m < 2 { continue }

    var edges: [(Int, Int)] = []
    let edgeLock = NSLock()
    DispatchQueue.concurrentPerform(iterations: m) { a in
        let ia = indices[a]
        if pixVecs[ia].isEmpty { return }
        var localEdges: [(Int, Int)] = []
        for b in (a + 1)..<m {
            let ib = indices[b]
            if pixVecs[ib].isEmpty { continue }
            if dotProduct(pixVecs[ia], pixVecs[ib]) > threshold {
                localEdges.append((a, b))
            }
        }
        if !localEdges.isEmpty {
            edgeLock.lock()
            edges.append(contentsOf: localEdges)
            edgeLock.unlock()
        }
    }

    let uf = UnionFind(m)
    for (a, b) in edges {
        uf.union(a, b)
    }

    var clusters: [Int: [Int]] = [:]
    for a in 0..<m {
        let root = uf.find(a)
        clusters[root, default: []].append(indices[a])
    }

    let validClusters = clusters.values
        .filter { $0.count >= 2 }
        .map { $0.sorted() }
        .sorted { $0[0] < $1[0] }

    let chain = folderToChain[fp] ?? [URL(fileURLWithPath: fp).lastPathComponent]
    for (gIdx, members) in validClusters.enumerated() {
        let gid = gIdx + 1
        for idx in members {
            results[idx].highSim = true
            results[idx].groupId = gid
        }
        allGroups.append(GroupOut(folderPath: fp, folderChain: chain, id: gid, memberIndices: members))
    }
}

func formatThreshold(_ t: Float) -> String {
    let s = String(format: "%.2f", t)
    if s.hasSuffix("0") {
        return String(s.dropLast())
    }
    return s
}

let threshStr = formatThreshold(threshold)
let simKwName = "AI_相似度超過\(threshStr)"

// Output Lua table
var lines: [String] = ["return {"]
lines.append("    threshold = \"\(threshStr)\",")
lines.append("    simKeyword = \"\(luaEscape(simKwName))\",")
lines.append("    tags = {")
for r in results {
    var kws: [String] = []
    var color: String? = nil
    if r.noFace {
        kws.append("AI_並沒有五官")
        if color == nil { color = "red" }
    }
    if r.eyesClosed {
        kws.append("AI_已合起雙眼")
        if color == nil { color = "yellow" }
    }
    if r.notLooking {
        kws.append("AI_人眼並沒有望著我")
        if color == nil { color = "blue" }
    }
    if r.highSim {
        kws.append(simKwName)
        kws.append(String(format: "AI_相似組_%02d", r.groupId))
        if color == nil { color = "purple" }
    }
    if let c = color, !kws.isEmpty {
        let kwLua = kws.map { "\"\(luaEscape($0))\"" }.joined(separator: ", ")
        lines.append("        { path = \"\(luaEscape(r.path))\", color = \"\(c)\", keywords = { \(kwLua) } },")
    }
}
lines.append("    },")

lines.append("    groups = {")
for grp in allGroups {
    let chainLua = grp.folderChain.map { "\"\(luaEscape($0))\"" }.joined(separator: ", ")
    let memberLua = grp.memberIndices.map { "\"\(luaEscape(paths[$0]))\"" }.joined(separator: ", ")
    lines.append("        { id = \(grp.id), folderChain = { \(chainLua) }, paths = { \(memberLua) } },")
}
lines.append("    },")
lines.append("}")

do {
    try (lines.joined(separator: "\n") + "\n").write(toFile: outLuaFile, atomically: true, encoding: .utf8)
} catch {
    fputs("Failed to write output Lua: \(error)\n", stderr)
    exit(1)
}
