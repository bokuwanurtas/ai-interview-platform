import Flutter
import UIKit
import PDFKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "PracticePDF") else { return }
    FlutterMethodChannel(name: "interview/pdf", binaryMessenger: registrar.messenger())
      .setMethodCallHandler { call, result in
        guard call.method == "extract",
              let bytes = call.arguments as? FlutterStandardTypedData,
              bytes.data.count <= 5242880 else { result(nil); return }
        DispatchQueue.global(qos: .userInitiated).async {
          var text = ""
          if let pdf = PDFDocument(data: bytes.data), !pdf.isEncrypted, (1...20).contains(pdf.pageCount) {
            for index in 0..<pdf.pageCount {
              text += (pdf.page(at: index)?.string ?? "") + "\n"
              if text.count > 8000 { break }
            }
          }
          let output = String(text.prefix(8001))
          DispatchQueue.main.async { result(output) }
        }
      }
  }
}
