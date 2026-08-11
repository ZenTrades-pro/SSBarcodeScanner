//
//  SSBarcodeScannerCameraView.swift
//  SSBarcodeScanner
//
//  Chrome-free SwiftUI camera capture surface — additive, does not touch SSBarCodeScanner.swift.
//

import SwiftUI
import AVFoundation
import UIKit

/// Full-bleed live camera preview with barcode/QR detection. Renders no chrome of its own —
/// callers build their own frame, labels, and buttons around it.
public struct SSBarcodeScannerCameraView: UIViewControllerRepresentable {
    public var onScan: (String) -> Void
    public var onError: (String) -> Void

    public init(onScan: @escaping (String) -> Void, onError: @escaping (String) -> Void) {
        self.onScan = onScan
        self.onError = onError
    }

    public func makeUIViewController(context: Context) -> SSBarcodeCameraViewController {
        let controller = SSBarcodeCameraViewController()
        controller.onScan = onScan
        controller.onError = onError
        return controller
    }

    public func updateUIViewController(_ uiViewController: SSBarcodeCameraViewController, context: Context) {
        uiViewController.onScan = onScan
        uiViewController.onError = onError
    }
}

public final class SSBarcodeCameraViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onScan: ((String) -> Void)?
    var onError: ((String) -> Void)?

    private let captureSession = AVCaptureSession()
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private let sessionQueue = DispatchQueue(label: "com.ssbarcodescanner.cameraview.session", qos: .userInitiated)
    private var hasScanned = false

    override public func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        configureSession()
    }

    override public func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        hasScanned = false
        sessionQueue.async { [weak self] in
            guard let self, !self.captureSession.isRunning else { return }
            self.captureSession.startRunning()
        }
    }

    override public func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        sessionQueue.async { [weak self] in
            guard let self, self.captureSession.isRunning else { return }
            self.captureSession.stopRunning()
        }
    }

    override public func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    private func configureSession() {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
            onError?("No back camera available.")
            return
        }
        do {
            let input = try AVCaptureDeviceInput(device: device)
            guard captureSession.canAddInput(input) else {
                onError?("Camera not available.")
                return
            }
            captureSession.addInput(input)
        } catch {
            onError?(error.localizedDescription)
            return
        }

        let output = AVCaptureMetadataOutput()
        guard captureSession.canAddOutput(output) else {
            onError?("Camera not available.")
            return
        }
        captureSession.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = [
            .qr, .ean13, .ean8, .code128, .code39, .code93, .code39Mod43,
            .pdf417, .aztec, .microQR, .gs1DataBar, .microPDF417,
            .gs1DataBarLimited, .gs1DataBarExpanded, .codabar
        ]

        let layer = AVCaptureVideoPreviewLayer(session: captureSession)
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        view.layer.addSublayer(layer)
        previewLayer = layer
    }

    public func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard !hasScanned,
              let metadataObject = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let stringValue = metadataObject.stringValue else { return }
        hasScanned = true
        sessionQueue.async { [weak self] in
            self?.captureSession.stopRunning()
        }
        onScan?(stringValue)
    }
}
