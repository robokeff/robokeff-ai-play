import Flutter
import UIKit
import Vision
import CoreVideo
import ImageIO

/// זיהוי באייפון עם Apple Vision (בלי ML Kit): יד (21 נקודות), פנים (זוויות, עיניים, חיוך),
/// גוף (13 נקודות) וקוד QR של כרטיסים.
/// כל הקואורדינטות חוזרות מנורמלות 0..1, ראשית למעלה-שמאל, בתמונה אחרי סיבוב לפי [orientation]
/// (כלומר כמו שהתמונה מוצגת במסך).
public class VisionHandPlugin: NSObject, FlutterPlugin {
  private let queue = DispatchQueue(label: "il.co.robokeff.visionhand")

  private static let handOrder: [VNHumanHandPoseObservation.JointName] = [
    .wrist,
    .thumbCMC, .thumbMP, .thumbIP, .thumbTip,
    .indexMCP, .indexPIP, .indexDIP, .indexTip,
    .middleMCP, .middlePIP, .middleDIP, .middleTip,
    .ringMCP, .ringPIP, .ringDIP, .ringTip,
    .littleMCP, .littlePIP, .littleDIP, .littleTip,
  ]

  private static let bodyJoints: [(String, VNHumanBodyPoseObservation.JointName)] = [
    ("nose", .nose),
    ("ls", .leftShoulder), ("rs", .rightShoulder),
    ("le", .leftElbow), ("re", .rightElbow),
    ("lw", .leftWrist), ("rw", .rightWrist),
    ("lh", .leftHip), ("rh", .rightHip),
    ("lk", .leftKnee), ("rk", .rightKnee),
    ("la", .leftAnkle), ("ra", .rightAnkle),
  ]

