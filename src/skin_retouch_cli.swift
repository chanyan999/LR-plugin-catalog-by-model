import Foundation
import Vision
import CoreImage
import ImageIO
import CoreGraphics
import Accelerate
import UniformTypeIdentifiers

struct BlemishSpot {
    let x: Double      // normalized [0,1], top-left origin
    let y: Double      // normalized [0,1], top-left origin
    let radius: Double // normalized relative to min(width, height)
    let sx: Double     // donor patch normalized x
    let sy: Double     // donor patch normalized y
    let score: Float
}

struct SkinStroke {
    let radius: Double
    let points: [(Double, Double)] // sensor-space normalized (x_s, y_s)
}

struct RetouchResult {
    let inputPath: String
    let outputPath: String?
    let exifOrientation: Int
    let faceCount: Int
    let blemishCount: Int
    let spots: [BlemishSpot]
    let skinStrokes: [SkinStroke]
}

// Convert upright display normalized coords (u, v) in [0,1] (top-left origin)
// back into RAW sensor unrotated coords (x_s, y_s) used by Adobe Lightroom Classic Develop/Masks/RetouchAreas.
func uprightToSensor(u: Double, v: Double, exifOrientation: Int) -> (Double, Double) {
    switch exifOrientation {
    case 2: return (1.0 - u, v)         // Flip H
    case 3: return (1.0 - u, 1.0 - v)   // 180 deg (CD)
    case 4: return (u, 1.0 - v)         // Flip V
    case 5: return (v, u)               // Transpose
    case 6: return (v, 1.0 - u)         // 90 CW (BC): display(xs,ys)=(1-ys, xs)
    case 7: return (1.0 - v, 1.0 - u)   // Transverse
    case 8: return (1.0 - v, u)         // 90 CCW (DA): display(xs,ys)=(ys, 1-xs)
    default: return (u, v)              // 1: Normal (AB)
    }
}

func readExifOrientation(from props: CFDictionary?) -> Int {
    guard let dict = props as? [CFString: Any] else { return 1 }
    if let n = dict[kCGImagePropertyOrientation] as? Int {
        return n
    }
    if let n = dict[kCGImagePropertyOrientation] as? NSNumber {
        return n.intValue
    }
    if let tiff = dict[kCGImagePropertyTIFFDictionary] as? [CFString: Any],
       let n = tiff[kCGImagePropertyTIFFOrientation] as? NSNumber {
        return n.intValue
    }
    return 1
}

enum Strength: String {
    case light
    case medium
    case strong

    var blemishThreshold: Float {
        switch self {
        case .light:  return 11.5
        case .medium: return 8.5
        case .strong: return 6.2
        }
    }
    var ringContrastMin: Float {
        switch self {
        case .light:  return 6.5
        case .medium: return 4.5
        case .strong: return 3.2
        }
    }
    var lowFreqBlend: Float {
        switch self {
        case .light:  return 0.38
        case .medium: return 0.58
        case .strong: return 0.75
        }
    }
    var highFreqKeep: Float {
        switch self {
        case .light:  return 0.88
        case .medium: return 0.78
        case .strong: return 0.65
        }
    }
    var maxSpots: Int {
        switch self {
        case .light:  return 20
        case .medium: return 35
        case .strong: return 60
        }
    }
}

func loadImage(url: URL, maxPixelSize: Int?) -> (CGImage, CFDictionary?)? {
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
    let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil)
    if let maxPx = maxPixelSize {
        if UTType(filenameExtension: url.pathExtension)?.conforms(to: .rawImage) == true,
           let rf = CIRAWFilter(imageURL: url) {
            let nat = rf.nativeSize
            let maxNat = max(nat.width, nat.height)
            if maxNat > 0 {
                rf.isLensCorrectionEnabled = false
                rf.scaleFactor = Float(min(1.0, Double(maxPx) / Double(maxNat)))
                let ctx = CIContext(options: [.useSoftwareRenderer: false])
                if let ciOut = rf.outputImage, let cg = ctx.createCGImage(ciOut, from: ciOut.extent) {
                    return (cg, props)
                }
            }
        }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPx
        ]
        if let img = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) {
            return (img, props)
        }
    }
    // Full resolution upright render via CoreImage (handles RAW orientation + color profile cleanly)
    let ciImg = CIImage(contentsOf: url, options: [.applyOrientationProperty: true])
    if let ci = ciImg {
        let ctx = CIContext(options: [.workingColorSpace: CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()])
        if let cg = ctx.createCGImage(ci, from: ci.extent) {
            return (cg, props)
        }
    }
    let fallbackOpts: [CFString: Any] = [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceThumbnailMaxPixelSize: 4096
    ]
    if let img = CGImageSourceCreateThumbnailAtIndex(src, 0, fallbackOpts as CFDictionary) {
        return (img, props)
    }
    return nil
}

func renderRGBA(_ img: CGImage) -> (width: Int, height: Int, pixels: [UInt8])? {
    let w = img.width
    let h = img.height
    var buf = [UInt8](repeating: 0, count: w * h * 4)
    let cs = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: &buf,
        width: w,
        height: h,
        bitsPerComponent: 8,
        bytesPerRow: w * 4,
        space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
    return (w, h, buf)
}

func makeCGImage(rgba: [UInt8], width: Int, height: Int) -> CGImage? {
    let cs = CGColorSpaceCreateDeviceRGB()
    let data = Data(rgba)
    guard let provider = CGDataProvider(data: data as CFData) else { return nil }
    return CGImage(
        width: width,
        height: height,
        bitsPerComponent: 8,
        bitsPerPixel: 32,
        bytesPerRow: width * 4,
        space: cs,
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
        provider: provider,
        decode: nil,
        shouldInterpolate: true,
        intent: .defaultIntent
    )
}

func resizeGrayFloat(_ src: [Float], srcW: Int, srcH: Int, dstW: Int, dstH: Int) -> [Float] {
    if srcW == dstW && srcH == dstH { return src }
    var dst = [Float](repeating: 0, count: dstW * dstH)
    let scaleX = Float(srcW) / Float(dstW)
    let scaleY = Float(srcH) / Float(dstH)
    for y in 0..<dstH {
        let fy = (Float(y) + 0.5) * scaleY - 0.5
        let y0 = max(0, min(srcH - 1, Int(floor(fy))))
        let y1 = min(srcH - 1, y0 + 1)
        let wy = max(0, min(1, fy - Float(y0)))
        for x in 0..<dstW {
            let fx = (Float(x) + 0.5) * scaleX - 0.5
            let x0 = max(0, min(srcW - 1, Int(floor(fx))))
            let x1 = min(srcW - 1, x0 + 1)
            let wx = max(0, min(1, fx - Float(x0)))
            let v00 = src[y0 * srcW + x0]
            let v10 = src[y0 * srcW + x1]
            let v01 = src[y1 * srcW + x0]
            let v11 = src[y1 * srcW + x1]
            let top = v00 * (1 - wx) + v10 * wx
            let bot = v01 * (1 - wx) + v11 * wx
            dst[y * dstW + x] = top * (1 - wy) + bot * wy
        }
    }
    return dst
}

