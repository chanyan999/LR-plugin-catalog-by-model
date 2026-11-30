import Foundation
import Vision
import ImageIO
import CoreGraphics

struct FaceInstance {
    let photoIdx: Int
    let faceIdxInPhoto: Int
    let featureVec: [Float]
    let area: Double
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

func cropFace(_ img: CGImage, box: CGRect, padRatio: CGFloat = 0.15) -> CGImage? {
    let iw = CGFloat(img.width)
    let ih = CGFloat(img.height)
    let padW = box.width * padRatio
    let padH = box.height * padRatio
    let rx = max(0, box.origin.x - padW)
    let ry = max(0, box.origin.y - padH)
    let rw = min(1.0 - rx, box.width + padW * 2)
    let rh = min(1.0 - ry, box.height + padH * 2)
    let rect = CGRect(
        x: rx * iw,
        y: (1.0 - ry - rh) * ih,
        width: rw * iw,
        height: rh * ih
    ).integral
    guard rect.width >= 16, rect.height >= 16 else { return nil }
    return img.cropping(to: rect)
}

func extractFeatureVector(_ obs: VNFeaturePrintObservation) -> [Float] {
    let count = obs.elementCount
    var vec = [Float](repeating: 0, count: count)
    _ = vec.withUnsafeMutableBytes { dst in
        obs.data.copyBytes(to: dst)
    }
    // Mean-center and L2-normalize
    var sum: Float = 0
    for v in vec { sum += v }
    let mean = sum / Float(count)
    var normSq: Float = 0
    for i in 0..<count {
        vec[i] -= mean
        normSq += vec[i] * vec[i]
    }
    let norm = sqrt(normSq)
    if norm > 0 {
        for i in 0..<count { vec[i] /= norm }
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

func personLabel(for index: Int) -> String {
    // 0 -> A, 1 -> B, ..., 25 -> Z, 26 -> AA, ...
    var n = index
    var label = ""
    repeat {
        let rem = n % 26
        let scalar = UnicodeScalar(65 + rem)!
        label = String(scalar) + label
        n = n / 26 - 1
    } while n >= 0
    return label
}

func luaEscape(_ s: String) -> String {
    return s
        .replacingOccurrences(of: "\\", with: "\\\\")
        .replacingOccurrences(of: "\"", with: "\\\"")
        .replacingOccurrences(of: "\n", with: "\\n")
}

let args = CommandLine.arguments
guard args.count >= 3 else {
    fputs("Usage: face_group_cli <paths_txt> <output_lua> [--threshold 0.55]\n", stderr)
    exit(1)
}

let pathsFile = args[1]
let outLuaFile = args[2]
var simThreshold: Float = 0.83
if let tIdx = args.firstIndex(of: "--threshold"), tIdx + 1 < args.count, let val = Float(args[tIdx + 1]) {
    simThreshold = val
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
    try? "return { peopleCount = 0, groups = {}, photoLabels = {} }\n".write(toFile: outLuaFile, atomically: true, encoding: .utf8)
    exit(0)
}

// Compute folderChain per folder (mirrors user's original folder structure)
let folderPaths = paths.map { URL(fileURLWithPath: $0).deletingLastPathComponent().path }
let uniqueFolders = Array(Set(folderPaths)).sorted()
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
let dropCount: Int
if uniqueFolders.count == 1 {
    dropCount = max(0, commonLen - 1)
} else if commonLen >= 2 {
    let commonLast = splitFolders[0][commonLen - 1]
    let genericRoots: Set<String> = ["Desktop", "Pictures", "Documents", "Downloads", "Volumes", "Users"]
    dropCount = genericRoots.contains(commonLast) ? commonLen : (commonLen - 1)
} else {
    dropCount = 0
}

var folderToChain: [String: [String]] = [:]
for (idx, fp) in uniqueFolders.enumerated() {
    let comps = splitFolders[idx]
    let chain = Array(comps.dropFirst(min(dropCount, max(0, comps.count - 1))))
    folderToChain[fp] = chain.isEmpty ? [URL(fileURLWithPath: fp).lastPathComponent] : chain
}

// Step 1: Detect faces & extract face feature prints in parallel
var allFaces: [FaceInstance] = []
let faceLock = NSLock()
let sem = DispatchSemaphore(value: 6)
let group = DispatchGroup()
let queue = DispatchQueue(label: "ai.facegroup.queue", attributes: .concurrent)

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
            guard let img = loadThumbnail(url: url, maxPixelSize: 1024) else { return }
            let handler = VNImageRequestHandler(cgImage: img, options: [:])
            let faceReq = VNDetectFaceRectanglesRequest()
            try? handler.perform([faceReq])

            let validFaces = (faceReq.results ?? []).filter { f in
                let area = Double(f.boundingBox.width * f.boundingBox.height)
                return area >= 0.0025 && f.confidence >= 0.5
            }

            var localInstances: [FaceInstance] = []
            for (fIdx, f) in validFaces.enumerated() {
                guard let crop = cropFace(img, box: f.boundingBox, padRatio: 0.12) else { continue }
                let fpHandler = VNImageRequestHandler(cgImage: crop, options: [:])
                let fpReq = VNGenerateImageFeaturePrintRequest()
                try? fpHandler.perform([fpReq])
                if let fpObs = fpReq.results?.first as? VNFeaturePrintObservation {
                    let vec = extractFeatureVector(fpObs)
                    let area = Double(f.boundingBox.width * f.boundingBox.height)
                    localInstances.append(FaceInstance(photoIdx: i, faceIdxInPhoto: fIdx, featureVec: vec, area: area))
                }
            }

            if !localInstances.isEmpty {
                faceLock.lock()
                allFaces.append(contentsOf: localInstances)
                faceLock.unlock()
            }
        }
    }
}
group.wait()

