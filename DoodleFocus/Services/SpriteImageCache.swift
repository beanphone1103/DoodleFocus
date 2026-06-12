import UIKit

@MainActor
final class SpriteImageCache {
    static let shared = SpriteImageCache()

    private var images: [String: UIImage] = [:]
    private var existence: [String: Bool] = [:]
    private var alphaBounds: [String: CGRect] = [:]
    private var atlasFrames: [String: UIImage] = [:]

    private init() {}

    func image(named name: String) -> UIImage? {
        if let cached = images[name] {
            return cached
        }

        guard let image = loadImage(named: name) else {
            existence[name] = false
            return nil
        }

        images[name] = image
        existence[name] = true
        return image
    }

    func spriteExists(named name: String) -> Bool {
        if let cached = existence[name] {
            return cached
        }

        let exists =
            Bundle.main.path(forResource: name, ofType: "png", inDirectory: "Sprites") != nil ||
            UIImage(named: "Sprites/\(name)") != nil ||
            UIImage(named: name) != nil
        existence[name] = exists
        return exists
    }

    func preload(names: [String]) {
        for name in names {
            _ = image(named: name)
        }
    }

    func atlasFrame(imageName: String, row: Int, column: Int, columns: Int, rows: Int) -> UIImage? {
        let key = "\(imageName).\(row).\(column).\(columns)x\(rows)"
        if let cached = atlasFrames[key] {
            return cached
        }

        guard let atlas = loadAtlasImage(named: imageName),
              let cgImage = atlas.cgImage
        else { return nil }

        let cellWidth = cgImage.width / columns
        let cellHeight = cgImage.height / rows
        let rect = CGRect(
            x: CGFloat(column * cellWidth),
            y: CGFloat(row * cellHeight),
            width: CGFloat(cellWidth),
            height: CGFloat(cellHeight)
        )
        guard let cropped = cgImage.cropping(to: rect) else { return nil }

        let frame = UIImage(cgImage: cropped, scale: atlas.scale, orientation: atlas.imageOrientation)
        atlasFrames[key] = frame
        return frame
    }

    func alphaBoundingBox(named name: String) -> CGRect? {
        if let cached = alphaBounds[name] {
            return cached
        }
        guard let image = image(named: name),
              let cgImage = image.cgImage,
              let dataProvider = cgImage.dataProvider,
              let data = dataProvider.data,
              let bytes = CFDataGetBytePtr(data)
        else { return nil }

        let width = cgImage.width
        let height = cgImage.height
        let bytesPerRow = cgImage.bytesPerRow
        let bitsPerPixel = cgImage.bitsPerPixel
        guard bitsPerPixel == 32 else { return nil }

        let alphaOffset = alphaByteOffset(for: cgImage.bitmapInfo)
        var minX = width
        var minY = height
        var maxX = -1
        var maxY = -1

        for y in 0..<height {
            let row = bytes + y * bytesPerRow
            for x in 0..<width {
                let alpha = row[x * 4 + alphaOffset]
                guard alpha > 0 else { continue }
                minX = min(minX, x)
                minY = min(minY, y)
                maxX = max(maxX, x)
                maxY = max(maxY, y)
            }
        }

        guard maxX >= minX, maxY >= minY else { return nil }
        let bounds = CGRect(
            x: minX,
            y: minY,
            width: maxX - minX + 1,
            height: maxY - minY + 1
        )
        alphaBounds[name] = bounds
        return bounds
    }

    private func loadImage(named name: String) -> UIImage? {
        if let path = Bundle.main.path(forResource: name, ofType: "png", inDirectory: "Sprites") {
            return UIImage(contentsOfFile: path)
        }
        return UIImage(named: "Sprites/\(name)") ?? UIImage(named: name)
    }

    private func loadAtlasImage(named name: String) -> UIImage? {
        if let cached = images[name] {
            return cached
        }
        if let path = Bundle.main.path(forResource: name, ofType: "png", inDirectory: "Sprites/Atlas"),
           let image = UIImage(contentsOfFile: path) {
            images[name] = image
            return image
        }
        if let image = UIImage(named: "Sprites/Atlas/\(name)") ?? UIImage(named: name) {
            images[name] = image
            return image
        }
        return nil
    }

    private func alphaByteOffset(for bitmapInfo: CGBitmapInfo) -> Int {
        let alphaInfo = CGImageAlphaInfo(rawValue: bitmapInfo.rawValue & CGBitmapInfo.alphaInfoMask.rawValue)
        let byteOrder = bitmapInfo.intersection(.byteOrderMask)

        switch alphaInfo {
        case .premultipliedFirst, .first:
            return byteOrder == .byteOrder32Little ? 3 : 0
        case .premultipliedLast, .last:
            return byteOrder == .byteOrder32Little ? 0 : 3
        default:
            return 3
        }
    }
}
