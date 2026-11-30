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
    fputs("Usage: analyze_cli <paths_txt> <output_lua> [--group-only | --not-looking-only] [--threshold 0.90] [--eye-closed-pct 60] [--enable-no-face 1|0] [--enable-eyes-closed 1|0] [--enable-not-looking 1|0] [--enable-similar 1|0] [--color-no-face red] [--color-eyes-closed yellow] [--color-not-looking blue] [--color-similar purple] [--progress <file>]\n", stderr)
    exit(1)
}

func argFlagBool(_ flag: String, defaultVal: Bool) -> Bool {
    if let idx = args.firstIndex(of: flag), idx + 1 < args.count {
        let v = args[idx + 1].lowercased()
        return !(v == "0" || v == "false" || v == "no" || v == "off")
    }
    return defaultVal
}

let validColors: Set<String> = ["red", "yellow", "green", "blue", "purple", "none"]
func argFlagColor(_ flag: String, defaultVal: String) -> String {
    if let idx = args.firstIndex(of: flag), idx + 1 < args.count {
        let v = args[idx + 1].lowercased()
        if validColors.contains(v) { return v }
    }
    return defaultVal
}

let pathsFile = args[1]
let outLuaFile = args[2]
let groupOnly = args.contains("--group-only")
let notLookingOnly = args.contains("--not-looking-only")

var enableNoFace = argFlagBool("--enable-no-face", defaultVal: true)
var enableEyesClosed = argFlagBool("--enable-eyes-closed", defaultVal: true)
var enableNotLooking = argFlagBool("--enable-not-looking", defaultVal: true)
var enableSimilar = argFlagBool("--enable-similar", defaultVal: true)

if groupOnly {
    enableNoFace = false
    enableEyesClosed = false
    enableNotLooking = false
    enableSimilar = true
} else if notLookingOnly {
    enableNoFace = false
    enableEyesClosed = false
    enableNotLooking = true
    enableSimilar = false
}

let colorNoFace = argFlagColor("--color-no-face", defaultVal: "red")
let colorEyesClosed = argFlagColor("--color-eyes-closed", defaultVal: "yellow")
let colorNotLooking = argFlagColor("--color-not-looking", defaultVal: "blue")
let colorSimilar = argFlagColor("--color-similar", defaultVal: "purple")

let needFaceAnalysis = enableNoFace || enableEyesClosed || enableNotLooking
let needSimilarity = enableSimilar

var threshold: Float = 0.90
if let tIdx = args.firstIndex(of: "--threshold"), tIdx + 1 < args.count, let val = Float(args[tIdx + 1]) {
    threshold = val
}
// Eye closure degree percentage (20..95, default 60):
//   0% = wide open (EAR >= 0.40), 50% = half-closed (EAR = 0.25), 60% = standard blink (EAR = 0.22), 100% = tightly shut (EAR <= 0.10)
var eyeClosedPct: Int = 60
if let eIdx = args.firstIndex(of: "--eye-closed-pct"), eIdx + 1 < args.count, let ev = Int(args[eIdx + 1]) {
    eyeClosedPct = max(20, min(95, ev))
}
var eyeClosedEAR: Double = max(0.08, min(0.38, 0.40 - 0.30 * (Double(eyeClosedPct) / 100.0)))
if let earIdx = args.firstIndex(of: "--eye-ear"), earIdx + 1 < args.count, let earVal = Double(args[earIdx + 1]) {
    eyeClosedEAR = max(0.08, min(0.38, earVal))
}
let eyeSingleMaxEAR: Double = eyeClosedEAR + 0.03

func argFlagDouble(_ flag: String, defaultVal: Double, minVal: Double, maxVal: Double) -> Double {
    if let idx = args.firstIndex(of: flag), idx + 1 < args.count, let v = Double(args[idx + 1]) {
        return max(minVal, min(maxVal, v))
    }
    return defaultVal
}

// Gaze ("not looking at me") configurable parameters
let gazeMaxYaw: Double = argFlagDouble("--gaze-max-yaw", defaultVal: 60.0, minVal: 15.0, maxVal: 85.0)
let gazeMaxPitch: Double = argFlagDouble("--gaze-max-pitch", defaultVal: 30.0, minVal: 10.0, maxVal: 60.0)
let gazeMaxPupilX: Double = argFlagDouble("--gaze-max-pupil-x", defaultVal: 16.5, minVal: 5.0, maxVal: 35.0) / 100.0
let gazeMaxPupilY: Double = argFlagDouble("--gaze-max-pupil-y", defaultVal: 24.0, minVal: 8.0, maxVal: 45.0) / 100.0
let gazeComboYaw: Double = argFlagDouble("--gaze-combo-yaw", defaultVal: 44.0, minVal: 15.0, maxVal: 75.0)
let gazeComboPupilX: Double = argFlagDouble("--gaze-combo-pupil-x", defaultVal: 13.5, minVal: 5.0, maxVal: 30.0) / 100.0
let gazeSubjectOnly: Bool = argFlagBool("--gaze-subject-only", defaultVal: false)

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

