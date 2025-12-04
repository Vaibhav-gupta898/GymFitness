//
//  PoseDetection.swift
//  GymFitness
//
//  Camera capture + Vision pose request scaffolding.
//

import Foundation
import AVFoundation
import Vision
import CoreGraphics
import Combine

// NOTE: This class is written so you can plug in a lightweight pose model (e.g. MoveNet / PoseNet).
// Replace VNDetectHumanBodyPoseRequest with a CoreML-based VNCoreMLRequest if you have a custom model.

final class PoseDetector: NSObject, ObservableObject {
    @Published var latestObservation: VNHumanBodyPoseObservation?
    @Published var formQuality: FormQuality = .good
    @Published var statusText: String = "Align yourself in frame and start moving."

    private let captureSession = AVCaptureSession()
    private let videoOutput = AVCaptureVideoDataOutput()
    private let queue = DispatchQueue(label: "PoseDetectorQueue")

    private var currentExercise: ExerciseType = .squat
    private var useFrontCamera: Bool = false

    func configure(exercise: ExerciseType) {
        currentExercise = exercise
        setupSessionIfNeeded()
    }

    func setExercise(_ exercise: ExerciseType) {
        currentExercise = exercise
    }

    func toggleCamera() {
        useFrontCamera.toggle()
        reconfigureForCurrentCamera()
    }

    func session() -> AVCaptureSession {
        setupSessionIfNeeded()
        return captureSession
    }

    // MARK: - Camera setup

    private func setupSessionIfNeeded() {
        guard captureSession.inputs.isEmpty else { return }

        // Check and request camera permission before configuring the session.
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        switch status {
        case .authorized:
            configureSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    if granted {
                        self.configureSession()
                    } else {
                        self.statusText = "Camera access denied. Enable camera in Settings to analyze your form."
                    }
                }
            }
        case .denied, .restricted:
            DispatchQueue.main.async {
                self.statusText = "Camera access denied. Enable camera in Settings to analyze your form."
            }
        @unknown default:
            break
        }
    }

    private func configureSession() {
        guard captureSession.inputs.isEmpty else { return }
        captureSession.beginConfiguration()
        captureSession.sessionPreset = .high

        let desiredPosition: AVCaptureDevice.Position = useFrontCamera ? .front : .back

        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: desiredPosition),
              let input = try? AVCaptureDeviceInput(device: device),
              captureSession.canAddInput(input) else {
            print("Failed to configure camera input")
            captureSession.commitConfiguration()
            return
        }
        captureSession.addInput(input)

        videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(self, queue: queue)

        if captureSession.canAddOutput(videoOutput) {
            captureSession.addOutput(videoOutput)
        }

        if let connection = videoOutput.connection(with: .video) {
            if #available(iOS 17.0, *) {
                if connection.isVideoRotationAngleSupported(0) {
                    connection.videoRotationAngle = 0 // portrait
                }
            } else if connection.isVideoOrientationSupported {
                connection.videoOrientation = .portrait
            }
        }

        captureSession.commitConfiguration()
        captureSession.startRunning()
    }

    private func reconfigureForCurrentCamera() {
        captureSession.beginConfiguration()

        // Remove existing inputs
        for input in captureSession.inputs {
            captureSession.removeInput(input)
        }

        let desiredPosition: AVCaptureDevice.Position = useFrontCamera ? .front : .back

        if let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: desiredPosition),
           let input = try? AVCaptureDeviceInput(device: device),
           captureSession.canAddInput(input) {
            captureSession.addInput(input)
        } else {
            print("Failed to switch camera")
        }

        captureSession.commitConfiguration()
    }
}

// MARK: - Frame processing

extension PoseDetector: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        let requestHandler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up, options: [:])
        let request = VNDetectHumanBodyPoseRequest { [weak self] request, error in
            guard let self = self else { return }
            if let obs = request.results?.first as? VNHumanBodyPoseObservation {
                DispatchQueue.main.async {
                    self.latestObservation = obs
                    self.evaluateObservation(obs)
                }
            }
        }

        do {
            try requestHandler.perform([request])
        } catch {
            print("Pose request error: \(error)")
        }
    }
}

// MARK: - Angle evaluation

extension PoseDetector {
    private func evaluateObservation(_ obs: VNHumanBodyPoseObservation) {
        guard let points = try? obs.recognizedPoints(.all) else { return }

        func cgPoint(for joint: VNHumanBodyPoseObservation.JointName) -> CGPoint? {
            guard let p = points[joint], p.confidence > 0.3 else { return nil }
            return CGPoint(x: CGFloat(p.x), y: CGFloat(1 - p.y)) // flip y for UI-friendly coords
        }

        // Example: squat – use knee and hip angles on one side.
        let leftHip = cgPoint(for: .leftHip)
        let leftKnee = cgPoint(for: .leftKnee)
        let leftAnkle = cgPoint(for: .leftAnkle)
        let leftShoulder = cgPoint(for: .leftShoulder)

        var keyAngle: Double = 0
        var jointName = ""

        switch currentExercise {
        case .bodyweightSquat, .wallSit, .reverseLunge, .squat, .deadlift, .lunge, .hipHingeDrill:
            if let hip = leftHip, let knee = leftKnee, let ankle = leftAnkle {
                keyAngle = angle(at: knee, from: hip, to: ankle)
                jointName = "Knee"
            }
        case .kneePushUp, .pushUp, .benchPress:
            if let shoulder = leftShoulder, let elbow = cgPoint(for: .leftElbow), let wrist = cgPoint(for: .leftWrist) {
                keyAngle = angle(at: elbow, from: shoulder, to: wrist)
                jointName = "Elbow"
            }
        }

        guard keyAngle > 0 else { return }

        let thresholds = thresholdsForCurrentExercise()
        let quality: FormQuality
        let text: String

        if keyAngle >= thresholds.goodRange.lowerBound && keyAngle <= thresholds.goodRange.upperBound {
            quality = .good
            text = "Great form! \(jointName) angle: \(Int(keyAngle))°"
        } else if keyAngle >= thresholds.warningRange.lowerBound && keyAngle <= thresholds.warningRange.upperBound {
            quality = .warning
            text = "Almost there – adjust slightly. \(jointName) angle: \(Int(keyAngle))°"
        } else {
            quality = .bad
            text = "Careful! Form off. \(jointName) angle: \(Int(keyAngle))°"
        }

        formQuality = quality
        statusText = text

        let sample = AngleSample(
            exercise: currentExercise,
            timestamp: Date(),
            jointName: jointName,
            angleDegrees: keyAngle,
            quality: quality
        )
        HistoryStore.shared.addSample(sample)
    }

    private func thresholdsForCurrentExercise() -> (goodRange: ClosedRange<Double>, warningRange: ClosedRange<Double>) {
        // Very rough, example-only ranges. You should tune these with a real trainer.
        switch currentExercise {
        case .bodyweightSquat, .wallSit, .reverseLunge, .squat, .lunge:
            // Knee angle at bottom: 80–110 good, 60–130 warning
            return (80...110, 60...130)
        case .deadlift, .hipHingeDrill:
            // Hip hinge angle: 150–180 good, 130–180 warning (straighter)
            return (150...180, 130...180)
        case .kneePushUp, .pushUp:
            // Elbow angle at bottom
            return (70...100, 50...120)
        case .benchPress:
            return (70...110, 50...130)
        }
    }
}


