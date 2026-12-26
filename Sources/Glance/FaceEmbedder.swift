//
//  From glance's ArcFaceEmbedder.swift (MIT, see LICENSE). Changed for Onset: it runs OpenCV's SFace (Apache 2.0) in
//  place of the InsightFace model, whose license rules out use like this, and always on the CPU. On Intel Macs the
//  graphics chip needed up to 8 seconds before its first answer; the CPU answers in about 0.03.
//
import CoreML
import CoreGraphics
import CoreVideo
import Foundation

enum FaceEmbedderError: Error { case modelNotFound, pixelBufferCreationFailed, unexpectedInputSize, unexpectedOutput }

final class FaceEmbedder {
    static let inputSize = 112, dimension = 128
    static var modelURL: URL? { Bundle.main.url(forResource: "SFace", withExtension: "mlmodelc") }
    private static let inputName = "input_image"
    private static let outputName = "embedding"
    private let model: MLModel
    private let pixelBufferPool: CVPixelBufferPool

    init() throws {
        guard let modelURL = Self.modelURL else { throw FaceEmbedderError.modelNotFound }
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .cpuOnly
        model = try MLModel(contentsOf: modelURL, configuration: configuration)
        guard let pool = Self.makePixelBufferPool(size: Self.inputSize) else { throw FaceEmbedderError.pixelBufferCreationFailed }
        pixelBufferPool = pool
    }

    private static func makePixelBufferPool(size: Int) -> CVPixelBufferPool? {
        let attributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: size,
            kCVPixelBufferHeightKey as String: size,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:] as [String: Any],
        ]
        var pool: CVPixelBufferPool?
        CVPixelBufferPoolCreate(kCFAllocatorDefault, nil, attributes as CFDictionary, &pool)
        return pool
    }

    /// Blocks, so never call it on the main thread.
    func embedding(for face: CGImage) throws -> [Float] {
        guard face.width == Self.inputSize, face.height == Self.inputSize else { throw FaceEmbedderError.unexpectedInputSize }
        var pixelBufferOut: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pixelBufferPool, &pixelBufferOut) == kCVReturnSuccess,
              let pixelBuffer = pixelBufferOut else { throw FaceEmbedderError.pixelBufferCreationFailed }
        try Self.render(face, into: pixelBuffer)
        let input = try MLDictionaryFeatureProvider(dictionary: [Self.inputName: MLFeatureValue(pixelBuffer: pixelBuffer)])
        guard let array = try model.prediction(from: input).featureValue(for: Self.outputName)?.multiArrayValue,
              array.count == Self.dimension else { throw FaceEmbedderError.unexpectedOutput }
        let raw = Self.floatVector(from: array), length = raw.reduce(0) { $0 + $1 * $1 }.squareRoot()
        guard length > 0, length.isFinite else { throw FaceEmbedderError.unexpectedOutput }
        return raw.map { $0 / length }
    }

    private static func render(_ image: CGImage, into pixelBuffer: CVPixelBuffer) throws {
        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }

        guard let context = CGContext(
            data: CVPixelBufferGetBaseAddress(pixelBuffer),
            width: CVPixelBufferGetWidth(pixelBuffer),
            height: CVPixelBufferGetHeight(pixelBuffer),
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else {
            throw FaceEmbedderError.pixelBufferCreationFailed
        }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    }

    /// `MLMultiArray` storage isn't guaranteed to be a flat, stride-1 buffer, so this indexes via the array's own subscript.
    private static func floatVector(from array: MLMultiArray) -> [Float] {
        var result = [Float](repeating: 0, count: array.count)
        for i in 0..<array.count {
            result[i] = array[i].floatValue
        }
        return result
    }
}
