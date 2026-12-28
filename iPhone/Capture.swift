import AVFoundation
import Combine
import CoreImage
import Foundation
import ImageIO

/// Front camera only. AVAssetWriter and frame extraction share one serial queue.
final class Capture: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "PulseQuest.camera", qos: .userInitiated)
    private let context = CIContext(options: [.cacheIntermediates: false])
    private var writer: AVAssetWriter?
    private var input: AVAssetWriterInput?
    private var lastPTS = CMTime.zero
    private var lastSample = -1.0
    private var filename: URL?
    private var shot: ((Data) -> Void)?
    private var valid = false
    private var count = 0
    private var elapsedOffset = 0.0
    private var started = 0.0
    private var running = false
    private let output = AVCaptureVideoDataOutput()
    var problem: ((String) -> Void)?
    func open(file: URL, frame: @escaping (Data) -> Void) async throws {
        guard await AVCaptureDevice.requestAccess(for: .video) else {
            throw ServiceError.message("Turn on Camera access in Settings, or train without recording.")
        }
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            queue.async {
                do {
                    #if os(iOS)
                        guard
                            let camera = AVCaptureDevice.default(
                                .builtInWideAngleCamera, for: .video, position: .front)
                        else { throw ServiceError.message("No front camera available.") }
                    #else
                        guard let camera = AVCaptureDevice.default(for: .video) else {
                            throw ServiceError.message("No camera available.")
                        }
                    #endif
                    let device = try AVCaptureDeviceInput(device: camera)
                    self.session.beginConfiguration()
                    if self.session.canSetSessionPreset(.vga640x480) {
                        self.session.sessionPreset = .vga640x480
                    }
                    guard self.session.canAddInput(device) else {
                        self.session.commitConfiguration()
                        throw ServiceError.message("Camera already in use.")
                    }
                    self.session.addInput(device)
                    self.output.alwaysDiscardsLateVideoFrames = true
                    self.output.videoSettings = [
                        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
                    ]
                    self.output.setSampleBufferDelegate(self, queue: self.queue)
                    guard self.session.canAddOutput(self.output) else {
                        self.session.commitConfiguration()
                        throw ServiceError.message("Camera output unavailable.")
                    }
                    self.session.addOutput(self.output)
                    #if os(iOS)
                        if let link = self.output.connection(with: .video) {
                            if link.isVideoRotationAngleSupported(90) { link.videoRotationAngle = 90 }
                            if link.isVideoMirroringSupported {
                                link.automaticallyAdjustsVideoMirroring = false
                                link.isVideoMirrored = false
                            }
                        }
                    #endif
                    self.session.commitConfiguration()
                    self.filename = file
                    self.shot = frame
                    self.valid = true
                    self.session.startRunning()
                    guard self.session.isRunning else {
                        throw ServiceError.message(
                            "Camera unavailable. Check access or train without recording.")
                    }
                    done.resume()
                } catch { done.resume(throwing: error) }
            }
        }
    }
    func setRunning(_ run: Bool, elapsed: Double) {
        queue.async {
            self.running = run
            self.elapsedOffset = elapsed
            self.started = ProcessInfo.processInfo.systemUptime
        }
    }
    func captureOutput(
        _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection
    ) {
        guard valid, running, let url = filename, let pixel = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            return
        }
        let elapsed = elapsedOffset + ProcessInfo.processInfo.systemUptime - started
        do {
            if writer == nil {
                let file = try AVAssetWriter(outputURL: url, fileType: .mp4)
                let settings: [String: Any] = [
                    AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: CVPixelBufferGetWidth(pixel),
                    AVVideoHeightKey: CVPixelBufferGetHeight(pixel),
                    AVVideoCompressionPropertiesKey: [
                        AVVideoAverageBitRateKey: 640000, AVVideoExpectedSourceFrameRateKey: 15,
                    ],
                ]
                let stream = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
                stream.expectsMediaDataInRealTime = true
                guard file.canAdd(stream) else { throw ServiceError.message("Recording format unavailable.") }
                file.add(stream)
                guard file.startWriting() else {
                    throw ServiceError.message("Cannot start recording. Check storage.")
                }
                file.startSession(atSourceTime: .zero)
                writer = file
                input = stream
                #if os(iOS)
                    try? FileManager.default.setAttributes(
                        [.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
                #endif
            }
            if let input, input.isReadyForMoreMediaData, elapsed - lastPTS.seconds >= 1.0 / 16 {
                let stamp = CMTime(seconds: elapsed, preferredTimescale: 600)
                var timing = CMSampleTimingInfo(
                    duration: CMTime(value: 1, timescale: 15), presentationTimeStamp: stamp,
                    decodeTimeStamp: .invalid)
                var timed: CMSampleBuffer?
                let result = CMSampleBufferCreateCopyWithNewTiming(
                    allocator: kCFAllocatorDefault, sampleBuffer: sampleBuffer, sampleTimingEntryCount: 1,
                    sampleTimingArray: &timing, sampleBufferOut: &timed)
                if result == noErr, let timed {
                    guard input.append(timed) else {
                        throw ServiceError.message("Recording stopped. Check free storage.")
                    }
                    count += 1
                    lastPTS = stamp
                }
            }
            if elapsed - lastSample >= 0.42 {
                lastSample = elapsed
                let im = CIImage(cvPixelBuffer: pixel)
                let scale = min(1.0, 560.0 / max(im.extent.height, im.extent.width))
                let small = im.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
                if let data = context.jpegRepresentation(
                    of: small, colorSpace: CGColorSpaceCreateDeviceRGB(),
                    options: [.init(rawValue: kCGImageDestinationLossyCompressionQuality as String): 0.62])
                {
                    shot?(data)
                }
            }
        } catch {
            valid = false
            problem?(error.localizedDescription)
        }
    }
    func close() async -> String? {
        await withCheckedContinuation { done in
            queue.async {
                self.valid = false
                self.running = false
                self.shot = nil
                if self.session.isRunning { self.session.stopRunning() }
                let file = self.filename
                guard let writer = self.writer, self.count > 0, writer.status == .writing else {
                    self.writer?.cancelWriting()
                    if let file { try? FileManager.default.removeItem(at: file) }
                    done.resume(returning: nil)
                    return
                }
                self.input?.markAsFinished()
                writer.finishWriting {
                    if writer.status == .completed {
                        done.resume(returning: file?.lastPathComponent)
                    } else {
                        if let file { try? FileManager.default.removeItem(at: file) }
                        done.resume(returning: nil)
                    }
                }
            }
        }
    }
}
