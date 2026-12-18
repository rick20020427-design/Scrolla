import AppKit

// Real scroll gestures change speed, stop, reverse and may skip a whole viewport.
// Use known document coordinates as the oracle, independent of the matcher's offsets.
func testTrajectories(_ source: CGImage) {
    let viewport = 800
    let width = source.width
    let intervals = [0.04, 0.08, 0.14, 0.07, 0.21, 0.05, 0.34, 0.12]
    var errors = [String]()

    func replay(_ name: String, _ tops: [Int], dx: [Int] = [0], noise: Bool = false) {
        let engine = Engine(.roll)
        var elapsed = 0.0, furthest = 0
        for (i, top) in tops.enumerated() {
            elapsed += intervals[i % intervals.count]
            let x = dx[i % dx.count]
            let view = canvas(width, viewport)!
            view.setFillColor(CGColor(gray: 1, alpha: 1))
            view.fill(CGRect(x: 0, y: 0, width: width, height: viewport))
            let crop = source.cropping(to: CGRect(x: 0, y: top, width: width, height: viewport))!
            view.draw(crop, in: CGRect(x: x, y: 0, width: width, height: viewport))
            if noise {
                // Slight luminance changes as the document renderer redraws the page.
                let rgb = view.data!.assumingMemoryBound(to: UInt8.self)
                for p in 0..<(width * viewport) {
                    let delta = (p * 7 + i * 3) % 5
                    for channel in 0..<3 {
                        let k = 4 * p + channel
                        rgb[k] = UInt8(clamping: Int(rgb[k]) - delta)
                    }
                }
            }
            engine.receive(view.makeImage()!, time: elapsed)
            // In these traces, every forward step is either safely overlapping or
            // a deliberate jump beyond the entire last committed viewport.
            let gap = top >= furthest + viewport
            if !gap { furthest = max(furthest, top) }
            let actual = engine.shots.reduce(0) { $0 + $1.image.height }
            let expected = furthest + viewport
            if actual != expected || (gap != engine.warning) {
                errors.append("\(name)[\(i)] top=\(top) x=\(x) expected \(expected), got \(actual) • \(engine.status)")
            }
        }
        if dx == [0] {
            // Check the entire stitched raster, including every seam, not just its length.
            var y = 0
            for shot in engine.shots {
                let h = shot.image.height
                guard let ref = strip(source, y, h),
                      Raster(ref, roll: false)!.diff(Raster(shot.image, roll: false)!).0 == 0 else {
                    errors.append("\(name) content mismatch at y=\(y)")
                    break
                }
                y += h
            }
        }
        print("TRACE", name, tops.count, "frames,", engine.shots.count, "strips")
    }

    replay("variable speed + bounce", [
        0, 1, 6, 26, 119, 324, 730, 888, 905, 905, 901, 890, 896, 912, 962,
        1172, 1534, 1830, 1840, 1820, 1642, 1360, 1480, 1713, 1852, 2203,
        2687, 3061, 3275, 3300, 3297, 3300, 3300
    ])
    replay("miss + rewind + resume", [
        0, 210, 488, 830, 1930, 1930, 1710, 710, 548, 550, 756, 860, 1120,
        1440, 1793, 2047, 2580, 2830, 3120, 3300
    ])
    replay("horizontal jitter", [0, 124, 277, 573, 720, 699, 748, 1170, 1598],
           dx: [0, 1, 2, 1, 0, -1, -2, -1])
    replay("renderer noise", [0, 109, 373, 340, 455, 650, 1117, 1422], noise: true)
    precondition(errors.isEmpty, errors.joined(separator: "\n"))
    print("PASS nonuniform scrolling, reversals, lost overlap, resumption, jitter and noise")
}