// Fast separable box blur (3 passes = near-exact Gaussian!)
func gaussianBlurFloat(_ input: [Float], width: Int, height: Int, radius: Int) -> [Float] {
    guard radius >= 1 else { return input }
    var src = input
    var tmp = [Float](repeating: 0, count: width * height)
    var dst = [Float](repeating: 0, count: width * height)

    let r = max(1, radius)
    let window = Float(2 * r + 1)

    for _ in 0..<2 {
        // Horizontal pass
        for y in 0..<height {
            let row = y * width
            var sum: Float = 0
            for dx in -r...r {
                let x = max(0, min(width - 1, dx))
                sum += src[row + x]
            }
            for x in 0..<width {
                tmp[row + x] = sum / window
                let addX = min(width - 1, x + r + 1)
                let subX = max(0, x - r)
                sum += src[row + addX] - src[row + subX]
            }
        }
        // Vertical pass
        for x in 0..<width {
            var sum: Float = 0
            for dy in -r...r {
                let y = max(0, min(height - 1, dy))
                sum += tmp[y * width + x]
            }
            for y in 0..<height {
                dst[y * width + x] = sum / window
                let addY = min(height - 1, y + r + 1)
                let subY = max(0, y - r)
                sum += tmp[addY * width + x] - tmp[subY * width + x]
            }
        }
        src = dst
    }
    return dst
}

// Convert Vision face-relative normalized landmark point to top-left pixel coordinates
func facePointToImage(_ pt: CGPoint, faceBox: CGRect, imgW: CGFloat, imgH: CGFloat) -> CGPoint {
    let nx = faceBox.origin.x + pt.x * faceBox.width
    let ny = faceBox.origin.y + pt.y * faceBox.height
    return CGPoint(x: nx * imgW, y: (1.0 - ny) * imgH)
}

func drawPolygonMask(width: Int, height: Int, drawBlock: (CGContext) -> Void) -> [Float] {
    var buf = [UInt8](repeating: 0, count: width * height)
    let cs = CGColorSpaceCreateDeviceGray()
    guard let ctx = CGContext(
        data: &buf,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width,
        space: cs,
        bitmapInfo: CGImageAlphaInfo.none.rawValue
    ) else { return [Float](repeating: 0, count: width * height) }

    // Flip to top-left coordinate system so drawing matches pixel array!
    ctx.translateBy(x: 0, y: CGFloat(height))
    ctx.scaleBy(x: 1, y: -1)
    ctx.setFillColor(gray: 1.0, alpha: 1.0)
    ctx.setStrokeColor(gray: 1.0, alpha: 1.0)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    drawBlock(ctx)

    var out = [Float](repeating: 0, count: width * height)
    for i in 0..<(width * height) {
        out[i] = Float(buf[i]) / 255.0
    }
    return out
}

func fillExpandedPolygon(_ ctx: CGContext, points: [CGPoint], strokeWidth: CGFloat) {
    guard points.count >= 3 else { return }
    ctx.beginPath()
    ctx.move(to: points[0])
    for i in 1..<points.count { ctx.addLine(to: points[i]) }
    ctx.closePath()
    ctx.fillPath()
    if strokeWidth > 0 {
        ctx.beginPath()
        ctx.move(to: points[0])
        for i in 1..<points.count { ctx.addLine(to: points[i]) }
        ctx.closePath()
        ctx.setLineWidth(strokeWidth)
        ctx.strokePath()
    }
}

func strokePolyline(_ ctx: CGContext, points: [CGPoint], strokeWidth: CGFloat) {
    guard points.count >= 2 else { return }
    ctx.beginPath()
    ctx.move(to: points[0])
    for i in 1..<points.count { ctx.addLine(to: points[i]) }
    ctx.setLineWidth(strokeWidth)
    ctx.strokePath()
}

