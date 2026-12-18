import UIKit
import CoreImage
import ImageIO
import CryptoKit

enum WalkError: String, LocalizedError {
    case invalid = "That image couldn’t be read. Choose another photo."
    case duplicate = "That photo is already on this walk. Try a different one."
    case full = "All three finds are saved. Remove one before adding another."
    case missing = "This walk changed. Open it again from My book."
    case unavailable = "Your book couldn’t be opened. The original files are untouched."
    var errorDescription: String? { rawValue }
}

struct ColorSample {
    let image: UIImage
    let jpeg: Data
    let digest: String
    private let source: CIImage
    private static let renderer = CIContext(options: [.cacheIntermediates: false])
    private static let space = CGColorSpace(name: CGColorSpace.sRGB)!

    private static func thumbnail(_ data: Data) throws -> CGImage {
        let settings: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 2048,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let file = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(file, 0, settings as CFDictionary),
              cg.width > 1, cg.height > 1 else { throw WalkError.invalid }
        return cg
    }

    static func avatarJPEG(_ data: Data) async throws -> Data {
        try await Task.detached(priority: .userInitiated) {
            let image = try thumbnail(data)
            let side = min(image.width, image.height)
            let area = CGRect(x: (image.width - side) / 2, y: (image.height - side) / 2,
                              width: side, height: side)
            guard let square = image.cropping(to: area),
                  let jpeg = UIImage(cgImage: square).jpegData(compressionQuality: 0.92),
                  MediaLimits.acceptsUpload(jpeg.count, video: false) else { throw WalkError.invalid }
            return jpeg
        }.value
    }

    static func read(_ data: Data) async throws -> ColorSample {
        try await Task.detached(priority: .userInitiated) {
            let cg = try thumbnail(data)
            let photo = UIImage(cgImage: cg)
            guard let jpeg = photo.jpegData(compressionQuality: 0.92) else { throw WalkError.invalid }
            return ColorSample(image: photo, jpeg: jpeg,
                               digest: Data(SHA256.hash(data: jpeg)).base64EncodedString(),
                               source: CIImage(cgImage: cg))
        }.value
    }

    func sample(at p: CGPoint) -> Shade? {
        let bounds = source.extent
        let x = min(bounds.width - 1, floor(p.x * bounds.width))
        let y = max(0, bounds.height - 1 - floor(p.y * bounds.height))
        let rect = CGRect(x: x-3, y: y-3, width: 7, height: 7).intersection(bounds)
        guard !rect.isEmpty else { return nil }
        var bytes = [UInt8](repeating: 0, count: 4 * Int(rect.width * rect.height))
        bytes.withUnsafeMutableBytes { buffer in
            if let start = buffer.baseAddress {
                Self.renderer.render(source, toBitmap: start, rowBytes: 4 * Int(rect.width),
                                     bounds: rect, format: .RGBA8, colorSpace: Self.space)
            }
        }
        var r = 0, g = 0, b = 0, n = 0
        for i in stride(from: 0, to: bytes.count, by: 4) where bytes[i+3] > 240 {
            r += Int(bytes[i]); g += Int(bytes[i+1]); b += Int(bytes[i+2]); n += 1
        }
        guard n > 0 else { return nil }
        return Shade(rgb: (r/n) << 16 | (g/n) << 8 | (b/n))
    }

    func suggestion(for target: Shade) async -> CGPoint {
        await Task.detached(priority: .userInitiated) {
            var best = Double.infinity
            var place = CGPoint(x: 0.5, y: 0.5)
            let lab = target.lab
            for row in 0..<14 {
                for col in 0..<14 {
                    let p = CGPoint(x: (Double(col)+0.5)/14, y: (Double(row)+0.5)/14)
                    guard let c = sample(at: p) else { continue }
                    let d = c.lab - lab
                    let value = d.x*d.x + d.y*d.y + d.z*d.z
                    if value < best { place = p; best = value }
                }
            }
            return place
        }.value
    }
}

extension ColorSample {
    func palette() async throws -> [Shade] {
        try await Task.detached(priority: .userInitiated) {
            let side = 48
            let box = self.source.extent
            let scale = CGAffineTransform(scaleX: CGFloat(side) / box.width, y: CGFloat(side) / box.height)
            let reduced = self.source.transformed(by: scale)
            var bytes = [UInt8](repeating: 0, count: side * side * 4)
            bytes.withUnsafeMutableBytes { buffer in
                guard let ptr = buffer.baseAddress else { return }
                Self.renderer.render(reduced, toBitmap: ptr, rowBytes: 4 * side,
                                     bounds: CGRect(x: 0, y: 0, width: CGFloat(side), height: CGFloat(side)),
                                     format: .RGBA8, colorSpace: Self.space)
            }
            var samples: [Shade] = []
            for i in stride(from: 0, to: bytes.count, by: 4) where bytes[i+3] > 240 {
                let rgb = Int(bytes[i]) << 16 | Int(bytes[i+1]) << 8 | Int(bytes[i+2])
                samples.append(Shade(rgb: rgb))
            }
            guard !samples.isEmpty else { throw WalkError.invalid }
            let points = samples.map { $0.lab }
            typealias Point = SIMD3<Double>
            func distance(_ a: Point, _ b: Point) -> Double {
                let d = a - b
                return d.x*d.x + d.y*d.y + d.z*d.z
            }
            var centers = [points.reduce(Point.zero, +) / Double(points.count)]
            while centers.count < 5 {
                var widest = 0.04 * 0.04
                var seed: Point?
                for point in points {
                    let gap = centers.reduce(Double.infinity) { min($0, distance(point, $1)) }
                    if gap > widest { widest = gap; seed = point }
                }
                guard let seed else { break }
                centers.append(seed)
            }
            var groups = [[Int]]()
            for _ in 0..<9 {
                groups = Array(repeating: [], count: centers.count)
                for i in points.indices {
                    let j = centers.indices.min {
                        distance(points[i], centers[$0]) < distance(points[i], centers[$1])
                    } ?? 0
                    groups[j].append(i)
                }
                for j in groups.indices where !groups[j].isEmpty {
                    let total = groups[j].reduce(Point.zero) { $0 + points[$1] }
                    centers[j] = total / Double(groups[j].count)
                }
            }
            var result: [Shade] = []
            for j in groups.indices.sorted(by: { groups[$0].count > groups[$1].count }) {
                guard let i = groups[j].min(by: {
                    distance(points[$0], centers[j]) < distance(points[$1], centers[j])
                }) else { continue }
                if result.allSatisfy({ $0.distance(to: samples[i]) > 0.035 }) { result.append(samples[i]) }
            }
            return result
        }.value
    }
}