// Sort faces deterministically by (photoIdx, faceIdxInPhoto)
allFaces.sort { a, b in
    if a.photoIdx != b.photoIdx { return a.photoIdx < b.photoIdx }
    return a.faceIdxInPhoto < b.faceIdxInPhoto
}

let fCount = allFaces.count
fputs("Detected \(fCount) faces across \(n) photos.\n", stderr)

// Step 2: Constrained Average-Linkage Agglomerative Clustering
// Cannot-Link constraint: two faces from the SAME photo can NEVER be in the same person cluster!
// First, compute pairwise similarity matrix between all faces (using concurrentPerform)
var simMatrix = [Float](repeating: 0, count: fCount * fCount)
if fCount > 1 {
    DispatchQueue.concurrentPerform(iterations: fCount) { i in
        let vi = allFaces[i].featureVec
        for j in (i + 1)..<fCount {
            let s = dotProduct(vi, allFaces[j].featureVec)
            simMatrix[i * fCount + j] = s
            simMatrix[j * fCount + i] = s
        }
    }
}

// Print diagnostic similarity percentiles to stderr (for calibration)
if fCount > 1 {
    var samePhotoSims: [Float] = []
    var diffPhotoSims: [Float] = []
    for i in 0..<fCount {
        for j in (i + 1)..<fCount {
            let s = simMatrix[i * fCount + j]
            if allFaces[i].photoIdx == allFaces[j].photoIdx {
                samePhotoSims.append(s)
            } else {
                diffPhotoSims.append(s)
            }
        }
    }
    samePhotoSims.sort()
    diffPhotoSims.sort()
    if !samePhotoSims.isEmpty {
        fputs("Cannot-link (different people in same photo) sim: min=\(samePhotoSims.first!) med=\(samePhotoSims[samePhotoSims.count/2]) max=\(samePhotoSims.last!)\n", stderr)
    }
    if !diffPhotoSims.isEmpty {
        fputs("All-pair sim percentiles (10/25/50/75/90/99): \(diffPhotoSims[diffPhotoSims.count/10]) / \(diffPhotoSims[diffPhotoSims.count/4]) / \(diffPhotoSims[diffPhotoSims.count/2]) / \(diffPhotoSims[3*diffPhotoSims.count/4]) / \(diffPhotoSims[9*diffPhotoSims.count/10]) / \(diffPhotoSims[99*diffPhotoSims.count/100])\n", stderr)
    }
}

