// Renders an SVG to a square PNG with WebKit, the engine Safari uses, so
// gradients, shadows and blurs come out as designed (AppKit's own SVG
// loader drops filters). The background stays transparent.
//
// Usage:
//   swift scripts/render-svg.swift <in.svg> <out.png> <pixels>
import AppKit
import WebKit

@MainActor
final class Renderer: NSObject, WKNavigationDelegate {
    let view: WKWebView
    let pixels: Int
    let output: URL

    init(pixels: Int, output: URL) {
        self.pixels = pixels
        self.output = output
        let points = CGFloat(pixels) / 2  // WebKit snapshots at 2x
        view = WKWebView(frame: NSRect(x: 0, y: 0, width: points, height: points))
        super.init()
        view.setValue(false, forKey: "drawsBackground")
        view.navigationDelegate = self
    }

    func load(_ svg: String) {
        let points = pixels / 2
        let sized = svg.replacingOccurrences(
            of: #"width="1024" height="1024""#, with: #"width="100%" height="100%""#)
        view.loadHTMLString(
            "<html><body style='margin:0;background:transparent'>"
                + "<div style='width:\(points)px;height:\(points)px'>\(sized)</div></body></html>",
            baseURL: nil)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation?) {
        let configuration = WKSnapshotConfiguration()
        configuration.snapshotWidth = NSNumber(value: Double(pixels) / 2)
        webView.takeSnapshot(with: configuration) { [pixels, output] image, _ in
            exit(Self.write(image, pixels: pixels, to: output) ? 0 : 1)
        }
    }

    /// Draws the snapshot into an exactly `pixels`-square PNG at `output`.
    private static func write(_ image: NSImage?, pixels: Int, to output: URL) -> Bool {
        guard let data = image?.tiffRepresentation,
            let snapshot = NSBitmapImageRep(data: data),
            let target = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return false }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: target)
        NSGraphicsContext.current?.imageInterpolation = .high
        snapshot.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
        NSGraphicsContext.restoreGraphicsState()
        guard let png = target.representation(using: .png, properties: [:]) else { return false }
        return (try? png.write(to: output)) != nil
    }
}

let arguments = CommandLine.arguments
guard arguments.count == 4, let pixels = Int(arguments[3]), pixels > 0,
    let svg = try? String(contentsOfFile: arguments[1], encoding: .utf8)
else {
    FileHandle.standardError.write(
        Data("usage: render-svg.swift <in.svg> <out.png> <pixels>\n".utf8))
    exit(1)
}
MainActor.assumeIsolated {
    let renderer = Renderer(pixels: pixels, output: URL(fileURLWithPath: arguments[2]))
    renderer.load(svg)
    DispatchQueue.main.asyncAfter(deadline: .now() + 30) {
        FileHandle.standardError.write(Data("render-svg: timed out\n".utf8))
        exit(2)
    }
    withExtendedLifetime(renderer) { NSApplication.shared.run() }
}
