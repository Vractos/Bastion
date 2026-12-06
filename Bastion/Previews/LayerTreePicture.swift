#if DEBUG
    import AppKit
    import Metal
    import QuartzCore

    /// Draws layers into a PNG inside this process, with Core Animation's own renderer.
    ///
    /// Gotcha: `NSView.cacheDisplay` and `CALayer.render(in:)` leave out everything the window
    /// server composites, Liquid Glass above all: the thumb of a segmented picker vanished and
    /// a glass button lost its background and its label. `CARenderer` draws them.
    ///
    /// Gotcha: it still does not draw a *tint* on glass. The accent-coloured primary button
    /// and the "on" side of a tinted switch come out as neutral grey glass, the button with a
    /// light label. Tried and ruled out: the active-window state, a longer settling time.
    struct LayerTreePicture {
        enum Failure: LocalizedError {
            case noGraphicsDevice
            case noImage

            var errorDescription: String? {
                switch self {
                case .noGraphicsDevice: "Could not set up Metal to draw into."
                case .noImage: "Could not turn the drawn picture into a PNG."
                }
            }
        }

        /// The size in points.
        let size: CGSize
        /// Pixels per point.
        let scale: CGFloat
        /// Whether the layers' coordinates start at the top, as in a flipped view.
        let isFlipped: Bool
        let background: CGColor

        /// Gotcha: the layers are moved out of their view to be drawn, and do not go back.
        /// The view they came from is of no use afterwards.
        func png(taking layers: [CALayer]) throws(Failure) -> Data {
            let width = Int((size.width * scale).rounded())
            let height = Int((size.height * scale).rounded())
            let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false
            )
            descriptor.usage = [.renderTarget, .shaderRead]
            descriptor.storageMode = .shared
            guard let colorSpace,
                  let device = MTLCreateSystemDefaultDevice(),
                  let queue = device.makeCommandQueue(),
                  let texture = device.makeTexture(descriptor: descriptor)
            else {
                throw .noGraphicsDevice
            }

            let renderer = CARenderer(
                mtlTexture: texture,
                options: [kCARendererColorSpace: colorSpace, kCARendererMetalCommandQueue: queue]
            )
            renderer.layer = rootLayer(holding: layers)
            renderer.bounds = CGRect(x: 0, y: 0, width: width, height: height)
            CATransaction.flush()
            renderer.beginFrame(atTime: CACurrentMediaTime(), timeStamp: nil)
            renderer.addUpdate(renderer.bounds)
            renderer.render()
            renderer.endFrame()
            // The renderer's drawing is queued on `queue`; an empty buffer behind it is the
            // way to wait until the texture is complete.
            guard let barrier = queue.makeCommandBuffer() else {
                throw .noGraphicsDevice
            }
            barrier.commit()
            barrier.waitUntilCompleted()

            return try png(from: texture, colorSpace: colorSpace)
        }

        /// A root the size of the picture in pixels, holding the layers scaled up from points.
        private func rootLayer(holding layers: [CALayer]) -> CALayer {
            let root = CALayer()
            root.frame = CGRect(x: 0, y: 0, width: size.width * scale, height: size.height * scale)
            root.backgroundColor = background

            let points = CALayer()
            points.anchorPoint = .zero
            points.bounds = CGRect(origin: .zero, size: size)
            points.position = .zero
            points.isGeometryFlipped = isFlipped
            points.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
            root.addSublayer(points)
            for layer in layers {
                points.addSublayer(layer)
            }
            return root
        }

        private func png(from texture: any MTLTexture, colorSpace: CGColorSpace) throws(Failure) -> Data {
            let bytesPerRow = texture.width * 4
            var pixels = [UInt8](repeating: 0, count: bytesPerRow * texture.height)
            // Gotcha: Core Animation's first row is the bottom one, a picture's is the top
            // one, so the rows are read in reverse.
            for row in 0..<texture.height {
                pixels.withUnsafeMutableBytes { buffer in
                    guard let start = buffer.baseAddress else {
                        return
                    }
                    texture.getBytes(
                        start + (texture.height - 1 - row) * bytesPerRow,
                        bytesPerRow: bytesPerRow,
                        from: MTLRegionMake2D(0, row, texture.width, 1),
                        mipmapLevel: 0
                    )
                }
            }
            let layout = CGBitmapInfo.byteOrder32Little.union(
                CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue)
            )
            guard let provider = CGDataProvider(data: Data(pixels) as CFData),
                  let image = CGImage(
                      width: texture.width, height: texture.height, bitsPerComponent: 8, bitsPerPixel: 32,
                      bytesPerRow: bytesPerRow, space: colorSpace, bitmapInfo: layout, provider: provider,
                      decode: nil, shouldInterpolate: false, intent: .defaultIntent
                  )
            else {
                throw .noImage
            }
            let bitmap = NSBitmapImageRep(cgImage: image)
            bitmap.size = size
            guard let png = bitmap.representation(using: .png, properties: [:]) else {
                throw .noImage
            }
            return png
        }
    }
#endif
