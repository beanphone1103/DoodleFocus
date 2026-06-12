import XCTest
import UIKit

final class SpriteAssetTests: XCTestCase {
    private let speciesStates: [String: [(String, String)]] = [
        "bear": [
            ("idle", "happy"),
            ("idle", "default"),
            ("idle", "sad"),
            ("work", "generic"),
            ("work", "study"),
            ("work", "work"),
            ("work", "exercise"),
            ("work", "life")
        ],
        "rabbit": baseStates,
        "cat": baseStates,
        "fox": baseStates,
        "penguin": baseStates,
        "raccoon": baseStates,
        "phoenix": baseStates
    ]

    func testAllR5SpriteFramesExistInAppBundle() {
        let expectedNames = expectedSpriteNames()
        let missingNames = expectedNames.filter { spriteURL(named: $0) == nil }

        XCTAssertEqual(expectedNames.count, 176)
        XCTAssertTrue(missingNames.isEmpty, "Missing R5 sprites: \(missingNames.joined(separator: ", "))")
    }

    func testAllR5SpriteFramesAre400By400PNG() throws {
        for name in expectedSpriteNames() {
            let url = try XCTUnwrap(spriteURL(named: name), "Missing sprite \(name)")
            let image = try XCTUnwrap(UIImage(contentsOfFile: url.path), "Could not load sprite \(name)")

            XCTAssertEqual(image.size.width, 400, "\(name) width should be 400")
            XCTAssertEqual(image.size.height, 400, "\(name) height should be 400")
        }
    }

    func testAllR5SpriteFramesHaveTransparentCanvasCorners() throws {
        let cornerPoints = [
            CGPoint(x: 0, y: 0),
            CGPoint(x: 399, y: 0),
            CGPoint(x: 0, y: 399),
            CGPoint(x: 399, y: 399)
        ]

        for name in expectedSpriteNames() {
            let url = try XCTUnwrap(spriteURL(named: name), "Missing sprite \(name)")
            let image = try XCTUnwrap(UIImage(contentsOfFile: url.path), "Could not load sprite \(name)")
            let alphas = try alphaValues(in: image, at: cornerPoints)

            XCTAssertTrue(
                alphas.allSatisfy { $0 == 0 },
                "\(name) should keep all canvas corners transparent, got alpha values \(alphas)"
            )
        }
    }

    func testR5SpriteSetHasNoUnexpectedMissingFrames() {
        let grouped = Dictionary(grouping: expectedSpriteNames()) { name in
            String(name.dropLast(3))
        }
        let incompleteGroups = grouped
            .filter { _, names in names.count != 4 }
            .map(\.key)
            .sorted()

        XCTAssertEqual(grouped.count, 44)
        XCTAssertTrue(incompleteGroups.isEmpty, "Incomplete R5 animation groups: \(incompleteGroups)")
    }

    func testR5SpriteAnimationFramesStayPositionallyStable() throws {
        for group in expectedSpriteGroups() {
            let boxes = try group.map { name in
                let image = try XCTUnwrap(loadSprite(named: name), "Could not load sprite \(name)")
                let box = try XCTUnwrap(alphaBoundingBox(in: image), "\(name) should contain visible pixels")
                return (name: name, box: box)
            }

            let centerXRange = range(of: boxes.map { $0.box.midX })
            let topRange = range(of: boxes.map { $0.box.minY })
            let bottomRange = range(of: boxes.map { $0.box.maxY })

            XCTAssertLessThanOrEqual(centerXRange, 1, "\(boxes[0].name) group drifts horizontally by \(centerXRange)px")
            XCTAssertLessThanOrEqual(topRange, 1, "\(boxes[0].name) group top edge drifts by \(topRange)px")
            XCTAssertLessThanOrEqual(bottomRange, 1, "\(boxes[0].name) group baseline drifts by \(bottomRange)px")
        }
    }

    func testR5SpriteAnimationFramesKeepConsistentColorMaterial() throws {
        for group in expectedSpriteGroups() {
            let means = try group.map { name in
                let image = try XCTUnwrap(loadSprite(named: name), "Could not load sprite \(name)")
                return try meanRGB(inVisiblePixelsOf: image)
            }
            let maxDelta = maxRGBDistance(in: means)

            XCTAssertLessThanOrEqual(maxDelta, 8, "\(group[0]) group color material drifts by \(maxDelta)")
        }
    }

