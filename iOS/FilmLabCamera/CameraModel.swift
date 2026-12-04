// SPDX-License-Identifier: GPL-3.0-only
import AVFoundation
import Combine
import CoreImage
import FilmLabCore
import UIKit

struct Look: Identifiable {
    let id: UUID
    let name: String
    let cube: CubeLUT
    init(name: String, cube: CubeLUT) { id = UUID(); self.name = name; self.cube = cube }
}

final class CameraModel: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    static let framing = FilmFraming.portrait
    @Published var preview: UIImage?
    let album = FilmAlbum()
    @Published var message: String?
    @Published var ready = false
    @Published var busy = false
    @Published private(set) var nominalFocalLength: Double?
    @Published private(set) var shutterPulse = 0
    @Published private(set) var archivedFrame: LoadedRoll?
    private var zoom = 1.0
    @Published var fps = 0
    @Published var isSample = false
    private let session = AVCaptureSession()
    private let photos = AVCapturePhotoOutput()
    private let video = AVCaptureVideoDataOutput()
    private let rotationAngle: CGFloat = 90
    private let sessionQueue = DispatchQueue(label: "filmlab.camera")
    private let frameQueue = DispatchQueue(label: "filmlab.frames", qos: .userInitiated)
    private let renderer = ColorRenderer()
    private let lock = NSLock()
    private var lut: CubeLUT?
    private var exposure = 0.0
    private var stock: String?
    private var roll = LoadedRoll(stock: nil, format: .film135, capturedFraming: CameraModel.framing)
    private var format: FilmFormat = .film135
    private var printStock: String?
    private var printEV = 0.0
    private typealias Settings = (lut: CubeLUT?, exposure: Double, stock: String?, frame: Int, format: FilmFormat, recipe: PrintRecipe?, roll: LoadedRoll, zoom: Double)
    private var shot: Settings?
    private var configured = false
    private var wantsRunning = false
    private var capturing = false
    private var pacer = FramePacer()
    private var lastFPS = 0.0
    private var frameCount = 0
    private var sampleImage: CIImage?

    override init() {
        super.init()
        if let saved = album.loadedRoll { roll = saved }
    }

    var nextFrameNumber: Int {
        lock.lock()
        defer { lock.unlock() }
        return roll.frame
    }

    func setLook(_ cube: CubeLUT?, exposureEV: Double, frameStock: String?, format: FilmFormat, printStock: String?, printEV: Double, rollStock: String?, newRoll: Bool = false) {

        lock.lock()
        if newRoll || rollStock != roll.stock || format != roll.format || roll.framing != Self.framing {
            roll = LoadedRoll(stock: rollStock, format: format, capturedFraming: Self.framing)
            album.loadedRoll = roll
        }
        lut = cube
        exposure = exposureEV
        stock = frameStock
        self.format = format
        self.printStock = printStock
        self.printEV = printEV
        lock.unlock()
        if isSample { frameQueue.async { self.renderSample() } }
    }
    private func settings(reserveFrame: Bool = false) -> Settings {
        lock.lock()
        defer { lock.unlock() }
        let capturedRoll = roll
        if reserveFrame {
            roll.frame += 1
            album.loadedRoll = roll
        }
        let recipe = printStock.map {
            PrintRecipe(stock: $0, filmEV: exposure, frameStock: stock,
                        frameNumber: capturedRoll.frame, format: format, printEV: printEV)
        }
        return (lut, exposure, stock, capturedRoll.frame, format, recipe, capturedRoll, zoom)
    }
    func setZoom(_ value: Double) {
        lock.lock()
        zoom = FocalZoom.clamp(value)
        lock.unlock()
        if isSample { frameQueue.async { self.renderSample() } }
    }

    private func applyRotation(to output: AVCaptureOutput) {
        guard let connection = output.connection(with: .video),
              connection.isVideoRotationAngleSupported(rotationAngle) else { return }
        connection.videoRotationAngle = rotationAngle
    }
    func start() {
        if ProcessInfo.processInfo.arguments.contains("--sample") {
            isSample = true
            nominalFocalLength = 24
            frameQueue.async {
                self.sampleImage = CIFilter(name: "CILinearGradient", parameters: [
                    "inputPoint0": CIVector(x: 0, y: 0), "inputPoint1": CIVector(x: 900, y: 1200),
                    "inputColor0": CIColor(red: 0.95, green: 0.55, blue: 0.2),
                    "inputColor1": CIColor(red: 0.08, green: 0.3, blue: 0.55)
                ])!.outputImage!.cropped(to: CGRect(x: 0, y: 0, width: 900, height: 1200))
                self.renderSample()
                DispatchQueue.main.async { self.ready = true }
            }
            return
        }
        sessionQueue.async { self.wantsRunning = true }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: configureAndStart()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { allowed in
                if allowed { self.configureAndStart() } else { self.fail("相机权限未开启，请在系统设置中允许访问。") }
            }
        default: fail("相机权限未开启，请在系统设置中允许访问。")
        }
    }
    func stop() {
        sessionQueue.async {
            self.wantsRunning = false
            if self.session.isRunning { self.session.stopRunning() }
            DispatchQueue.main.async { self.ready = false }
        }
    }
    private func configureAndStart() {
        sessionQueue.async {
            guard self.wantsRunning else { return }
            do {
                if !self.configured {
                    self.session.beginConfiguration()
                    do {
                        self.session.sessionPreset = .photo
                        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else { throw CubeError.invalid("没有可用相机。模拟器请使用样张模式。") }
                        let input = try AVCaptureDeviceInput(device: device)
                        guard self.session.canAddInput(input), self.session.canAddOutput(self.photos) else { throw CubeError.invalid("无法配置相机") }
                        self.session.addInput(input)
                        self.session.addOutput(self.photos)
                        if self.photos.isAppleProRAWSupported {
                            self.photos.isAppleProRAWEnabled = true
                        }
                        let video = self.video
                        video.alwaysDiscardsLateVideoFrames = true
                        video.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
                        video.setSampleBufferDelegate(self, queue: self.frameQueue)
                        guard self.session.canAddOutput(video) else { throw CubeError.invalid("无法配置取景预览") }
                        self.session.addOutput(video)
                        self.applyRotation(to: video)
                        if device.activeFormat.supportedColorSpaces.contains(.sRGB) {
                            try device.lockForConfiguration()
                            device.activeColorSpace = .sRGB
                            device.unlockForConfiguration()
                        }
                        let reportedMM: Double
                        if #available(iOS 26.0, *) { reportedMM = Double(device.nominalFocalLengthIn35mmFilm) }
                        else { reportedMM = 0 }
                        let base = reportedMM > 0 && reportedMM.isFinite ? reportedMM
                            : FocalZoom.estimatedBase(horizontalFieldOfView: Double(device.activeFormat.videoFieldOfView))
                        DispatchQueue.main.async { self.nominalFocalLength = base }
                        self.configured = true
                        self.session.commitConfiguration()
                    } catch { self.session.commitConfiguration(); throw error }
                }
                if !self.session.isRunning { self.session.startRunning() }
                DispatchQueue.main.async { self.ready = true; self.message = nil }
            } catch { self.fail(error.localizedDescription) }
        }
    }
    func capture() {
        guard ready, !busy else { return }
        busy = true
        let selected = settings(reserveFrame: true)
        if isSample {
            shutterPulse += 1
            frameQueue.async {
                guard let image = self.sampleImage else { self.fail("样张尚未就绪"); return }
                guard let data = CIContext().tiffRepresentation(of: image, format: .RGBA16,
                                                                 colorSpace: ColorRenderer.sRGB) else {
                    self.fail("无法保存样张原片")
                    return
                }
                self.write(image, settings: selected, original: data, source: .sample)
            }
            return
        }
        sessionQueue.async {
            guard !self.capturing, self.session.isRunning else { self.fail("相机尚未就绪"); return }
            let formats = self.photos.availableRawPhotoPixelFormatTypes
            guard let rawFormat = formats.first(where: AVCapturePhotoOutput.isAppleProRAWPixelFormat) ?? formats.first else {
                self.fail("当前相机不支持 RAW 拍摄")
                return
            }
            self.capturing = true
            self.shot = selected
            self.applyRotation(to: self.photos)
            let settings = AVCapturePhotoSettings(rawPixelFormatType: rawFormat, processedFormat: nil)
            if AVCapturePhotoOutput.isBayerRAWPixelFormat(rawFormat) {
                settings.photoQualityPrioritization = .speed
            }
            self.photos.capturePhoto(with: settings, delegate: self)
        }
    }
    func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = CACurrentMediaTime()
        guard pacer.shouldRender(at: now), let pixel = CMSampleBufferGetImageBuffer(buffer) else { return }
        var image = CIImage(cvPixelBuffer: pixel)
        let selected = settings()
        let scale = min(1, 960 * selected.zoom / max(image.extent.width, image.extent.height))
        image = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        do {
            let cg = try renderViewfinder(image, settings: selected)
            frameCount += 1
            if now - lastFPS >= 1 { let rate = lastFPS == 0 ? 0 : Int(Double(frameCount) / (now-lastFPS)); frameCount = 0; lastFPS = now; DispatchQueue.main.async { self.fps = rate } }
            DispatchQueue.main.async { self.preview = UIImage(cgImage: cg) }
        } catch { fail(error.localizedDescription) }
    }
    func photoOutput(_ output: AVCapturePhotoOutput, willCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings) {
        DispatchQueue.main.async { self.shutterPulse += 1 }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        sessionQueue.async {
            defer { self.capturing = false; self.shot = nil }
            if let error { self.fail(error.localizedDescription); return }
            guard photo.isRawPhoto, let data = photo.fileDataRepresentation(), let selected = self.shot else {
                self.fail("无法取得 RAW 原片")
                return
            }
            let image = CaptureSource.raw.develop(data, filmEV: selected.exposure)
            self.write(image, settings: selected, original: data, source: .raw)
        }
    }
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        if let error { sessionQueue.async { self.capturing = false; self.shot = nil; self.fail(error.localizedDescription) } }
    }
    private func write(_ image: CIImage?, settings: Settings, original: Data, source: CaptureSource) {
        do {
            let jpeg = image.flatMap { image in
                try? renderer.jpeg(FilmGate.crop(image, format: settings.format, zoom: settings.zoom, framing: settings.roll.framing), lut: settings.lut,
                                   exposureEV: source == .raw ? 0 : settings.exposure,
                                   frameStock: settings.stock, frameNumber: settings.frame, format: settings.format)
            }
            try album.archive(jpeg, original: original, source: source, recipe: settings.recipe, format: settings.format, hasRebate: settings.stock != nil, roll: settings.roll, zoom: settings.zoom)
            DispatchQueue.main.async {
                self.archivedFrame = settings.roll
                self.busy = false
            }
        } catch { fail(error.localizedDescription) }
    }
    private func renderSample() {
        guard let source = sampleImage else { return }
        let selected = settings()
        do {
            let cg = try renderViewfinder(source, settings: selected)
            DispatchQueue.main.async { self.preview = UIImage(cgImage: cg) }
        }
        catch { fail(error.localizedDescription) }
    }
    private func renderViewfinder(_ image: CIImage, settings: Settings) throws -> CGImage {
        let aperture = try FilmGate.crop(image, format: settings.format, zoom: settings.zoom, framing: settings.roll.framing)
        return try renderer.preview(aperture, lut: settings.lut, exposureEV: settings.exposure)
    }
    private func fail(_ text: String) { DispatchQueue.main.async { self.message = text; self.busy = false } }
}