// Auto-calibrate threshold if we have cannot-link pairs (multi-person shots)!
// Any two faces in the SAME photo are guaranteed different people, so threshold should be above their 85th percentile.
var effectiveThreshold = simThreshold
if fCount > 1 {
    var samePhotoSims: [Float] = []
    for i in 0..<fCount {
        for j in (i + 1)..<fCount {
            if allFaces[i].photoIdx == allFaces[j].photoIdx {
                samePhotoSims.append(simMatrix[i * fCount + j])
            }
        }
    }
    if samePhotoSims.count >= 5 {
        samePhotoSims.sort()
        let p70 = samePhotoSims[Int(Double(samePhotoSims.count - 1) * 0.70)]
        // Keep threshold cleanly above median different-person similarity
        let suggested = min(0.86, max(simThreshold, p70 + 0.015))
        fputs("Auto-calibrated threshold from \(samePhotoSims.count) multi-person shots: p70=\(p70) -> threshold=\(suggested)\n", stderr)
        effectiveThreshold = suggested
    }
}

struct Cluster {
    var members: [Int]
    var photoSet: Set<Int>
    var centroid: [Float]
}

var clusters: [Cluster] = (0..<fCount).map { i in
    Cluster(members: [i], photoSet: [allFaces[i].photoIdx], centroid: allFaces[i].featureVec)
}

func normalize(_ v: [Float]) -> [Float] {
    var normSq: Float = 0
    for x in v { normSq += x * x }
    let norm = sqrt(normSq)
    guard norm > 0 else { return v }
    return v.map { $0 / norm }
}

func mergeCentroids(_ c1: Cluster, _ c2: Cluster) -> [Float] {
    let w1 = Float(c1.members.count)
    let w2 = Float(c2.members.count)
    let dim = c1.centroid.count
    var out = [Float](repeating: 0, count: dim)
    for k in 0..<dim {
        out[k] = c1.centroid[k] * w1 + c2.centroid[k] * w2
    }
    return normalize(out)
}

// Iteratively merge the most similar valid pair of clusters (centroid cosine >= effectiveThreshold and disjoint photoSet)
while clusters.count > 1 {
    var bestI = -1
    var bestJ = -1
    var bestSim: Float = -1.0

    let cCount = clusters.count
    for i in 0..<cCount {
        for j in (i + 1)..<cCount {
            // Cannot-Link check: cannot share any photo!
            if !clusters[i].photoSet.isDisjoint(with: clusters[j].photoSet) {
                continue
            }
            let s = dotProduct(clusters[i].centroid, clusters[j].centroid)
            if s > bestSim {
                bestSim = s
                bestI = i
                bestJ = j
            }
        }
    }

    if bestI < 0 || bestSim < effectiveThreshold {
        break
    }

    // Merge bestJ into bestI
    let mergedCentroid = mergeCentroids(clusters[bestI], clusters[bestJ])
    clusters[bestI].members.append(contentsOf: clusters[bestJ].members)
    clusters[bestI].photoSet.formUnion(clusters[bestJ].photoSet)
    clusters[bestI].centroid = mergedCentroid
    clusters.remove(at: bestJ)
}

// Sort clusters by size descending (most frequent person = A, second = B, third = C, ...)
clusters.sort { a, b in
    if a.members.count != b.members.count { return a.members.count > b.members.count }
    return (a.members.min() ?? 0) < (b.members.min() ?? 0)
}

