import SwiftUI
import AVFoundation
import CoreMotion
import SceneKit
import UIKit
import Vision
import WebKit

struct CloudPriceTag: Identifiable {
    let id = UUID()
    let name: String
    let priceText: String
    let rect: CGRect
}

enum ScanStage {
    case home, capture, processing, explore3D, objectMode, bloomTV
}

extension View {
    @ViewBuilder
    func nativeLiquidGlassCapsule() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.interactive(), in: .capsule)
        } else {
            self.background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(.white.opacity(0.24), lineWidth: 1))
        }
    }

    @ViewBuilder
    func nativeLiquidGlassCard(radius: CGFloat = 28) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: .rect(cornerRadius: radius))
        } else {
            self.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(.white.opacity(0.20), lineWidth: 1))
        }
    }
}

@main
struct ScanTagApp: App {
    var body: some Scene {
        WindowGroup {
            ScanTagRootView()
                .preferredColorScheme(.dark)
        }
    }
}

final class ScanTagEngine: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    @Published var stage: ScanStage = .home
    @Published var statusText = "✦ ScanTag v2.5.0 • Ready"
    @Published var updateBannerText = "✦ ScanTag v2.5.0 • Checking updates..."
    @Published var trackedTvRect: CGRect? = nil
    @Published var updateURL: URL?
    @Published var pointCount = 0
    @Published var tags: [CloudPriceTag] = []
    @Published var selectedTag: CloudPriceTag?
    @Published var showSettings = false
    @Published var lastPreviewImage: UIImage?

    @AppStorage("cloud_provider") var provider = "gemini"
    @AppStorage("cloud_api_key") var apiKey = ""
    @AppStorage("price_currency") var currency = "EUR"

    let session = AVCaptureSession()
    let scene = SCNScene()
    private let cloudNode = SCNNode()
    private let motion = CMMotionManager()
    private let queue = DispatchQueue(label: "scantag.camera")
    private var lastFrame: UIImage?
    private var accumulatedVertices: [SCNVector3] = []
    private var accumulatedColors: [Float] = []
    private var lastCaptureYaw: Double = -999
    private var lastVisionTime: CFAbsoluteTime = 0

    private let openPriceCatalog: [(String, String, String)] = [
        ("printer", "Bambu Lab / 3D Printer", "€799"),
        ("laptop", "MacBook / Laptop", "€1,199"),
        ("computer", "Desktop Workstation", "€1,299"),
        ("monitor", "Studio Display / Monitor", "€599"),
        ("screen", "4K Display", "€449"),
        ("keyboard", "Mechanical Keyboard", "€129"),
        ("mouse", "Wireless Mouse", "€79"),
        ("cellular", "Smartphone", "€899"),
        ("headphone", "Wireless Headphones", "€349"),
        ("chair", "Ergonomic Chair", "€269"),
        ("desk", "Standing Desk", "€399"),
        ("bottle", "Insulated Bottle", "€29")
    ]

    override init() {
        super.init()
        setupScene()
        setupCamera()
        seedDemoCloud()
        checkForUpdates()
    }

    private func setupScene() {
        scene.rootNode.addChildNode(cloudNode)
        let camNode = SCNNode()
        camNode.camera = SCNCamera()
        camNode.camera?.zNear = 0.05
        camNode.camera?.zFar = 50
        camNode.position = SCNVector3(0, 0.3, 3.6)
        scene.rootNode.addChildNode(camNode)

        let ps = SCNParticleSystem()
        ps.birthRate = 28
        ps.particleLifeSpan = 2.0
        ps.particleSize = 0.014
        ps.particleColor = UIColor.cyan.withAlphaComponent(0.7)
        ps.emitterShape = SCNSphere(radius: 1.6)
        cloudNode.addParticleSystem(ps)
    }

    private func setupCamera() {
        queue.async { [weak self] in
            guard let self else { return }
            self.session.beginConfiguration()
            self.session.sessionPreset = .hd1280x720
            if let dev = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
               let inp = try? AVCaptureDeviceInput(device: dev),
               self.session.canAddInput(inp) {
                self.session.addInput(inp)
            }
            let out = AVCaptureVideoDataOutput()
            out.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            out.alwaysDiscardsLateVideoFrames = true
            out.setSampleBufferDelegate(self, queue: self.queue)
            if self.session.canAddOutput(out) { self.session.addOutput(out) }
            self.session.commitConfiguration()
            self.session.startRunning()
        }
    }

    func checkForUpdates() {
        guard let url = URL(string: "https://api.github.com/repos/leobillan/ScanTag/releases/latest") else { return }
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let self, let data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tag = json["tag_name"] as? String else {
                DispatchQueue.main.async { self?.updateBannerText = "✦ ScanTag v1.1.0 • Open-source edition" }
                return
            }
            let html = (json["html_url"] as? String).flatMap(URL.init(string:))
            DispatchQueue.main.async {
                if tag != "v2.5.0" && !tag.isEmpty {
                    self.updateBannerText = "✦ Update available: \(tag) — Tap to get"
                    self.updateURL = html
                } else {
                    self.updateBannerText = "✦ Up to date (ScanTag v2.5.0)"
                }
            }
        }.resume()
    }

    func startNewRoomScan() {
        accumulatedVertices.removeAll()
        accumulatedColors.removeAll()
        pointCount = 0
        lastCaptureYaw = -999
        stage = .capture
        statusText = "✦ Scanning room particles..."
        if motion.isDeviceMotionAvailable {
            motion.deviceMotionUpdateInterval = 1.0 / 30.0
            motion.startDeviceMotionUpdates()
        }
    }

    func finishAndProcessScan() {
        motion.stopDeviceMotionUpdates()
        stage = .processing
        saveRoomToDisk()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            self.stage = .explore3D
            self.statusText = "✦ Full 3D room ready (\(self.pointCount) pts)"
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pb = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let ci = CIImage(cvPixelBuffer: pb)
        let ctx = CIContext()
        guard let cg = ctx.createCGImage(ci, from: ci.extent) else { return }
        let ui = UIImage(cgImage: cg)
        lastFrame = ui
        DispatchQueue.main.async { self.lastPreviewImage = ui }

        if stage == .capture {
            let yaw = motion.deviceMotion?.attitude.yaw ?? 0
            if abs(yaw - lastCaptureYaw) > 0.08 || lastCaptureYaw < -500 {
                lastCaptureYaw = yaw
                appendFrameTo3D(cg: cg, yaw: Float(yaw))
            }
        } else if stage == .objectMode && apiKey.isEmpty {
            let now = CFAbsoluteTimeGetCurrent()
            if now - lastVisionTime > 0.55 {
                lastVisionTime = now
                runZeroKeyVision(cg: cg)
            }
        } else if stage == .bloomTV {
            let now = CFAbsoluteTimeGetCurrent()
            if now - lastVisionTime > 0.15 {
                lastVisionTime = now
                trackTvScreen(cg: cg)
            }
        }
    }

    private func trackTvScreen(cg: CGImage) {
        let req = VNDetectRectanglesRequest { [weak self] request, _ in
            guard let self, let rect = (request.results as? [VNRectangleObservation])?.first else { return }
            let box = rect.boundingBox
            let norm = CGRect(x: box.minX, y: 1.0 - box.maxY, width: box.width, height: box.height)
            DispatchQueue.main.async {
                self.trackedTvRect = norm
                self.statusText = "✦ Bloom TV AR • Screen Locked"
            }
        }
        req.minimumAspectRatio = 1.2
        req.maximumAspectRatio = 2.4
        req.minimumSize = 0.2
        try? VNImageRequestHandler(cgImage: cg, options: [:]).perform([req])
    }

    private func runZeroKeyVision(cg: CGImage) {
        let req = VNClassifyImageRequest { [weak self] request, _ in
            guard let self, let obs = request.results as? [VNClassificationObservation] else { return }
            let top = obs.filter { $0.confidence > 0.18 }.prefix(4)
            var found: [CloudPriceTag] = []
            for (idx, item) in top.enumerated() {
                let idLower = item.identifier.lowercased()
                if let match = self.openPriceCatalog.first(where: { idLower.contains($0.0) }) {
                    let yOff = 0.35 + CGFloat(idx) * 0.14
                    let formattedPrice = self.convertPrice(match.2)
                    found.append(CloudPriceTag(
                        name: match.1,
                        priceText: formattedPrice,
                        rect: CGRect(x: 0.25, y: yOff, width: 0.5, height: 0.22)
                    ))
                }
            }
            DispatchQueue.main.async {
                if !found.isEmpty {
                    self.tags = found
                    self.statusText = "✦ Open-source AI: \(found.count) priced items"
                }
            }
        }
        try? VNImageRequestHandler(cgImage: cg, options: [:]).perform([req])
    }

    private func convertPrice(_ eurStr: String) -> String {
        let digits = eurStr.filter { $0.isNumber }
        guard let eur = Double(digits) else { return eurStr }
        switch currency {
        case "USD": return "$\(Int(eur * 1.08))"
        case "CHF": return "CHF \(Int(eur * 0.96))"
        default: return eurStr
        }
    }

    private func appendFrameTo3D(cg: CGImage, yaw: Float) {
        let w = 96, h = 64
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let ptr = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return }

        let cosY = cos(-yaw), sinY = sin(-yaw)
        var newV: [SCNVector3] = []
        var newC: [Float] = []
        for y in stride(from: 0, to: h, by: 2) {
            for x in stride(from: 0, to: w, by: 2) {
                let idx = (y * w + x) * 4
                let r = Float(ptr[idx]) / 255.0
                let g = Float(ptr[idx + 1]) / 255.0
                let b = Float(ptr[idx + 2]) / 255.0
                let lum = 0.299 * r + 0.587 * g + 0.114 * b
                let zCam = 1.2 + (1.0 - lum) * 2.2
                let xCam = (Float(x) / Float(w) - 0.5) * zCam * 1.1
                let yCam = -(Float(y) / Float(h) - 0.5) * zCam * 0.8
                let wx = xCam * cosY + zCam * sinY
                let wz = -xCam * sinY + zCam * cosY
                newV.append(SCNVector3(wx, yCam, -wz))
                newC.append(contentsOf: [r, g, b, 1.0])
            }
        }
        DispatchQueue.main.async {
            if self.accumulatedVertices.count > 160_000 {
                self.accumulatedVertices.removeFirst(newV.count)
                self.accumulatedColors.removeFirst(newC.count)
            }
            self.accumulatedVertices.append(contentsOf: newV)
            self.accumulatedColors.append(contentsOf: newC)
            self.pointCount = self.accumulatedVertices.count
            self.rebuildGeometry()
        }
    }

    private func seedDemoCloud() {
        for i in 0..<2400 {
            let a = Float(i % 120) * (.pi * 2.0 / 120.0)
            let row = Float(i / 120) / 20.0 - 0.5
            let r: Float = 2.0 + 0.25 * sin(a * 4)
            accumulatedVertices.append(SCNVector3(r * cos(a), row * 1.6, r * sin(a)))
            accumulatedColors.append(contentsOf: [0.2, 0.75, 1.0, 1.0])
        }
        pointCount = accumulatedVertices.count
        rebuildGeometry()
    }

    private func rebuildGeometry() {
        let count = accumulatedVertices.count
        guard count > 0 else { return }
        let vData = Data(bytes: accumulatedVertices, count: count * MemoryLayout<SCNVector3>.size)
        let cData = Data(bytes: accumulatedColors, count: count * 4 * MemoryLayout<Float>.size)
        let vSrc = SCNGeometrySource(data: vData, semantic: .vertex, vectorCount: count, usesFloatComponents: true, componentsPerVector: 3, bytesPerComponent: 4, dataOffset: 0, dataStride: MemoryLayout<SCNVector3>.size)
        let cSrc = SCNGeometrySource(data: cData, semantic: .color, vectorCount: count, usesFloatComponents: true, componentsPerVector: 4, bytesPerComponent: 4, dataOffset: 0, dataStride: 16)
        let indices = (0..<Int32(count)).map { $0 }
        let iData = Data(bytes: indices, count: indices.count * 4)
        let el = SCNGeometryElement(data: iData, primitiveType: .point, primitiveCount: count, bytesPerIndex: 4)
        el.pointSize = 4.5
        el.minimumPointScreenSpaceRadius = 2
        el.maximumPointScreenSpaceRadius = 10
        let geom = SCNGeometry(sources: [vSrc, cSrc], elements: [el])
        let mat = SCNMaterial()
        mat.lightingModel = .constant
        geom.materials = [mat]
        cloudNode.geometry = geom
    }

    func saveRoomToDisk() {
        let doc = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let url = doc.appendingPathComponent("saved_room.ply")
        var lines = ["ply", "format ascii 1.0", "element vertex \(accumulatedVertices.count)", "property float x", "property float y", "property float z", "property uchar red", "property uchar green", "property uchar blue", "end_header"]
        for (i, v) in accumulatedVertices.enumerated() {
            let c = i * 4
            lines.append(String(format: "%.3f %.3f %.3f %d %d %d", v.x, v.y, v.z,
                                Int(accumulatedColors[c] * 255), Int(accumulatedColors[c+1] * 255), Int(accumulatedColors[c+2] * 255)))
        }
        try? lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
    }

    func revisitSavedRoom() {
        let doc = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let url = doc.appendingPathComponent("saved_room.ply")
        if let text = try? String(contentsOf: url, encoding: .utf8) {
            let lines = text.components(separatedBy: .newlines)
            if let endIdx = lines.firstIndex(of: "end_header") {
                var verts: [SCNVector3] = []
                var cols: [Float] = []
                for l in lines.dropFirst(endIdx + 1) {
                    let p = l.split(separator: " ")
                    if p.count >= 6, let x = Float(p[0]), let y = Float(p[1]), let z = Float(p[2]) {
                        verts.append(SCNVector3(x, y, z))
                        cols.append(contentsOf: [(Float(p[3]) ?? 255)/255, (Float(p[4]) ?? 255)/255, (Float(p[5]) ?? 255)/255, 1])
                    }
                }
                accumulatedVertices = verts; accumulatedColors = cols
                pointCount = verts.count; rebuildGeometry()
                stage = .explore3D
                statusText = "✦ Revisiting saved room (\(verts.count) pts)"
                return
            }
        }
        stage = .explore3D
        statusText = "✦ Exploring 3D room"
    }
}