    func testBearHealingAtlasExistsAndMatchesHatchPetLayout() throws {
        let url = try XCTUnwrap(
            Bundle.main.url(
                forResource: "bear_healing_flow_spritesheet",
                withExtension: "png",
                subdirectory: "Sprites/Atlas"
            ) ?? Bundle.main.url(forResource: "bear_healing_flow_spritesheet", withExtension: "png"),
            "Missing bear hatch-pet atlas"
        )
        let image = try XCTUnwrap(UIImage(contentsOfFile: url.path), "Could not load bear hatch-pet atlas")

        XCTAssertEqual(image.size.width, 1536)
        XCTAssertEqual(image.size.height, 1872)
        XCTAssertEqual(Int(image.size.width) / 8, 192)
        XCTAssertEqual(Int(image.size.height) / 9, 208)
    }

    private func expectedSpriteNames() -> [String] {
        speciesStates.flatMap { species, states in
            states.flatMap { state, activity in
                (1...4).map { frame in
                    "\(species)_\(state)_\(activity)_\(String(format: "%02d", frame))"
                }
            }
        }.sorted()
    }

    private func expectedSpriteGroups() -> [[String]] {
        speciesStates.flatMap { species, states in
            states.map { state, activity in
                (1...4).map { frame in
                    "\(species)_\(state)_\(activity)_\(String(format: "%02d", frame))"
                }
            }
        }
    }

    private func loadSprite(named name: String) -> UIImage? {
        guard let url = spriteURL(named: name) else { return nil }
        return UIImage(contentsOfFile: url.path)
    }

    private func spriteURL(named name: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Sprites")
            ?? Bundle.main.url(forResource: name, withExtension: "png")
    }

    private func alphaValues(in image: UIImage, at points: [CGPoint]) throws -> [UInt8] {
        let (pixels, width, height, bytesPerRow, bytesPerPixel) = try rgbaPixels(in: image)

        return points.map { point in
            let x = min(max(Int(point.x), 0), width - 1)
            let y = min(max(Int(point.y), 0), height - 1)
            return pixels[y * bytesPerRow + x * bytesPerPixel + 3]
        }
    }

    private func alphaBoundingBox(in image: UIImage) throws -> CGRect? {
        let (pixels, width, height, bytesPerRow, bytesPerPixel) = try rgbaPixels(in: image)
        var minX = width
        var minY = height
        var maxX = -1
        var maxY = -1

        for y in 0..<height {
            for x in 0..<width {
                let alpha = pixels[y * bytesPerRow + x * bytesPerPixel + 3]
                guard alpha > 0 else { continue }
                minX = min(minX, x)
                minY = min(minY, y)
                maxX = max(maxX, x)
                maxY = max(maxY, y)
            }
        }

        guard maxX >= minX, maxY >= minY else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }

    private func meanRGB(inVisiblePixelsOf image: UIImage) throws -> SIMD3<Double> {
        let (pixels, width, height, bytesPerRow, bytesPerPixel) = try rgbaPixels(in: image)
        var red = 0.0
        var green = 0.0
        var blue = 0.0
        var count = 0.0

        for y in 0..<height {
            for x in 0..<width {
                let offset = y * bytesPerRow + x * bytesPerPixel
                guard pixels[offset + 3] > 8 else { continue }
                red += Double(pixels[offset])
                green += Double(pixels[offset + 1])
                blue += Double(pixels[offset + 2])
                count += 1
            }
        }

        return SIMD3(red / count, green / count, blue / count)
    }

    private func rgbaPixels(in image: UIImage) throws -> (pixels: [UInt8], width: Int, height: Int, bytesPerRow: Int, bytesPerPixel: Int) {
        let cgImage = try XCTUnwrap(image.cgImage, "Image has no CGImage backing")
        let width = cgImage.width
        let height = cgImage.height
        let bytesPerPixel = 4
        let bytesPerRow = width * bytesPerPixel
        var pixels = [UInt8](repeating: 0, count: height * bytesPerRow)

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let context = try XCTUnwrap(
            CGContext(
                data: &pixels,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ),
            "Could not create bitmap context"
        )
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        return (pixels, width, height, bytesPerRow, bytesPerPixel)
    }

    private func range(of values: [CGFloat]) -> CGFloat {
        guard let min = values.min(), let max = values.max() else { return 0 }
        return max - min
    }

    private func maxRGBDistance(in means: [SIMD3<Double>]) -> Double {
        var maxDistance = 0.0
        for lhs in means {
            for rhs in means {
                let delta = lhs - rhs
                maxDistance = max(maxDistance, sqrt(delta.x * delta.x + delta.y * delta.y + delta.z * delta.z))
            }
        }
        return maxDistance
    }
}

private let baseStates: [(String, String)] = [
    ("idle", "happy"),
    ("idle", "default"),
    ("idle", "sad"),
    ("work", "generic"),
    ("work", "study"),
    ("work", "work")
]
