// Reads the text in pictures with macOS's own recogniser. One JSON line per file.
import Foundation
import Vision
for path in CommandLine.arguments.dropFirst() {
  autoreleasepool {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = true
    try? VNImageRequestHandler(url: URL(fileURLWithPath: path)).perform([request])
    // Top to bottom, then left to right.
    let lines = (request.results ?? []).sorted {
      abs($0.boundingBox.midY - $1.boundingBox.midY) > 0.008
        ? $0.boundingBox.midY > $1.boundingBox.midY : $0.boundingBox.minX < $1.boundingBox.minX
    }
    let text = lines.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    let json = try! JSONSerialization.data(withJSONObject: ["path": path, "text": text])
    print(String(data: json, encoding: .utf8)!)
  }
}