struct ScanTagRootView: View {
    @StateObject private var engine = ScanTagEngine()

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color.black, Color(red: 0.04, green: 0.06, blue: 0.12), Color.black],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()

            if engine.stage == .home {
                HomeMenuView(engine: engine)
            } else {
                ScannerStageView(engine: engine)
            }
        }
        .sheet(item: $engine.selectedTag) { tag in
            PriceWebSheet(tag: tag)
        }
        .sheet(isPresented: $engine.showSettings) {
            SettingsSheet(provider: $engine.provider, apiKey: $engine.apiKey, currency: $engine.currency)
        }
    }
}

struct HomeMenuView: View {
    @ObservedObject var engine: ScanTagEngine

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 8) {
                    Image(systemName: "arkit")
                        .font(.system(size: 46, weight: .light))
                        .foregroundStyle(.cyan)
                        .padding(18)
                        .nativeLiquidGlassCard(radius: 26)

                    Text("ScanTag")
                        .font(.largeTitle.weight(.light))
                    Text("3D room scanner & instant price halo")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 18)

                // Prominent Liquid Glass Update Banner
                Button {
                    if let u = engine.updateURL { UIApplication.shared.open(u) }
                } label: {
                    HStack {
                        Text(engine.updateBannerText)
                            .font(.footnote.bold())
                            .foregroundStyle(.cyan)
                        Spacer()
                        Image(systemName: "arrow.up.right.circle.fill")
                            .foregroundStyle(.cyan)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 12)
                }
                .nativeLiquidGlassCapsule()

                VStack(alignment: .leading, spacing: 12) {
                    Text("Full 3D room scan")
                        .font(.title3.bold())
                    Text("Capture your room with 3D particles, process it into a navigable room, and inspect objects.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button {
                        engine.startNewRoomScan()
                    } label: {
                        Label("Start 3D room scan", systemImage: "sparkles")
                            .font(.headline)
                            .frame(maxWidth: .infinity).padding(.vertical, 14)
                    }
                    .nativeLiquidGlassCapsule()
                }
                .padding(18)
                .nativeLiquidGlassCard(radius: 28)

                VStack(alignment: .leading, spacing: 12) {
                    Text("Explore & object pricing")
                        .font(.title3.bold())
                    Text("Works out of the box with zero API key — open-source AI + ColorOS luminous price halo.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button {
                        engine.stage = .objectMode
                    } label: {
                        Label("Object mode (halo & prices)", systemImage: "tag.circle.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity).padding(.vertical, 14)
                    }
                    .nativeLiquidGlassCapsule()

                    Button {
                        engine.stage = .bloomTV
                    } label: {
                        Label("Bloom TV AR (Point at TV)", systemImage: "tv.fill")
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity).padding(.vertical, 12)
                    }
                    .nativeLiquidGlassCapsule()

                    Button {
                        engine.revisitSavedRoom()
                    } label: {
                        Label("Revisit saved 3D room", systemImage: "arrow.counterclockwise")
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity).padding(.vertical, 12)
                    }
                    .nativeLiquidGlassCapsule()
                }
                .padding(18)
                .nativeLiquidGlassCard(radius: 28)

                Button {
                    engine.showSettings = true
                } label: {
                    Label("Optional Cloud AI Settings", systemImage: "gearshape")
                        .font(.footnote)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                }
                .nativeLiquidGlassCapsule()
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
    }
}

