import Foundation
import CoreGraphics
import Vision

/// Crops a student photo to a square around the face for the round avatars. Display only: the photo
/// file is never changed. Face finding runs on the Mac with Vision and nothing is kept or sent.
enum PhotoCrop {
    /// A square around the largest face, with room for hair and a little of the shoulders.
    /// With no face found, a square from near the top, where a school portrait's head usually is.
    static func faceSquare(_ cg: CGImage) -> CGImage {
        let w = CGFloat(cg.width), h = CGFloat(cg.height)
        guard w > 0, h > 0 else { return cg }
        let rect: CGRect
        if let face = largestFace(cg) {
            // Vision gives a rectangle from 0 to 1 with the origin at the bottom left.
            let fw = face.width * w, fh = face.height * h
            let fx = face.midX * w
            let fy = (1 - face.midY) * h          // centre of the face, measured from the top
            let side = min(max(fw, fh) * 2.1, w, h)
            // The face box runs from the eyebrows to the chin, so the centre is moved up for the hair.
            let cy = fy - fh * 0.12
            rect = CGRect(x: clamp(fx - side / 2, 0, w - side),
                          y: clamp(cy - side / 2, 0, h - side),
                          width: side, height: side)
        } else {
            let side = min(w, h)
            rect = CGRect(x: (w - side) / 2, y: min(h - side, h * 0.04), width: side, height: side)
        }
        return cg.cropping(to: rect.integral) ?? cg
    }

    private static func largestFace(_ cg: CGImage) -> CGRect? {
        let request = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        guard (try? handler.perform([request])) != nil else { return nil }
        return request.results?
            .map(\.boundingBox)
            .filter { $0.width > 0.05 && $0.height > 0.05 }
            .max { $0.width * $0.height < $1.width * $1.height }
    }

    private static func clamp(_ v: CGFloat, _ lo: CGFloat, _ hi: CGFloat) -> CGFloat {
        max(lo, min(v, max(lo, hi)))
    }
}
