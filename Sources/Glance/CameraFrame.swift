//
//  From glance's CameraManager.swift (MIT, see LICENSE). Changed for Onset: only the frame and its crop are kept;
//  the camera itself is run by Onset's DoorEye.
//
import CoreImage
import CoreGraphics

/// `source` is a `CIImage` — a lazy recipe, not rendered pixels — so holding onto it costs nothing until `renderCrop` uses it.
struct CameraFrame {
    let id: UInt64
    let image: CGImage
    let source: CIImage
    let sourceSize: CGSize
}

/// A native-resolution crop plus the region of the working frame (`CameraFrame.image`, top-left origin) it covers,
/// so points measured on the working frame — face landmarks — can be placed on the crop's pixels.
nonisolated struct RenderedCrop {
    let image: CGImage
    let workingRect: CGRect

    func cropPoint(fromWorking point: CGPoint) -> CGPoint {
        guard workingRect.width > 0, workingRect.height > 0 else { return .zero }
        return CGPoint(
            x: (point.x - workingRect.minX) * CGFloat(image.width) / workingRect.width,
            y: (point.y - workingRect.minY) * CGFloat(image.height) / workingRect.height
        )
    }

    func cropRect(fromWorking rect: CGRect) -> CGRect {
        let origin = cropPoint(fromWorking: rect.origin)
        let far = cropPoint(fromWorking: CGPoint(x: rect.maxX, y: rect.maxY))
        return CGRect(x: origin.x, y: origin.y, width: far.x - origin.x, height: far.y - origin.y)
    }
}

nonisolated enum CameraFrames {
    /// Renders a native-resolution crop of `imageRect` from `frame.source`, for spoof-cue extraction which
    /// needs pixel detail (screen texture, moiré, gloss) the downscaled working frame throws away.
    nonisolated static func renderCrop(from frame: CameraFrame, imageRect: CGRect, maxEdge: CGFloat = 448) -> RenderedCrop? {
        let workingWidth = CGFloat(frame.image.width)
        let workingHeight = CGFloat(frame.image.height)
        guard workingWidth > 0, workingHeight > 0 else { return nil }
        let scaleX = frame.sourceSize.width / workingWidth
        let scaleY = frame.sourceSize.height / workingHeight

        // Expand ~1.3x so the jawline and forehead aren't clipped where Vision's box runs tight. The glare cue
        // then masks back down to the face oval, so the extra background here is never measured.
        let expanded = imageRect.insetBy(dx: -imageRect.width * 0.15, dy: -imageRect.height * 0.15)

        // Flip from `imageRect`'s top-left/y-down space to Core Image's bottom-left/y-up (reverse of FaceDetector.convertToImageSpace).
        let nativeX = expanded.origin.x * scaleX
        let nativeWidth = expanded.width * scaleX
        let nativeHeight = expanded.height * scaleY
        let nativeY = frame.sourceSize.height - (expanded.origin.y + expanded.height) * scaleY
        var nativeRect = CGRect(x: nativeX, y: nativeY, width: nativeWidth, height: nativeHeight)

        let sourceExtent = CGRect(origin: .zero, size: frame.sourceSize)
        nativeRect = nativeRect.intersection(sourceExtent)
        guard !nativeRect.isEmpty else { return nil }

        var cropped = frame.source.cropped(to: nativeRect)
            .transformed(by: CGAffineTransform(translationX: -nativeRect.minX, y: -nativeRect.minY))
        let longEdge = max(nativeRect.width, nativeRect.height)
        if longEdge > maxEdge {
            let scale = maxEdge / longEdge
            cropped = cropped.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        }

        guard let image = cropRenderContext.createCGImage(cropped, from: cropped.extent) else { return nil }

        // Back to working-frame space, after clipping to the frame edge, so landmarks map onto the crop exactly.
        let workingRect = CGRect(
            x: nativeRect.minX / scaleX,
            y: (frame.sourceSize.height - nativeRect.maxY) / scaleY,
            width: nativeRect.width / scaleX,
            height: nativeRect.height / scaleY
        )
        return RenderedCrop(image: image, workingRect: workingRect)
    }

        static func makeBackgroundCIContext() -> CIContext { CIContext(options: [.priorityRequestLow: true]) }
    private static let cropRenderContext = makeBackgroundCIContext()

    /// Detection only needs a modest resolution. The picture as it came is kept alongside for `renderCrop`.
    static func make(_ sourceImage: CIImage, id: UInt64, maxLongEdge: CGFloat = 640, _ ciContext: CIContext) -> CameraFrame? {
        var ciImage = sourceImage
        let longEdge = max(ciImage.extent.width, ciImage.extent.height)
        if longEdge > maxLongEdge {
            let scale = maxLongEdge / longEdge
            ciImage = ciImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        }
        guard let cgImage = ciContext.createCGImage(ciImage, from: ciImage.extent.integral) else { return nil }
        return CameraFrame(id: id, image: cgImage, source: sourceImage, sourceSize: sourceImage.extent.size)
    }
}