  public static func register(with registrar: FlutterPluginRegistrar) {
    let ch = FlutterMethodChannel(name: "robokeff/vision_hand", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(VisionHandPlugin(), channel: ch)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard let a = call.arguments as? [String: Any],
          let data = a["bytes"] as? FlutterStandardTypedData,
          let w = a["width"] as? Int,
          let h = a["height"] as? Int,
          let bpr = a["bytesPerRow"] as? Int else {
      result(FlutterMethodNotImplemented)
      return
    }
    let raw = UInt32((a["orientation"] as? Int) ?? 1)
    let orientation = CGImagePropertyOrientation(rawValue: raw) ?? .up
    let method = call.method
    queue.async {
      var out: Any? = nil
      if let buf = VisionHandPlugin.pixelBuffer(data.data, w, h, bpr) {
        let handler = VNImageRequestHandler(cvPixelBuffer: buf, orientation: orientation, options: [:])
        switch method {
        case "detect": out = VisionHandPlugin.hand(handler)
        case "face": out = VisionHandPlugin.face(handler)
        case "pose": out = VisionHandPlugin.body(handler)
        case "qr": out = VisionHandPlugin.qr(handler)
        default: out = nil
        }
      }
      DispatchQueue.main.async { result(out) }
    }
  }

  // ---------- תמונה ----------

  private static func pixelBuffer(_ bytes: Data, _ w: Int, _ h: Int, _ bpr: Int) -> CVPixelBuffer? {
    var pb: CVPixelBuffer?
    let attrs = [kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()] as CFDictionary
    guard CVPixelBufferCreate(kCFAllocatorDefault, w, h, kCVPixelFormatType_32BGRA, attrs, &pb) == kCVReturnSuccess,
          let buf = pb else { return nil }
    CVPixelBufferLockBaseAddress(buf, [])
    if let dst = CVPixelBufferGetBaseAddress(buf) {
      let dbpr = CVPixelBufferGetBytesPerRow(buf)
      let n = min(dbpr, bpr)
      bytes.withUnsafeBytes { (src: UnsafeRawBufferPointer) in
        guard let s = src.baseAddress else { return }
        for row in 0..<h where (row + 1) * bpr <= src.count {
          memcpy(dst + row * dbpr, s + row * bpr, n)
        }
      }
    }
    CVPixelBufferUnlockBaseAddress(buf, [])
    return buf
  }

  /// Vision: ראשית למטה-שמאל → למעלה-שמאל
  private static func up(_ p: CGPoint) -> [Double] { [Double(p.x), Double(1 - p.y)] }

  // ---------- יד ----------

  private static func hand(_ handler: VNImageRequestHandler) -> [Double]? {
    let req = VNDetectHumanHandPoseRequest()
    req.maximumHandCount = 1
    do {
      try handler.perform([req])
      guard let obs = req.results?.first else { return nil }
      let pts = try obs.recognizedPoints(.all)
      var arr: [Double] = []
      for j in handOrder {
        guard let p = pts[j] else { return nil }
        arr += up(p.location)
      }
      return arr
    } catch {
      return nil
    }
  }

  // ---------- פנים ----------

  private static func ratio(_ r: VNFaceLandmarkRegion2D?) -> Double? {
    guard let r = r, r.pointCount >= 4 else { return nil }
    let p = r.normalizedPoints
    let xs = p.map { Double($0.x) }, ys = p.map { Double($0.y) }
    let w = (xs.max() ?? 0) - (xs.min() ?? 0)
    let h = (ys.max() ?? 0) - (ys.min() ?? 0)
    return w > 0 ? h / w : nil
  }

  private static func face(_ handler: VNImageRequestHandler) -> [String: Any]? {
    let req = VNDetectFaceLandmarksRequest()
    if #available(iOS 15.0, *) { req.revision = VNDetectFaceLandmarksRequestRevision3 }
    do {
      try handler.perform([req])
      guard let f = req.results?.max(by: { $0.boundingBox.width < $1.boundingBox.width }) else { return nil }
      let b = f.boundingBox
      var out: [String: Any] = [
        "x": Double(b.minX), "y": Double(1 - b.maxY), "w": Double(b.width), "h": Double(b.height),
        "roll": (f.roll?.doubleValue ?? 0) * 180 / Double.pi,
        "yaw": (f.yaw?.doubleValue ?? 0) * 180 / Double.pi,
      ]
      if #available(iOS 15.0, *) { out["pitch"] = (f.pitch?.doubleValue ?? 0) * 180 / Double.pi }
      if let lm = f.landmarks {
        // עין פתוחה ≈ 0.28 גובה/רוחב, עצומה ≈ 0.1 → הסתברות 0..1
        if let l = ratio(lm.leftEye) { out["leftEye"] = min(1, max(0, (l - 0.12) / 0.14)) }
        if let r = ratio(lm.rightEye) { out["rightEye"] = min(1, max(0, (r - 0.12) / 0.14)) }
        // חיוך: הפה רחב יחסית לפנים, והזוויות מורמות מעל מרכז השפתיים
        if let lips = lm.outerLips, lips.pointCount >= 6 {
          let p = lips.normalizedPoints
          let xs = p.map { Double($0.x) }
          let width = (xs.max() ?? 0) - (xs.min() ?? 0)
          let left = p.min(by: { $0.x < $1.x })!, right = p.max(by: { $0.x < $1.x })!
          let midY = p.map { Double($0.y) }.reduce(0, +) / Double(p.count)
          let lift = (Double(left.y + right.y) / 2) - midY
          let s = (width - 0.38) / 0.12 + lift * 6
          out["smile"] = min(1, max(0, s))
        }
        // נקודות לזיהוי "מי זה?" (בתמונה, ראשית למעלה-שמאל)
        let one = CGSize(width: 1, height: 1)
        func center(_ r: VNFaceLandmarkRegion2D?) -> [Double]? {
          guard let r = r, r.pointCount > 0 else { return nil }
          let p = r.pointsInImage(imageSize: one)
          let c = p.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.x, y: $0.y + $1.y) }
          return up(CGPoint(x: c.x / CGFloat(p.count), y: c.y / CGFloat(p.count)))
        }
        var pts: [String: [Double]] = [:]
        pts["le"] = center(lm.leftEye)
        pts["re"] = center(lm.rightEye)
        if let n = lm.nose, n.pointCount > 0 {
          // קצה האף = הנקודה הנמוכה ביותר (ב-Vision ציר y עולה למעלה)
          pts["nose"] = up(n.pointsInImage(imageSize: one).min(by: { $0.y < $1.y })!)
        }
        if let l = lm.outerLips, l.pointCount > 0 {
          let p = l.pointsInImage(imageSize: one)
          pts["ml"] = up(p.min(by: { $0.x < $1.x })!)
          pts["mr"] = up(p.max(by: { $0.x < $1.x })!)
          pts["mb"] = up(p.min(by: { $0.y < $1.y })!)
        }
        if let fc = lm.faceContour, fc.pointCount > 0 {
          let p = fc.pointsInImage(imageSize: one)
          pts["lc"] = up(p.min(by: { $0.x < $1.x })!)
          pts["rc"] = up(p.max(by: { $0.x < $1.x })!)
        }
        out["pts"] = pts
        if let nose = lm.noseCrest ?? lm.nose, nose.pointCount > 0 {
          let pts = nose.pointsInImage(imageSize: CGSize(width: 1, height: 1))
          let c = pts.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.x, y: $0.y + $1.y) }
          out["nose"] = up(CGPoint(x: c.x / CGFloat(pts.count), y: c.y / CGFloat(pts.count)))
        }
      }
      return out
    } catch {
      return nil
    }
  }

  // ---------- גוף ----------

  private static func body(_ handler: VNImageRequestHandler) -> [String: [Double]]? {
    let req = VNDetectHumanBodyPoseRequest()
    do {
      try handler.perform([req])
      guard let obs = req.results?.first else { return nil }
      let pts = try obs.recognizedPoints(.all)
      var out: [String: [Double]] = [:]
      for (key, j) in bodyJoints {
        if let p = pts[j], p.confidence > 0.2 {
          out[key] = up(p.location) + [Double(p.confidence)]
        }
      }
      return out.isEmpty ? nil : out
    } catch {
      return nil
    }
  }

  // ---------- QR של כרטיסים ----------

  private static func qr(_ handler: VNImageRequestHandler) -> [String]? {
    let req = VNDetectBarcodesRequest()
    req.symbologies = [.qr]
    do {
      try handler.perform([req])
      let codes = (req.results ?? []).compactMap { $0.payloadStringValue }
      return codes.isEmpty ? nil : codes
    } catch {
      return nil
    }
  }
}