struct ScannerStageView: View {
    @ObservedObject var engine: ScanTagEngine

    var body: some View {
        ZStack {
            // Viewport
            ZStack {
                if engine.stage == .bloomTV, let img = engine.lastPreviewImage {
                    GeometryReader { geo in
                        ZStack {
                            Image(uiImage: img).resizable().scaledToFill()
                                .frame(width: geo.size.width, height: geo.size.height).clipped()
                            if let tv = engine.trackedTvRect {
                                TimelineView(.animation) { tl in
                                    let t = tl.date.timeIntervalSinceReferenceDate
                                    let c1 = Color(hue: (t * 0.15).truncatingRemainder(dividingBy: 1.0), saturation: 0.85, brightness: 0.95)
                                    let c2 = Color(hue: (t * 0.15 + 0.35).truncatingRemainder(dividingBy: 1.0), saturation: 0.9, brightness: 0.95)
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(LinearGradient(colors: [c1, c2], startPoint: .topLeading, endPoint: .bottomTrailing))
                                        .overlay(Text("✦ Bloom TV AR").font(.caption.bold()).foregroundStyle(.white))
                                        .shadow(color: c1.opacity(0.85), radius: 28)
                                        .frame(width: tv.width * geo.size.width, height: tv.height * geo.size.height)
                                        .position(x: tv.midX * geo.size.width, y: tv.midY * geo.size.height)
                                }
                            } else {
                                Text("Point camera at your TV for Bloom TV AR")
                                    .font(.caption.bold()).padding(12).nativeLiquidGlassCapsule()
                            }
                        }
                    }
                } else if engine.stage == .objectMode, let img = engine.lastPreviewImage {
                    GeometryReader { geo in
                        ZStack {
                            Image(uiImage: img).resizable().scaledToFill()
                                .frame(width: geo.size.width, height: geo.size.height).clipped()
                            ForEach(engine.tags) { tag in
                                Button {
                                    engine.selectedTag = tag
                                } label: {
                                    VStack(spacing: 6) {
                                        Text("\(tag.name) • \(tag.priceText)")
                                            .font(.caption.bold())
                                            .padding(.horizontal, 14).padding(.vertical, 8)
                                            .nativeLiquidGlassCapsule()
                                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                                            .stroke(Color.cyan, lineWidth: 2.5)
                                            .shadow(color: .cyan.opacity(0.8), radius: 12)
                                            .frame(width: 150, height: 90)
                                    }
                                }
                                .position(x: tag.rect.midX * geo.size.width, y: tag.rect.midY * geo.size.height)
                            }
                        }
                    }
                } else {
                    SceneKitView(scene: engine.scene)
                }

                if engine.stage == .processing {
                    VStack(spacing: 12) {
                        ProgressView().tint(.cyan)
                        Text("✦ Processing 3D room scan...")
                            .font(.headline).foregroundStyle(.cyan)
                        Text("Aligning particles & tagging objects")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(24)
                    .nativeLiquidGlassCard(radius: 26)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).stroke(.white.opacity(0.22), lineWidth: 1))
            .padding(.horizontal, 10)
            .padding(.vertical, 8)

            // Floating Liquid Glass HUD
            VStack {
                HStack {
                    Button { engine.stage = .home } label: {
                        Label("Menu", systemImage: "chevron.left")
                            .font(.subheadline.bold())
                            .padding(.horizontal, 12).padding(.vertical, 8)
                    }
                    .nativeLiquidGlassCapsule()
                    Spacer()
                    Text("\(engine.pointCount / 1000)k pts")
                        .font(.caption.monospacedDigit().bold())
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .nativeLiquidGlassCapsule()
                }
                .padding(.horizontal, 18)

                Spacer()

                Text(engine.statusText)
                    .font(.caption.bold())
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .nativeLiquidGlassCapsule()

                HStack(spacing: 10) {
                    if engine.stage == .capture {
                        Button { engine.finishAndProcessScan() } label: {
                            Label("Finish & Process 3D", systemImage: "checkmark.circle.fill")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity).padding(.vertical, 12)
                        }
                        .nativeLiquidGlassCapsule()
                    } else {
                        Button { engine.stage = .explore3D } label: {
                            Label("3D Room", systemImage: "arkit")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity).padding(.vertical, 12)
                        }
                        .nativeLiquidGlassCapsule()

                        Button { engine.stage = .objectMode } label: {
                            Label("Objects", systemImage: "tag.circle.fill")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity).padding(.vertical, 12)
                        }
                        .nativeLiquidGlassCapsule()

                        Button { engine.stage = .bloomTV } label: {
                            Label("TV", systemImage: "tv.fill")
                                .font(.subheadline.bold())
                                .padding(.horizontal, 14).padding(.vertical, 12)
                        }
                        .nativeLiquidGlassCapsule()
                    }
                }
                .padding(10)
                .nativeLiquidGlassCard(radius: 28)
                .padding(.horizontal, 16)
            }
            .padding(.vertical, 12)
        }
    }
}

