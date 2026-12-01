import Flutter
import UIKit
import Vision
import CoreVideo

/// זיהוי כף יד עם Apple Vision (VNDetectHumanHandPoseRequest) — 21 נקודות כמו MediaPipe.
public class VisionHandPlugin: NSObject, FlutterPlugin {
  private let queue = DispatchQueue(label: "il.co.robokeff.visionhand")
  private let request: VNDetectHumanHandPoseRequest = {
    let r = VNDetectHumanHandPoseRequest()
    r.maximumHandCount = 1
    return r
  }()

  private static let order: [VNHumanHandPoseObservation.JointName] = [
    .wrist,
    .thumbCMC, .thumbMP, .thumbIP, .thumbTip,
    .indexMCP, .indexPIP, .indexDIP, .indexTip,
    .middleMCP, .middlePIP, .middleDIP, .middleTip,
    .ringMCP, .ringPIP, .ringDIP, .ringTip,
    .littleMCP, .littlePIP, .littleDIP, .littleTip,
  ]

  public static func register(with registrar: FlutterPluginRegistrar) {
    let ch = FlutterMethodChannel(name: "robokeff/vision_hand", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(VisionHandPlugin(), channel: ch)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "detect",
          let a = call.arguments as? [String: Any],
          let data = a["bytes"] as? FlutterStandardTypedData,
          let w = a["width"] as? Int,
          let h = a["height"] as? Int,
          let bpr = a["bytesPerRow"] as? Int else {
      result(FlutterMethodNotImplemented)
      return
    }
    queue.async {
      let out = self.detect(data.data, w, h, bpr)
      DispatchQueue.main.async { result(out) }
    }
  }

  private func detect(_ bytes: Data, _ w: Int, _ h: Int, _ bpr: Int) -> [Double]? {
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

    let handler = VNImageRequestHandler(cvPixelBuffer: buf, orientation: .up, options: [:])
    do {
      try handler.perform([request])
      guard let obs = request.results?.first else { return nil }
      let pts = try obs.recognizedPoints(.all)
      var arr: [Double] = []
      arr.reserveCapacity(42)
      for j in VisionHandPlugin.order {
        guard let p = pts[j] else { return nil }
        // Vision: ראשית למטה-שמאל → הופכים ל-למעלה-שמאל כמו MediaPipe
        arr.append(Double(p.location.x))
        arr.append(Double(1 - p.location.y))
      }
      return arr
    } catch {
      return nil
    }
  }
}