let thumbSize = needFaceAnalysis ? 1024 : 256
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

            let pv = needSimilarity ? extractPixelVector(img, size: 32) : []
            var noFace = false
            var eyesClosed = false
            var notLooking = false

            if needFaceAnalysis {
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
                    let maxFaceArea = faces.map { Double($0.boundingBox.width * $0.boundingBox.height) }.max() ?? 0.0
                    var anyValidFeatures = false
                    for f in faces {
                        let faceArea = Double(f.boundingBox.width * f.boundingBox.height)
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
                            if le < eyeSingleMaxEAR && re < eyeSingleMaxEAR && ((le + re) / 2.0) < eyeClosedEAR {
                                thisFaceClosed = true
                                eyesClosed = true
                            }
                        }

                        let isGazeTarget = (!gazeSubjectOnly) || (faceArea >= maxFaceArea * 0.35)
                        if !thisFaceClosed && isGazeTarget {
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

                            if yawDeg >= gazeMaxYaw || pitchDeg >= gazeMaxPitch {
                                notLooking = true
                            } else if let ox = avgOffX, abs(ox) >= gazeMaxPupilX {
                                notLooking = true
                            } else if let ox = avgOffX, yawDeg >= gazeComboYaw && abs(ox) >= gazeComboPupilX {
                                notLooking = true
                            } else if let oy = avgOffY, abs(oy) >= gazeMaxPupilY {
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
                let label: String
                if !needFaceAnalysis {
                    label = String(format: "計算圖片相似度特徵中：%d / %d 張", done, n)
                } else if enableNotLooking && !enableNoFace && !enableEyesClosed && !enableSimilar {
                    label = String(format: "AI 偵測視線方向（並沒有望向我）：%d / %d 張", done, n)
                } else {
                    label = String(format: "AI 選片分析中（依勾選項目）：%d / %d 張", done, n)
                }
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
var notLookingGroups: [GroupOut] = []

if needSimilarity {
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
}

if enableNotLooking {
    var nlId = 0
    for fp in uniqueFolders {
        let indices = (folderToIndices[fp] ?? []).filter { results[$0].notLooking }
        if !indices.isEmpty {
            nlId += 1
            let chain = folderToChain[fp] ?? [URL(fileURLWithPath: fp).lastPathComponent]
            notLookingGroups.append(GroupOut(folderPath: fp, folderChain: chain, id: nlId, memberIndices: indices.sorted()))
        }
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

var cntNoFace = 0
var cntEyesClosed = 0
var cntNotLooking = 0
var cntSimilar = 0

// Output Lua table
var lines: [String] = ["return {"]
lines.append("    threshold = \"\(threshStr)\",")
lines.append("    eyeClosedPct = \(eyeClosedPct),")
lines.append("    simKeyword = \"\(luaEscape(simKwName))\",")
lines.append("    tags = {")
for r in results {
    var kws: [String] = []
    var color: String? = nil

    if enableNoFace && r.noFace {
        cntNoFace += 1
        kws.append("AI_並沒有五官")
        if color == nil && colorNoFace != "none" { color = colorNoFace }
    }
    if enableEyesClosed && r.eyesClosed {
        cntEyesClosed += 1
        kws.append("AI_已合起雙眼")
        if color == nil && colorEyesClosed != "none" { color = colorEyesClosed }
    }
    if enableNotLooking && r.notLooking {
        cntNotLooking += 1
        kws.append("AI_人眼並沒有望著我")
        if color == nil && colorNotLooking != "none" { color = colorNotLooking }
    }
    if enableSimilar && r.highSim {
        cntSimilar += 1
        kws.append(simKwName)
        kws.append(String(format: "AI_相似組_%02d", r.groupId))
        if color == nil && colorSimilar != "none" { color = colorSimilar }
    }

    if !kws.isEmpty {
        let kwLua = kws.map { "\"\(luaEscape($0))\"" }.joined(separator: ", ")
        if let c = color {
            lines.append("        { path = \"\(luaEscape(r.path))\", color = \"\(c)\", keywords = { \(kwLua) } },")
        } else {
            lines.append("        { path = \"\(luaEscape(r.path))\", keywords = { \(kwLua) } },")
        }
    }
}
lines.append("    },")
lines.append("    counts = { noFace = \(cntNoFace), eyesClosed = \(cntEyesClosed), notLooking = \(cntNotLooking), similar = \(cntSimilar) },")

lines.append("    groups = {")
for grp in allGroups {
    let chainLua = grp.folderChain.map { "\"\(luaEscape($0))\"" }.joined(separator: ", ")
    let memberLua = grp.memberIndices.map { "\"\(luaEscape(paths[$0]))\"" }.joined(separator: ", ")
    lines.append("        { id = \(grp.id), folderChain = { \(chainLua) }, paths = { \(memberLua) } },")
}
lines.append("    },")
lines.append("    notLookingGroups = {")
for grp in notLookingGroups {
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
