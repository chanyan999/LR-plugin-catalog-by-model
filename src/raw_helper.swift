import Foundation
import Vision
import ImageIO
import CoreImage
import CoreGraphics
import UniformTypeIdentifiers

struct DecodedItem: Codable {
    let inputPath: String
    let imagePath: String
    let maskPath: String?
    let exifOrientation: Int
    let width: Int
    let height: Int
}

func readExifOrientation(from props: CFDictionary?) -> Int {
    guard let dict = props as? [CFString: Any] else { return 1 }
    if let n = dict[kCGImagePropertyOrientation] as? Int { return n }
    if let n = dict[kCGImagePropertyOrientation] as? NSNumber { return n.intValue }
    if let tiff = dict[kCGImagePropertyTIFFDictionary] as? [CFString: Any],
       let n = tiff[kCGImagePropertyTIFFOrientation] as? NSNumber {
        return n.intValue
    }
    return 1
}

func saveJPEG(_ img: CGImage, to url: URL, quality: CGFloat = 0.92) -> Bool {
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { return false }
    CGImageDestinationAddImage(dest, img, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
    return CGImageDestinationFinalize(dest)
}

func saveGrayPNG(_ buffer: [UInt8], width: Int, height: Int, to url: URL) -> Bool {
    let cs = CGColorSpaceCreateDeviceGray()
    let data = Data(buffer)
    guard let provider = CGDataProvider(data: data as CFData),
          let cg = CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8,
            bytesPerRow: width, space: cs, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
          ),
          let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        return false
    }
    CGImageDestinationAddImage(dest, cg, nil)
    return CGImageDestinationFinalize(dest)
}