struct SceneKitView: UIViewRepresentable {
    let scene: SCNScene
    func makeUIView(context: Context) -> SCNView {
        let v = SCNView()
        v.scene = scene
        v.allowsCameraControl = true
        v.backgroundColor = .black
        return v
    }
    func updateUIView(_ uiView: SCNView, context: Context) {}
}

struct PriceWebSheet: View {
    let tag: CloudPriceTag
    var body: some View {
        NavigationStack {
            WebSheetView(query: "\(tag.name) price")
                .navigationTitle("\(tag.name) • \(tag.priceText)")
                .navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct WebSheetView: UIViewRepresentable {
    let query: String
    func makeUIView(context: Context) -> WKWebView {
        let wv = WKWebView()
        let q = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        if let u = URL(string: "https://www.google.com/search?tbm=shop&q=\(q)") {
            wv.load(URLRequest(url: u))
        }
        return wv
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

struct SettingsSheet: View {
    @Binding var provider: String
    @Binding var apiKey: String
    @Binding var currency: String
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section("Currency") {
                    Picker("Price Currency", selection: $currency) {
                        Text("EUR (€)").tag("EUR")
                        Text("USD ($)").tag("USD")
                        Text("CHF").tag("CHF")
                    }.pickerStyle(.segmented)
                }
                Section("Open-source AI (Default)") {
                    Text("Apple Vision + local catalog works immediately with zero API key.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Optional Cloud AI Boost") {
                    Picker("Provider", selection: $provider) {
                        Text("Gemini 2.5 Flash").tag("gemini")
                        Text("OpenAI GPT-4o-mini").tag("openai")
                        Text("OpenRouter Vision").tag("openrouter")
                    }
                    SecureField("Optional API Key", text: $apiKey)
                }
            }
            .navigationTitle("ScanTag AI Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