// Attach tiny outlier clusters (e.g. tilted/blurry shots of an existing person) to their closest non-conflicting major cluster
var finalClusters = clusters
if finalClusters.count > 1 {
    let minMajorSize = max(3, fCount / 25)
    var idx = finalClusters.count - 1
    while idx >= 0 {
        if finalClusters[idx].members.count < minMajorSize {
            var bestTarget = -1
            var bestS: Float = -1
            for t in 0..<finalClusters.count where t != idx && finalClusters[t].members.count >= minMajorSize {
                if !finalClusters[t].photoSet.isDisjoint(with: finalClusters[idx].photoSet) { continue }
                let s = dotProduct(finalClusters[t].centroid, finalClusters[idx].centroid)
                if s > bestS {
                    bestS = s
                    bestTarget = t
                }
            }
            if bestTarget >= 0 && bestS >= (effectiveThreshold - 0.11) {
                finalClusters[bestTarget].members.append(contentsOf: finalClusters[idx].members)
                finalClusters[bestTarget].photoSet.formUnion(finalClusters[idx].photoSet)
                finalClusters[bestTarget].centroid = mergeCentroids(finalClusters[bestTarget], finalClusters[idx])
                finalClusters.remove(at: idx)
            }
        }
        idx -= 1
    }
}

finalClusters.sort { $0.members.count > $1.members.count }

fputs("Final person clusters: \(finalClusters.count)\n", stderr)
for (idx, c) in finalClusters.enumerated() {
    fputs("  Person \(personLabel(for: idx)): \(c.members.count) faces\n", stderr)
}

// Map each photoIdx -> sorted set of person labels (e.g. ["A"], ["B"], ["A", "B"])
var photoPersonSets = [Set<Int>](repeating: [], count: n)
for (cIdx, c) in finalClusters.enumerated() {
    for fIdx in c.members {
        let pIdx = allFaces[fIdx].photoIdx
        photoPersonSets[pIdx].insert(cIdx)
    }
}

// Group photos by (folderPath, comboKey) so each folder keeps its own structure!
struct PersonGroupOut {
    let folderChain: [String]
    let groupName: String
    let labels: [String]
    let photoPaths: [String]
}

var groupsByFolderAndCombo: [String: [Int]] = [:]
var groupMeta: [String: ([String], String, [String])] = [:]

for i in 0..<n {
    let fp = folderPaths[i]
    let chain = folderToChain[fp] ?? [URL(fileURLWithPath: fp).lastPathComponent]
    let sortedIds = photoPersonSets[i].sorted()
    let labels = sortedIds.map { personLabel(for: $0) }
    let comboName = labels.isEmpty ? "未偵測到人臉" : labels.joined(separator: ",")
    let key = fp + "||" + comboName
    groupsByFolderAndCombo[key, default: []].append(i)
    if groupMeta[key] == nil {
        groupMeta[key] = (chain, comboName, labels)
    }
}

// Sort output groups nicely: by folderPath, then by number of people (1 -> 2 -> 3), then alphabetically (A, B, A,B, B,C, A,B,C)
let sortedKeys = groupsByFolderAndCombo.keys.sorted { k1, k2 in
    let m1 = groupMeta[k1]!, m2 = groupMeta[k2]!
    let f1 = m1.0.joined(separator: "/"), f2 = m2.0.joined(separator: "/")
    if f1 != f2 { return f1 < f2 }
    if m1.2.isEmpty != m2.2.isEmpty { return !m1.2.isEmpty }
    if m1.2.count != m2.2.count { return m1.2.count < m2.2.count }
    return m1.1 < m2.1
}

// Output Lua table
var lines: [String] = ["return {"]
lines.append("    peopleCount = \(finalClusters.count),")
lines.append("    groups = {")
for key in sortedKeys {
    let (chain, comboName, labels) = groupMeta[key]!
    let indices = groupsByFolderAndCombo[key]!
    let chainLua = chain.map { "\"\(luaEscape($0))\"" }.joined(separator: ", ")
    let labelsLua = labels.map { "\"\(luaEscape($0))\"" }.joined(separator: ", ")
    let pathsLua = indices.map { "\"\(luaEscape(paths[$0]))\"" }.joined(separator: ", ")
    lines.append("        { name = \"\(luaEscape(comboName))\", folderChain = { \(chainLua) }, labels = { \(labelsLua) }, paths = { \(pathsLua) } },")
}
lines.append("    },")
lines.append("}")

do {
    try (lines.joined(separator: "\n") + "\n").write(toFile: outLuaFile, atomically: true, encoding: .utf8)
} catch {
    fputs("Failed to write output Lua: \(error)\n", stderr)
    exit(1)
}
