import SwiftUI
import XCTest
@testable import FitnessAndHealth

/// 将人体肌群图渲染为 PNG（写入临时目录），便于人工检查外观。不比对像素。
@MainActor
final class BodyMapRenderTests: XCTestCase {
    func testRenderBodyMaps() throws {
        let full = Dictionary(uniqueKeysWithValues: Muscle.allCases.enumerated().map { ($1, Double($0 % 3 + 1) * 0.7) })
        let sets: [(String, [Muscle: Double])] = [
            ("none", [:]),
            ("push", [.chest: 2, .triceps: 1, .shoulders: 0.6]),
            ("full", full),
            ("legs", [.quads: 2, .hamstrings: 1, .glutes: 1.2, .calves: 0.6])
        ]
        let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("BodyMapRenders", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for (name, muscles) in sets {
            for scheme in [ColorScheme.light, .dark] {
                let view = BodyMapView(muscles: muscles)
                    .padding()
                    .frame(width: 360)
                    .background(Color(.systemBackground))
                    .environment(\.colorScheme, scheme)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 3
                let image = try XCTUnwrap(renderer.uiImage)
                let url = dir.appendingPathComponent("bodymap-\(name)-\(scheme == .dark ? "dark" : "light").png")
                try image.pngData()?.write(to: url)
            }
        }
        // 放大版，便于检查细节
        let zoom = ImageRenderer(content: BodyMapView(muscles: full).frame(width: 300).background(Color.white))
        zoom.scale = 8
        try XCTUnwrap(zoom.uiImage).pngData()?.write(to: dir.appendingPathComponent("bodymap-full-zoom.png"))
        print("BodyMap renders: \(dir.path)")
    }
}
