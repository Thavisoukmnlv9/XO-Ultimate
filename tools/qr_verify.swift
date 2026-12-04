// Decode QR codes in PNG files with macOS Vision and print "<path>\t<payload>" (or NONE).
// Used by tests/test_net_party.gd to prove net/qr_code.gd makes codes a real scanner reads:
//   swift tools/qr_verify.swift a.png b.png
import Foundation
import Vision
import ImageIO

for path in CommandLine.arguments.dropFirst() {
    let url = URL(fileURLWithPath: path)
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
          let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
        print("\(path)\tERROR")
        continue
    }
    let request = VNDetectBarcodesRequest()
    request.symbologies = [.qr]
    let handler = VNImageRequestHandler(cgImage: img, options: [:])
    try? handler.perform([request])
    if let first = request.results?.first, let payload = first.payloadStringValue {
        print("\(path)\t\(payload)")
    } else {
        print("\(path)\tNONE")
    }
}