func extractPersonMaskPNG(cgImg: CGImage, to url: URL) -> Bool {
    let handler = VNImageRequestHandler(cgImage: cgImg, options: [:])
    let req = VNGeneratePersonSegmentationRequest()
    req.qualityLevel = .accurate
    req.outputPixelFormat = kCVPixelFormatType_OneComponent8
    do {
        try handler.perform([req])
    } catch {
        return false
    }
    guard let pb = req.results?.first?.pixelBuffer else { return false }
    CVPixelBufferLockBaseAddress(pb, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
    let mw = CVPixelBufferGetWidth(pb)
    let mh = CVPixelBufferGetHeight(pb)
    let bpr = CVPixelBufferGetBytesPerRow(pb)
    guard let base = CVPixelBufferGetBaseAddress(pb)?.assumingMemoryBound(to: UInt8.self) else { return false }
    var out = [UInt8](repeating: 0, count: mw * mh)
    for y in 0..<mh {
        memcpy(&out[y * mw], base.advanced(by: y * bpr), mw)
    }
    return saveGrayPNG(out, width: mw, height: mh, to: url)
}

let args = CommandLine.arguments
guard args.count >= 4 else {
    fputs("Usage: raw_helper <paths_txt> <out_dir> <manifest_json> [--max-size 1600] [--person-mask] [--fast-preview] [--progress <file> --progress-range 0.0,0.25]\n", stderr)
    exit(1)
}

let pathsFile = args[1]
let outDir = URL(fileURLWithPath: args[2])
let manifestPath = args[3]
var maxSize = 1600
if let idx = args.firstIndex(of: "--max-size"), idx + 1 < args.count, let v = Int(args[idx + 1]) {
    maxSize = v
}
let needPersonMask = args.contains("--person-mask")
let fastPreview = args.contains("--fast-preview")
let rawSensorMode = args.contains("--raw-sensor")
let sharedCIContext = CIContext(options: [.useSoftwareRenderer: false])
var progressFile: String? = nil
if let idx = args.firstIndex(of: "--progress"), idx + 1 < args.count {
    progressFile = args[idx + 1]
}
var progStart = 0.0, progEnd = 1.0
if let idx = args.firstIndex(of: "--progress-range"), idx + 1 < args.count {
    let parts = args[idx + 1].split(separator: ",")
    if parts.count == 2, let a = Double(parts[0]), let b = Double(parts[1]) {
        progStart = a; progEnd = b
    }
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

try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

guard let content = try? String(contentsOfFile: pathsFile, encoding: .utf8) else {
    fputs("Failed to read paths file\n", stderr)
    exit(1)
}

let paths = content
    .components(separatedBy: .newlines)
    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    .filter { !$0.isEmpty }

let totalPaths = max(1, paths.count)
var completedCount = 0
writeProgress(progStart, String(format: "正在讀取 RAW 預覽圖：0 / %d 張...", paths.count))

var items = [DecodedItem?](repeating: nil, count: paths.count)
let lock = NSLock()
let sem = DispatchSemaphore(value: fastPreview ? 8 : 6)
let group = DispatchGroup()
let queue = DispatchQueue(label: "raw.helper.queue", attributes: .concurrent)

for i in 0..<paths.count {
    sem.wait()
    group.enter()
    queue.async {
        defer { sem.signal(); group.leave() }
        autoreleasepool {
            let url = URL(fileURLWithPath: paths[i])
            guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else {
                lock.lock(); completedCount += 1; lock.unlock()
                return
            }
            let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil)
            let orient = readExifOrientation(from: props)

            var cg: CGImage? = nil
            if rawSensorMode,
               UTType(filenameExtension: url.pathExtension)?.conforms(to: .rawImage) == true,
               let rf = CIRAWFilter(imageURL: url) {
                let nat = rf.nativeSize
                let maxNat = max(nat.width, nat.height)
                if maxNat > 0 {
                    // Disable embedded lens distortion correction so pixel coords match
                    // Adobe Lightroom Classic's pre-Lens-Profile RAW sensor mask space 1:1.
                    rf.isLensCorrectionEnabled = false
                    rf.scaleFactor = Float(min(1.0, Double(maxSize) / Double(maxNat)))
                    if let ciOut = rf.outputImage {
                        cg = sharedCIContext.createCGImage(ciOut, from: ciOut.extent)
                    }
                }
            }
            if cg == nil && fastPreview {
                let fastOpts: [CFString: Any] = [
                    kCGImageSourceCreateThumbnailFromImageIfAbsent: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: maxSize
                ]
                cg = CGImageSourceCreateThumbnailAtIndex(src, 0, fastOpts as CFDictionary)
            }
            if cg == nil {
                let opts: [CFString: Any] = [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: maxSize
                ]
                cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
            }
            guard let finalCG = cg else {
                lock.lock(); completedCount += 1; lock.unlock()
                return
            }

            let imgURL = outDir.appendingPathComponent(String(format: "img_%05d.jpg", i))
            guard saveJPEG(finalCG, to: imgURL, quality: fastPreview ? 0.88 : 0.93) else {
                lock.lock(); completedCount += 1; lock.unlock()
                return
            }

            var maskPathStr: String? = nil
            if needPersonMask {
                let maskURL = outDir.appendingPathComponent(String(format: "mask_%05d.png", i))
                if extractPersonMaskPNG(cgImg: finalCG, to: maskURL) {
                    maskPathStr = maskURL.path
                }
            }

            let item = DecodedItem(
                inputPath: paths[i],
                imagePath: imgURL.path,
                maskPath: maskPathStr,
                exifOrientation: orient,
                width: finalCG.width,
                height: finalCG.height
            )
            lock.lock()
            items[i] = item
            completedCount += 1
            let done = completedCount
            let shouldReport = (done == paths.count) || (done % max(1, min(10, totalPaths / 20)) == 0)
            if shouldReport {
                let frac = progStart + (progEnd - progStart) * (Double(done) / Double(totalPaths))
                let label = needPersonMask
                    ? String(format: "解碼 RAW 與人像分割：%d / %d 張", done, paths.count)
                    : String(format: "步驟 1/4：讀取 RAW 預覽圖 %d / %d 張", done, paths.count)
                writeProgress(frac, label)
            }
            lock.unlock()
        }
    }
}
group.wait()

let validItems = items.compactMap { $0 }
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted]
let data = try encoder.encode(validItems)
try data.write(to: URL(fileURLWithPath: manifestPath))