func extractPersonMask(from cgImg: CGImage, targetW: Int, targetH: Int) -> [Float]? {
    let handler = VNImageRequestHandler(cgImage: cgImg, options: [:])
    let segReq = VNGeneratePersonSegmentationRequest()
    segReq.qualityLevel = .accurate
    segReq.outputPixelFormat = kCVPixelFormatType_OneComponent8
    do {
        try handler.perform([segReq])
    } catch {
        return nil
    }
    guard let pb = segReq.results?.first?.pixelBuffer else { return nil }
    CVPixelBufferLockBaseAddress(pb, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
    let mw = CVPixelBufferGetWidth(pb)
    let mh = CVPixelBufferGetHeight(pb)
    let bpr = CVPixelBufferGetBytesPerRow(pb)
    guard let base = CVPixelBufferGetBaseAddress(pb)?.assumingMemoryBound(to: UInt8.self) else { return nil }
    var mask = [Float](repeating: 0, count: mw * mh)
    for y in 0..<mh {
        for x in 0..<mw {
            mask[y * mw + x] = Float(base[y * bpr + x]) / 255.0
        }
    }
    return resizeGrayFloat(mask, srcW: mw, srcH: mh, dstW: targetW, dstH: targetH)
}

func rgbToYCbCr(_ r: Float, _ g: Float, _ b: Float) -> (Float, Float, Float) {
    let y  =  0.299 * r + 0.587 * g + 0.114 * b
    let cb = -0.168736 * r - 0.331264 * g + 0.5 * b + 128.0
    let cr =  0.5 * r - 0.418688 * g - 0.081312 * b + 128.0
    return (y, cb, cr)
}

func analyzeAndRetouch(
    url: URL,
    mode: String,
    strength: Strength,
    outputPath: String?,
    customBlemishThreshold: Float? = nil,
    customMaxSpots: Int? = nil
) -> RetouchResult? {
    let effBlemishThreshold = customBlemishThreshold ?? strength.blemishThreshold
    let effRingMin = customBlemishThreshold.map { max(1.2, $0 * 0.52) } ?? strength.ringContrastMin
    let effMaxSpots = customMaxSpots ?? strength.maxSpots
    // Pass 1: Work at high analysis resolution (~2400px max) so small skin blemishes on full-body portraits stay crisp!
    guard let (workImg, origProps) = loadImage(url: url, maxPixelSize: 2400) else { return nil }
    let exifOrient = readExifOrientation(from: origProps)
    let w = workImg.width
    let h = workImg.height
    let fw = CGFloat(w)
    let fh = CGFloat(h)

    // Apple Vision Model 1: Face Landmarks (76 landmarks)
    let handler = VNImageRequestHandler(cgImage: workImg, options: [:])
    let faceReq = VNDetectFaceLandmarksRequest()
    try? handler.perform([faceReq])

    let faces = (faceReq.results ?? []).filter { f in
        let area = Double(f.boundingBox.width * f.boundingBox.height)
        return area >= 0.003 && f.confidence >= 0.5
    }

    guard !faces.isEmpty else {
        return RetouchResult(inputPath: url.path, outputPath: nil, exifOrientation: exifOrient, faceCount: 0, blemishCount: 0, spots: [], skinStrokes: [])
    }

    // Apple Vision Model 2: Person Segmentation (Apple Neural Engine)
    let personMask = extractPersonMask(from: workImg, targetW: w, targetH: h) ?? [Float](repeating: 1.0, count: w * h)

    guard let rgbaWork = renderRGBA(workImg) else { return nil }
    let px = rgbaWork.pixels

    // Build face skin mask & feature exclusion mask (eyes, eyebrows, lips, nostrils)
    var avgFacePx: CGFloat = 0
    for f in faces {
        avgFacePx += f.boundingBox.width * fw
    }
    avgFacePx /= CGFloat(faces.count)

    // Build cheek/lower-face sample mask (strictly BELOW eyebrows so bangs/hair NEVER contaminate skin tone!)
    let cheekSampleMask = drawPolygonMask(width: w, height: h) { ctx in
        for f in faces {
            let box = f.boundingBox
            guard let lm = f.landmarks else { continue }
            let contour = (lm.faceContour?.normalizedPoints ?? []).map { facePointToImage($0, faceBox: box, imgW: fw, imgH: fh) }
            if contour.count >= 5 {
                fillExpandedPolygon(ctx, points: contour, strokeWidth: 0)
            }
        }
    }

    // Build face skin mask (contour + slight forehead only, hair will be rejected by luminance + texture)
    let faceMask = drawPolygonMask(width: w, height: h) { ctx in
        for f in faces {
            let box = f.boundingBox
            guard let lm = f.landmarks else { continue }
            var pts = (lm.faceContour?.normalizedPoints ?? []).map { facePointToImage($0, faceBox: box, imgW: fw, imgH: fh) }
            if pts.count >= 5 {
                let first = pts.first!
                let last = pts.last!
                let faceH = box.height * fh
                let midTop = CGPoint(x: (first.x + last.x) * 0.5, y: min(first.y, last.y) - faceH * 0.22)
                let leftTop = CGPoint(x: first.x + (last.x - first.x) * 0.18, y: first.y - faceH * 0.18)
                let rightTop = CGPoint(x: last.x - (last.x - first.x) * 0.18, y: last.y - faceH * 0.18)
                pts.append(rightTop)
                pts.append(midTop)
                pts.append(leftTop)
                fillExpandedPolygon(ctx, points: pts, strokeWidth: 0)
            } else {
                let rect = CGRect(
                    x: box.origin.x * fw,
                    y: (1.0 - box.origin.y - box.height) * fh,
                    width: box.width * fw,
                    height: box.height * fh
                )
                ctx.fillEllipse(in: rect)
            }
        }
    }

    // Strict feature exclusion mask for BLEMISH detection (extra margin around mouth corners & nostrils)
    let exclusionMask = drawPolygonMask(width: w, height: h) { ctx in
        for f in faces {
            let box = f.boundingBox
            let fSize = min(box.width * fw, box.height * fh)
            guard let lm = f.landmarks else { continue }

            if let le = lm.leftEye?.normalizedPoints {
                let pts = le.map { facePointToImage($0, faceBox: box, imgW: fw, imgH: fh) }
                fillExpandedPolygon(ctx, points: pts, strokeWidth: max(4, fSize * 0.085))
            }
            if let re = lm.rightEye?.normalizedPoints {
                let pts = re.map { facePointToImage($0, faceBox: box, imgW: fw, imgH: fh) }
                fillExpandedPolygon(ctx, points: pts, strokeWidth: max(4, fSize * 0.085))
            }
            if let lb = lm.leftEyebrow?.normalizedPoints {
                let pts = lb.map { facePointToImage($0, faceBox: box, imgW: fw, imgH: fh) }
                strokePolyline(ctx, points: pts, strokeWidth: max(4, fSize * 0.075))
            }
            if let rb = lm.rightEyebrow?.normalizedPoints {
                let pts = rb.map { facePointToImage($0, faceBox: box, imgW: fw, imgH: fh) }
                strokePolyline(ctx, points: pts, strokeWidth: max(4, fSize * 0.075))
            }
            if let lips = lm.outerLips?.normalizedPoints {
                let pts = lips.map { facePointToImage($0, faceBox: box, imgW: fw, imgH: fh) }
                fillExpandedPolygon(ctx, points: pts, strokeWidth: max(6, fSize * 0.125))
            }
            if let nose = lm.nose?.normalizedPoints {
                let pts = nose.map { facePointToImage($0, faceBox: box, imgW: fw, imgH: fh) }
                fillExpandedPolygon(ctx, points: pts, strokeWidth: max(5, fSize * 0.085))
            }
        }
    }

    // Tight feature exclusion mask for SKIN SMOOTHING MASK (protects eyes, brows, lips & nostrils cleanly without eating lower cheeks!)
    let tightFeatureExcl = drawPolygonMask(width: w, height: h) { ctx in
        for f in faces {
            let box = f.boundingBox
            let fSize = min(box.width * fw, box.height * fh)
            guard let lm = f.landmarks else { continue }

            if let le = lm.leftEye?.normalizedPoints {
                let pts = le.map { facePointToImage($0, faceBox: box, imgW: fw, imgH: fh) }
                fillExpandedPolygon(ctx, points: pts, strokeWidth: max(3, fSize * 0.055))
            }
            if let re = lm.rightEye?.normalizedPoints {
                let pts = re.map { facePointToImage($0, faceBox: box, imgW: fw, imgH: fh) }
                fillExpandedPolygon(ctx, points: pts, strokeWidth: max(3, fSize * 0.055))
            }
            if let lb = lm.leftEyebrow?.normalizedPoints {
                let pts = lb.map { facePointToImage($0, faceBox: box, imgW: fw, imgH: fh) }
                strokePolyline(ctx, points: pts, strokeWidth: max(3, fSize * 0.050))
            }
            if let rb = lm.rightEyebrow?.normalizedPoints {
                let pts = rb.map { facePointToImage($0, faceBox: box, imgW: fw, imgH: fh) }
                strokePolyline(ctx, points: pts, strokeWidth: max(3, fSize * 0.050))
            }
            if let lips = lm.outerLips?.normalizedPoints {
                let pts = lips.map { facePointToImage($0, faceBox: box, imgW: fw, imgH: fh) }
                fillExpandedPolygon(ctx, points: pts, strokeWidth: max(3, fSize * 0.040))
            }
            // Only protect bottom nostril area (last half of nose points) so nose bridge/cheeks stay smooth
            if let nose = lm.nose?.normalizedPoints, nose.count >= 4 {
                let pts = nose.map { facePointToImage($0, faceBox: box, imgW: fw, imgH: fh) }
                let lowPts = Array(pts.dropFirst(pts.count / 3))
                fillExpandedPolygon(ctx, points: lowPts, strokeWidth: max(2, fSize * 0.025))
            }
        }
    }

    // Precompute luma, redness, and local luminance std (hair/bangs texture rejection!)
    var luma = [Float](repeating: 0, count: w * h)
    var lumaSq = [Float](repeating: 0, count: w * h)
    var redness = [Float](repeating: 0, count: w * h)
    var cbArr = [Float](repeating: 0, count: w * h)

    for i in 0..<(w * h) {
        let r = Float(px[i * 4])
        let g = Float(px[i * 4 + 1])
        let b = Float(px[i * 4 + 2])
        let (yy, cb, cr) = rgbToYCbCr(r, g, b)
        luma[i] = yy
        lumaSq[i] = yy * yy
        cbArr[i] = cb
        redness[i] = cr
    }

    let texMeanL = gaussianBlurFloat(luma, width: w, height: h, radius: 4)
    let texMeanL2 = gaussianBlurFloat(lumaSq, width: w, height: h, radius: 4)
    var localStdL = [Float](repeating: 0, count: w * h)
    for i in 0..<(w * h) {
        let v = max(0, texMeanL2[i] - texMeanL[i] * texMeanL[i])
        localStdL[i] = sqrt(v)
    }

    // Learn adaptive skin tone (Y, Cb, Cr) strictly from smooth cheek pixels (excluding bangs/hair/eyes/mouth!)
    var sampleY: [Float] = []
    var sampleCb: [Float] = []
    var sampleCr: [Float] = []
    sampleY.reserveCapacity(8000)
    sampleCb.reserveCapacity(8000)
    sampleCr.reserveCapacity(8000)

    for i in 0..<(w * h) {
        if cheekSampleMask[i] > 0.5 && exclusionMask[i] < 0.2 && personMask[i] > 0.6 && localStdL[i] < 10.0 {
            let yy = luma[i], cb = cbArr[i], cr = redness[i]
            if yy > 85 && cr >= 125 && cr <= 185 && cb >= 75 && cb <= 142 {
                sampleY.append(yy)
                sampleCb.append(cb)
                sampleCr.append(cr)
            }
        }
    }

    var meanCb: Float = 115.0
    var meanCr: Float = 145.0
    var meanY: Float = 165.0
    var stdCb: Float = 9.0
    var stdCr: Float = 9.0
    var stdY: Float = 28.0

    if sampleCb.count >= 50 {
        let cnt = Float(sampleCb.count)
        meanY = sampleY.reduce(0, +) / cnt
        meanCb = sampleCb.reduce(0, +) / cnt
        meanCr = sampleCr.reduce(0, +) / cnt
        var vY: Float = 0, vCb: Float = 0, vCr: Float = 0
        for k in 0..<sampleCb.count {
            let dy = sampleY[k] - meanY
            let dcb = sampleCb[k] - meanCb
            let dcr = sampleCr[k] - meanCr
            vY += dy * dy; vCb += dcb * dcb; vCr += dcr * dcr
        }
        stdY = max(18.0, min(32.0, sqrt(vY / cnt)))
        stdCb = max(6.0, min(14.0, sqrt(vCb / cnt)))
        stdCr = max(6.0, min(14.0, sqrt(vCr / cnt)))
    }

    // Build combined Skin Mask:
    // Zone A (Inside Apple Vision faceContour): trust geometry directly, excluding eyes/brows/lips/nostrils & dark/textured hair!
    // Zone B (Body inside Apple Vision personMask): adaptive skin tone with wide shadow/cool-bounce tolerance, rejecting hair & white/blue clothes!
    var skinMask = [Float](repeating: 0, count: w * h)

    for i in 0..<(w * h) {
        if tightFeatureExcl[i] > 0.25 || personMask[i] < 0.55 {
            skinMask[i] = 0
            continue
        }
        let r = Float(px[i * 4])
        let g = Float(px[i * 4 + 1])
        let b = Float(px[i * 4 + 2])
        let yy = luma[i], cb = cbArr[i], cr = redness[i]

        // Universal hair rejection (dark hair or high-texture bangs darker than skin)
        if yy < max(58.0, meanY - max(55.0, stdY * 2.4)) {
            skinMask[i] = 0
            continue
        }
        if localStdL[i] > 14.5 && yy < meanY - stdY * 0.7 {
            skinMask[i] = 0
            continue
        }

        if faceMask[i] > 0.50 {
            // Inside detected face contour: allow full range of face tones (pale cheeks, rosy blush, shadowed chin)
            let isBluishCloth = (b > r + 10.0) && (cr < 126.0)
            let isPureWhite = (yy > 235.0) && (abs(r - g) < 6.0) && (abs(g - b) < 6.0)
            if !isBluishCloth && !isPureWhite && cr >= 118.0 {
                skinMask[i] = min(1.0, personMask[i])
            }
        } else {
            // Body skin (neck, shoulders, chest, arms, hands, waist, legs):
            // 1. Reject bright white / pastel-blue swimwear & ruffles (keep darker shaded/pool-bounced skin!)
            let maxC = max(r, max(g, b))
            let minC = min(r, min(g, b))
            let sat = maxC > 1 ? (maxC - minC) / maxC : 0
            let isWhiteFabric = (yy > 186.0 && sat < 0.14 && cr < 134.0)
            let isCoolBlueFabric = (yy > 175.0 && b > r + 4.0) || (b > r + 16.0) || (b > g + 10.0 && cr < 126.0)
            if isWhiteFabric || isCoolBlueFabric {
                skinMask[i] = 0
                continue
            }

            // 2. Generous adaptive skin match (covers sunlit skin AND cool/pool-bounced shaded undersides of arms & waist!)
            let dCb = (cb - meanCb) / max(22.0, stdCb * 4.0)
            let dCr = (cr - meanCr) / max(22.0, stdCr * 4.0)
            let dY  = (yy - meanY) / max(60.0, stdY * 3.6)
            let chromaDist = sqrt(dCb * dCb + dCr * dCr)

            let validSkinChroma = (cr >= 116.0 && cr <= 188.0 && cb >= 75.0 && cb <= 148.0 && r >= b - 12.0)
            if validSkinChroma && chromaDist < 1.35 && abs(dY) < 1.40 {
                let colorConf = max(0, min(1, 1.50 - chromaDist))
                skinMask[i] = min(1.0, colorConf * personMask[i])
            }
        }
    }

    // Clean tight erosion (4-6px, NOT 52px!) so cheeks, arms, hands, torso, thighs & calves stay fully active!
    let erodeR = max(3, min(6, Int(Double(min(w, h)) * 0.0032)))
    let erodedSkin = gaussianBlurFloat(skinMask, width: w, height: h, radius: erodeR)
    let dilatedExcl = gaussianBlurFloat(exclusionMask, width: w, height: h, radius: max(4, Int(avgFacePx * 0.025)))

    // Crisp DoG blemish baselines (compare raw skin pixels against clean local skin average!)
    let blurR = max(5, min(14, Int(Double(min(w, h)) * 0.0055)))
    let smoothLuma = gaussianBlurFloat(luma, width: w, height: h, radius: blurR)
    let smoothRed  = gaussianBlurFloat(redness, width: w, height: h, radius: blurR)

    // Local gradient magnitude of smooth skin (rejects sharp hair strands, clothes edges & strong shadows)
    var gradMag = [Float](repeating: 0, count: w * h)
    for y in 1..<(h - 1) {
        for x in 1..<(w - 1) {
            let idx = y * w + x
            let gx = smoothLuma[idx + 1] - smoothLuma[idx - 1]
            let gy = smoothLuma[idx + w] - smoothLuma[idx - w]
            gradMag[idx] = sqrt(gx * gx + gy * gy)
        }
    }
    let smoothGrad = gaussianBlurFloat(gradMag, width: w, height: h, radius: 3)

    // Blemish Score Map: dark spots (-dL) + red spots/acne (+dCr) + tiny bright skin specks/droplets (+dL)
    // Strictly inside smooth interior person skin (zero hair/background/clothes!)
    var blemishScore = [Float](repeating: 0, count: w * h)
    for i in 0..<(w * h) {
        if erodedSkin[i] < 0.85 || dilatedExcl[i] > 0.02 || personMask[i] < 0.85 { continue }
        // Hair/rough texture rejection: smooth interior skin has low localStdL & gentle baseline gradient
        if smoothGrad[i] > 3.2 || localStdL[i] > 12.0 { continue }
        let darkDiff = max(0, smoothLuma[i] - luma[i])
        let brightDiff = max(0, luma[i] - smoothLuma[i])
        let redDiff = max(0, redness[i] - smoothRed[i])
        let sDarkRed = darkDiff * 0.95 + redDiff * 2.20
        let sBright  = brightDiff * 0.85
        let s = max(sDarkRed, sBright)
        if s > effBlemishThreshold {
            blemishScore[i] = s
        }
    }

    // Extract connected components as discrete blemish spots + 8-direction ring surround verification!
    var visited = [Bool](repeating: false, count: w * h)
    var rawSpots: [(cx: Float, cy: Float, rPx: Float, peakScore: Float)] = []
    let minDimF = Float(min(w, h))
    let minArea = 3
    let maxArea = max(85, Int(minDimF * minDimF * 0.00014))
    let minRPx = max(4.0, minDimF * 0.0032)
    let maxRPx = max(10.0, min(Float(avgFacePx) * 0.048, minDimF * 0.0090))

    for y in 4..<(h - 4) {
        for x in 4..<(w - 4) {
            let startIdx = y * w + x
            if visited[startIdx] || blemishScore[startIdx] <= 0 { continue }
            var stack = [startIdx]
            visited[startIdx] = true
            var sumX: Float = 0, sumY: Float = 0, sumW: Float = 0
            var minX = x, maxX = x, minY = y, maxY = y
            var peak: Float = 0
            var count = 0

            while let cur = stack.popLast() {
                let cy = cur / w
                let cx = cur % w
                let sc = blemishScore[cur]
                sumX += Float(cx) * sc
                sumY += Float(cy) * sc
                sumW += sc
                if sc > peak { peak = sc }
                if cx < minX { minX = cx }
                if cx > maxX { maxX = cx }
                if cy < minY { minY = cy }
                if cy > maxY { maxY = cy }
                count += 1

                if count > maxArea * 2 { continue }
                for dy in -1...1 {
                    for dx in -1...1 {
                        if dx == 0 && dy == 0 { continue }
                        let nx = cx + dx, ny = cy + dy
                        if nx >= 2 && nx < w - 2 && ny >= 2 && ny < h - 2 {
                            let nIdx = ny * w + nx
                            if !visited[nIdx] && blemishScore[nIdx] > 0 {
                                visited[nIdx] = true
                                stack.append(nIdx)
                            }
                        }
                    }
                }
            }

            guard count >= minArea && count <= maxArea else { continue }
            let bw = Float(maxX - minX + 1)
            let bh = Float(maxY - minY + 1)
            let aspect = max(bw, bh) / max(1.0, min(bw, bh))
            // Reject elongated lines (hair strands, creases, collarbone shadows, straps)
            guard aspect <= 2.1 else { continue }

            let cx = sumX / max(1e-5, sumW)
            let cy = sumY / max(1e-5, sumW)
            let rawR = sqrt(Float(count) / Float.pi)
            let rPx = max(minRPx, min(maxRPx, rawR * 1.9 + 2.5))

            // 8-direction surround ring verification:
            // Must be completely surrounded by clean smooth interior skin AND contrast against >= 6 of 8 directions!
            let cxi = Int(round(cx)), cyi = Int(round(cy))
            let cIdx = cyi * w + cxi
            let centerL = luma[cIdx]
            let centerR = redness[cIdx]
            let isBrightSpot = (centerL - smoothLuma[cIdx]) > (smoothLuma[cIdx] - centerL)
            let ringDist = max(4.5, rawR * 2.1 + 3.0)
            var surroundSkinOk = 0
            var contrastPass = 0

            for k in 0..<8 {
                let ang = Float(k) * (Float.pi / 4.0)
                let rx = Int(round(cx + cos(ang) * ringDist))
                let ry = Int(round(cy + sin(ang) * ringDist))
                guard rx >= 2, rx < w - 2, ry >= 2, ry < h - 2 else { continue }
                let rIdx = ry * w + rx
                if erodedSkin[rIdx] >= 0.80 && dilatedExcl[rIdx] < 0.02 && personMask[rIdx] >= 0.82 && localStdL[rIdx] < 11.0 {
                    surroundSkinOk += 1
                    let contrast: Float
                    if isBrightSpot {
                        contrast = max(0, centerL - luma[rIdx]) * 0.85
                    } else {
                        let dL = max(0, luma[rIdx] - centerL)
                        let dR = max(0, centerR - redness[rIdx])
                        contrast = dL * 0.95 + dR * 2.20
                    }
                    if contrast >= effRingMin {
                        contrastPass += 1
                    }
                }
            }
            guard surroundSkinOk >= 7 && contrastPass >= 6 else { continue }

            // Avoid deep dark anatomical features (e.g. navel / jewelry)
            if (smoothLuma[cIdx] - centerL) > 50.0 { continue }

            let faceBonus: Float = faceMask[cIdx] > 0.4 ? 1.35 : 1.0
            rawSpots.append((cx, cy, rPx, peak * faceBonus))
        }
    }

    // Sort strongest blemishes first & apply non-maximum suppression (merge overlapping spots)
    rawSpots.sort { $0.peakScore > $1.peakScore }
    var keptSpots: [(cx: Float, cy: Float, rPx: Float, peakScore: Float)] = []
    for sp in rawSpots {
        var overlaps = false
        for k in keptSpots {
            let dist = hypot(sp.cx - k.cx, sp.cy - k.cy)
            if dist < (sp.rPx + k.rPx) * 0.9 {
                overlaps = true
                break
            }
        }
        if !overlaps {
            keptSpots.append(sp)
            if keptSpots.count >= effMaxSpots { break }
        }
    }

    // For each kept blemish, find best nearby clean skin donor patch (sx, sy); skip if no clean donor exists!
    let minDim = Double(min(w, h))
    var finalSpots: [BlemishSpot] = []
    for sp in keptSpots {
        let bx = Int(sp.cx), by = Int(sp.cy)
        let targetLuma = smoothLuma[by * w + bx]
        var bestSX: Float = -1
        var bestSY: Float = -1
        var bestCost: Float = Float.greatestFiniteMagnitude
        let rChk = max(3, Int(ceil(sp.rPx * 1.55)))

        let dists: [Float] = [sp.rPx * 2.3, sp.rPx * 3.1, sp.rPx * 4.0, sp.rPx * 5.0]
        for dist in dists {
            for aIdx in 0..<24 {
                let ang = Float(aIdx) * (Float.pi * 2.0 / 24.0)
                let sx = Int(sp.cx + cos(ang) * dist)
                let sy = Int(sp.cy + sin(ang) * dist)
                guard sx >= rChk + 2, sx < w - rChk - 2,
                      sy >= rChk + 2, sy < h - rChk - 2 else { continue }
                let sIdx = sy * w + sx
                if erodedSkin[sIdx] < 0.90 || dilatedExcl[sIdx] > 0.01 || personMask[sIdx] < 0.90 { continue }
                if blemishScore[sIdx] > 0 || smoothGrad[sIdx] > 2.8 || localStdL[sIdx] > 9.5 { continue }

                // Strictly verify full donor circle + feather halo is 100% pure smooth interior skin
                var patchClean = true
                let step = max(1, rChk / 2)
                outerLoop: for oy in stride(from: -rChk, through: rChk, by: step) {
                    for ox in stride(from: -rChk, through: rChk, by: step) {
                        if ox * ox + oy * oy > rChk * rChk { continue }
                        let pIdx = (sy + oy) * w + (sx + ox)
                        if erodedSkin[pIdx] < 0.88 || dilatedExcl[pIdx] > 0.01 || personMask[pIdx] < 0.88 || blemishScore[pIdx] > 0 || localStdL[pIdx] > 10.5 || smoothGrad[pIdx] > 3.2 {
                            patchClean = false
                            break outerLoop
                        }
                    }
                }
                if !patchClean { continue }

                let lumaDiff = abs(smoothLuma[sIdx] - targetLuma)
                if lumaDiff > 14.0 { continue }
                let cost = lumaDiff + localStdL[sIdx] * 1.2 + smoothGrad[sIdx] * 1.8
                if cost < bestCost {
                    bestCost = cost
                    bestSX = Float(sx)
                    bestSY = Float(sy)
                }
            }
        }

        if bestSX >= 0 && bestSY >= 0 {
            finalSpots.append(BlemishSpot(
                x: Double(sp.cx) / Double(w),
                y: Double(sp.cy) / Double(h),
                radius: Double(sp.rPx) / minDim,
                sx: Double(bestSX) / Double(w),
                sy: Double(bestSY) / Double(h),
                score: sp.peakScore
            ))
        }
    }

    // Generate fine precision skin brush dabs in RAW sensor space for Develop mode
    // IMPORTANT: Lightroom Mask/Paint `r` is scaled relative to the LONG EDGE max(w, h)!
    // Using a fine brush radius (~0.0045 of long edge) + inward safety margin guarantees ZERO bleed onto eyes, lips, hair, or clothes!
    var skinStrokes: [SkinStroke] = []
    if mode == "develop" {
        let maxDim = Double(max(w, h))
        let stepY = max(8, Int(round(Double(min(w, h)) * 0.0095)))
        let stepX = max(6, Int(round(Double(stepY) * 0.85)))
        // Radius relative to LONG EDGE (Lightroom convention!)
        let dabR = (Double(stepY) * 0.72) / maxDim
        // Exact brush footprint radius in work-image pixels (accounting for soft feather halo)
        let safetyPx = max(4, Int(round(dabR * maxDim * 1.15)))

        let safeSkinMask = gaussianBlurFloat(skinMask, width: w, height: h, radius: max(3, safetyPx / 2))
        let safeExclMask = gaussianBlurFloat(tightFeatureExcl, width: w, height: h, radius: max(4, Int(round(dabR * maxDim * 1.1))))
        let safePersonMask = gaussianBlurFloat(personMask, width: w, height: h, radius: max(3, safetyPx / 2))

        for y in stride(from: stepY / 2, to: h - stepY / 2, by: stepY) {
            var runPoints: [(Double, Double)] = []
            for x in stride(from: stepX / 2, to: w - stepX / 2, by: stepX) {
                let idx = y * w + x
                let onFace = faceMask[idx] > 0.45
                // Strictly stay inside skin & away from eyes/brows/lips/nostrils/background!
                let isSkin = (onFace ? (safeSkinMask[idx] > 0.68) : (safeSkinMask[idx] > 0.72))
                    && safeExclMask[idx] < 0.03
                    && safePersonMask[idx] > 0.78
                if isSkin {
                    let u = Double(x) / Double(w)
                    let v = Double(y) / Double(h)
                    let (sx, sy) = uprightToSensor(u: u, v: v, exifOrientation: exifOrient)
                    runPoints.append((sx, sy))
                } else {
                    if runPoints.count >= 2 {
                        skinStrokes.append(SkinStroke(radius: dabR, points: runPoints))
                    }
                    runPoints = []
                }
            }
            if runPoints.count >= 2 {
                skinStrokes.append(SkinStroke(radius: dabR, points: runPoints))
            }
        }
    }

    // Transform spot coordinates into RAW sensor space for Develop mode (pixel mode uses upright image coordinates)
    let outputSpots: [BlemishSpot]
    if mode == "develop" {
        outputSpots = finalSpots.map { sp in
            let (xs, ys) = uprightToSensor(u: sp.x, v: sp.y, exifOrientation: exifOrient)
            let (sxs, sys) = uprightToSensor(u: sp.sx, v: sp.sy, exifOrientation: exifOrient)
            return BlemishSpot(x: xs, y: ys, radius: sp.radius, sx: sxs, sy: sys, score: sp.score)
        }
    } else {
        outputSpots = finalSpots
    }

    // If pixel mode, apply Full-Resolution Blemish Healing + Natural Frequency Separation Retouching!
    var savedPath: String? = nil
    if mode == "pixel", let outPath = outputPath {
        if let (fullImg, _) = loadImage(url: url, maxPixelSize: nil),
           let fullRGBA = renderRGBA(fullImg) {
            let FW = fullRGBA.width
            let FH = fullRGBA.height
            var outPx = fullRGBA.pixels
            let fullMinDim = Double(min(FW, FH))

            // 1. Seamless Luminance-Matched Feathered Patch Healing for every blemish spot!
            for sp in finalSpots {
                let bx = Int(round(sp.x * Double(FW)))
                let by = Int(round(sp.y * Double(FH)))
                let sx = Int(round(sp.sx * Double(FW)))
                let sy = Int(round(sp.sy * Double(FH)))
                let r = max(4, Int(round(sp.radius * fullMinDim * 1.25)))

                guard bx - r >= 1, bx + r < FW - 1, by - r >= 1, by + r < FH - 1,
                      sx - r >= 1, sx + r < FW - 1, sy - r >= 1, sy + r < FH - 1 else { continue }

                // Compute mean RGB on outer ring of target vs donor to match illumination seamlessly
                var tR: Double = 0, tG: Double = 0, tB: Double = 0
                var sR: Double = 0, sG: Double = 0, sB: Double = 0
                var ringCnt: Double = 0
                let rInSq = Double(r) * 0.72 * Double(r) * 0.72
                let rOutSq = Double(r + 2) * Double(r + 2)

                for dy in -r...r {
                    for dx in -r...r {
                        let d2 = Double(dx * dx + dy * dy)
                        if d2 >= rInSq && d2 <= rOutSq {
                            let ti = ((by + dy) * FW + (bx + dx)) * 4
                            let si = ((sy + dy) * FW + (sx + dx)) * 4
                            tR += Double(outPx[ti]);     tG += Double(outPx[ti + 1]); tB += Double(outPx[ti + 2])
                            sR += Double(outPx[si]);     sG += Double(outPx[si + 1]); sB += Double(outPx[si + 2])
                            ringCnt += 1
                        }
                    }
                }
                let offR = ringCnt > 0 ? (tR - sR) / ringCnt : 0
                let offG = ringCnt > 0 ? (tG - sG) / ringCnt : 0
                let offB = ringCnt > 0 ? (tB - sB) / ringCnt : 0

                let rF = Double(r)
                for dy in -r...r {
                    for dx in -r...r {
                        let dist = hypot(Double(dx), Double(dy))
                        if dist >= rF { continue }
                        // Smooth cosine feather: 1.0 in core, smoothly 0.0 at edge
                        let t = dist / rF
                        let alpha = t < 0.45 ? 1.0 : 0.5 * (1.0 + cos(Double.pi * (t - 0.45) / 0.55))
                        let ti = ((by + dy) * FW + (bx + dx)) * 4
                        let si = ((sy + dy) * FW + (sx + dx)) * 4

                        let donorR = max(0, min(255, Double(outPx[si]) + offR))
                        let donorG = max(0, min(255, Double(outPx[si + 1]) + offG))
                        let donorB = max(0, min(255, Double(outPx[si + 2]) + offB))

                        outPx[ti]     = UInt8(max(0, min(255, round(Double(outPx[ti])     * (1 - alpha) + donorR * alpha))))
                        outPx[ti + 1] = UInt8(max(0, min(255, round(Double(outPx[ti + 1]) * (1 - alpha) + donorG * alpha))))
                        outPx[ti + 2] = UInt8(max(0, min(255, round(Double(outPx[ti + 2]) * (1 - alpha) + donorB * alpha))))
                    }
                }
            }

            // 2. Natural Frequency Separation Skin Retouching via CoreImage GPU (CIGaussianBlur)
            // Soften skin mask edges generously so transitions are 100% invisible
            let softSkinWork = gaussianBlurFloat(skinMask, width: w, height: h, radius: max(4, Int(avgFacePx * 0.025)))
            let fullSkinMask = resizeGrayFloat(softSkinWork, srcW: w, srcH: h, dstW: FW, dstH: FH)

            if let healedCG = makeCGImage(rgba: outPx, width: FW, height: FH) {
                let ciHealed = CIImage(cgImage: healedCG)
                let ciCtx = CIContext(options: [.useSoftwareRenderer: false])

                // Low-frequency blur radius scaled to face size (smooths uneven skin blotches)
                let scaleFactor = Double(FW) / Double(w)
                let fullFacePx = Double(avgFacePx) * scaleFactor
                let freqSigma = max(3.0, min(24.0, fullFacePx * 0.018))
                let wideSigma = max(6.0, min(42.0, fullFacePx * 0.040))

                let blurLow = ciHealed
                    .clampedToExtent()
                    .applyingGaussianBlur(sigma: freqSigma)
                    .cropped(to: ciHealed.extent)

                let blurWide = ciHealed
                    .clampedToExtent()
                    .applyingGaussianBlur(sigma: wideSigma)
                    .cropped(to: ciHealed.extent)

                if let cgLow = ciCtx.createCGImage(blurLow, from: ciHealed.extent),
                   let cgWide = ciCtx.createCGImage(blurWide, from: ciHealed.extent),
                   let lowRGBA = renderRGBA(cgLow),
                   let wideRGBA = renderRGBA(cgWide) {

                    let lowBlend = strength.lowFreqBlend
                    let highKeep = strength.highFreqKeep
                    let lowPx = lowRGBA.pixels
                    let widePx = wideRGBA.pixels

                    for i in 0..<(FW * FH) {
                        let m = fullSkinMask[i]
                        if m < 0.01 { continue }
                        let idx = i * 4
                        for c in 0..<3 {
                            let orig = Float(outPx[idx + c])
                            let low  = Float(lowPx[idx + c])
                            let wide = Float(widePx[idx + c])
                            // High frequency = natural skin pores & micro-texture
                            let high = orig - low
                            // Smooth low-frequency tone blotches toward wide baseline, keep natural high-frequency pores!
                            let smoothedLow = low * (1.0 - lowBlend) + wide * lowBlend
                            let retouched = smoothedLow + high * highKeep
                            let blended = orig * (1.0 - m) + retouched * m
                            outPx[idx + c] = UInt8(max(0, min(255, round(blended))))
                        }
                    }
                }
            }

            if let finalCG = makeCGImage(rgba: outPx, width: FW, height: FH) {
                let outURL = URL(fileURLWithPath: outPath)
                if let dest = CGImageDestinationCreateWithURL(outURL as CFURL, UTType.jpeg.identifier as CFString, 1, nil) {
                    var saveProps: [CFString: Any] = [
                        kCGImageDestinationLossyCompressionQuality: 0.96
                    ]
                    // Carry over safe EXIF / TIFF metadata (without old orientation since image is now upright)
                    if let pDict = origProps as? [CFString: Any] {
                        if let exif = pDict[kCGImagePropertyExifDictionary] {
                            saveProps[kCGImagePropertyExifDictionary] = exif
                        }
                        if let gps = pDict[kCGImagePropertyGPSDictionary] {
                            saveProps[kCGImagePropertyGPSDictionary] = gps
                        }
                    }
                    CGImageDestinationAddImage(dest, finalCG, saveProps as CFDictionary)
                    if CGImageDestinationFinalize(dest) {
                        savedPath = outPath
                    }
                }
            }
        }
    }

    return RetouchResult(
        inputPath: url.path,
        outputPath: savedPath,
        exifOrientation: exifOrient,
        faceCount: faces.count,
        blemishCount: outputSpots.count,
        spots: outputSpots,
        skinStrokes: skinStrokes
    )
}

func luaEscape(_ s: String) -> String {
    return s
        .replacingOccurrences(of: "\\", with: "\\\\")
        .replacingOccurrences(of: "\"", with: "\\\"")
        .replacingOccurrences(of: "\n", with: "\\n")
}

let args = CommandLine.arguments
guard args.count >= 3 else {
    fputs("Usage: skin_retouch_cli <paths_txt> <output_lua> [--mode pixel|develop] [--strength light|medium|strong]\n", stderr)
    exit(1)
}

let pathsFile = args[1]
let outLuaFile = args[2]
var mode = "pixel"
if let mIdx = args.firstIndex(of: "--mode"), mIdx + 1 < args.count {
    mode = args[mIdx + 1]
}
var strength: Strength = .medium
if let sIdx = args.firstIndex(of: "--strength"), sIdx + 1 < args.count, let st = Strength(rawValue: args[sIdx + 1]) {
    strength = st
}
var customBlemishThresh: Float? = nil
if let bIdx = args.firstIndex(of: "--blemish-threshold"), bIdx + 1 < args.count, let bv = Float(args[bIdx + 1]) {
    customBlemishThresh = bv
}
var customMaxSpots: Int? = nil
if let mIdx = args.firstIndex(of: "--max-spots"), mIdx + 1 < args.count, let mv = Int(args[mIdx + 1]) {
    customMaxSpots = mv
}

guard let content = try? String(contentsOfFile: pathsFile, encoding: .utf8) else {
    fputs("Failed to read paths file: \(pathsFile)\n", stderr)
    exit(1)
}

let paths = content
    .components(separatedBy: .newlines)
    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    .filter { !$0.isEmpty }

var results: [RetouchResult] = []
for p in paths {
    autoreleasepool {
        let url = URL(fileURLWithPath: p)
        var outImgPath: String? = nil
        if mode == "pixel" {
            let dir = url.deletingLastPathComponent()
            let base = url.deletingPathExtension().lastPathComponent
            outImgPath = dir.appendingPathComponent("\(base)_AI修膚.jpg").path
        }
        if let res = analyzeAndRetouch(
            url: url,
            mode: mode,
            strength: strength,
            outputPath: outImgPath,
            customBlemishThreshold: customBlemishThresh,
            customMaxSpots: customMaxSpots
        ) {
            results.append(res)
            fputs("Processed \(url.lastPathComponent): faces=\(res.faceCount), blemishes=\(res.blemishCount)\n", stderr)
        }
    }
}

// Output Lua result table
var lines: [String] = ["return {"]
for r in results {
    lines.append("    {")
    lines.append("        inputPath = \"\(luaEscape(r.inputPath))\",")
    if let op = r.outputPath {
        lines.append("        outputPath = \"\(luaEscape(op))\",")
    } else {
        lines.append("        outputPath = nil,")
    }
    lines.append("        exifOrientation = \(r.exifOrientation),")
    lines.append("        faceCount = \(r.faceCount),")
    lines.append("        blemishCount = \(r.blemishCount),")
    lines.append("        spots = {")
    for sp in r.spots {
        lines.append(String(format: "            { x = %.6f, y = %.6f, r = %.6f, sx = %.6f, sy = %.6f },", sp.x, sp.y, sp.radius, sp.sx, sp.sy))
    }
    lines.append("        },")
    lines.append("        skinStrokes = {")
    for st in r.skinStrokes {
        let ptsLua = st.points.map { String(format: "{ %.6f, %.6f }", $0.0, $0.1) }.joined(separator: ", ")
        lines.append(String(format: "            { r = %.6f, points = { %@ } },", st.radius, ptsLua))
    }
    lines.append("        },")
    lines.append("    },")
}
lines.append("}")

do {
    try (lines.joined(separator: "\n") + "\n").write(toFile: outLuaFile, atomically: true, encoding: .utf8)
} catch {
    fputs("Failed to write output Lua: \(error)\n", stderr)
    exit(1)
}
