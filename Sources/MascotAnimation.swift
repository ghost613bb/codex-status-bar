import AppKit
import ImageIO

struct MascotFrame {
    let image: NSImage
    let duration: TimeInterval
}

// 一次解码整组 GIF 帧，保留每个动作的停顿时间。
func loadMascotFrames(from url: URL, height: CGFloat) -> [MascotFrame] {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return [] }
    var frames: [MascotFrame] = []
    for index in 0..<CGImageSourceGetCount(source) {
        guard let bitmap = CGImageSourceCreateImageAtIndex(source, index, nil) else { return [] }
        let width = height * CGFloat(bitmap.width) / CGFloat(bitmap.height)
        let image = NSImage(cgImage: bitmap, size: NSSize(width: width, height: height))
        let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
        let duration = gif?[kCGImagePropertyGIFDelayTime] as? Double ?? 0.1
        frames.append(MascotFrame(image: image, duration: max(0.02, duration)))
    }
    return frames
}
