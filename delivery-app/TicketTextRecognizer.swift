import UIKit
import Vision

/// Reads text from scanned ticket pages using Vision. Runs entirely on the device.
enum TicketTextRecognizer {

    /// Returns the ticket's text as lines, top to bottom. Text that sits on the same
    /// row (e.g. an item on the left and its price on the right) is joined into one line.
    nonisolated static func recognizeLines(in pages: [UIImage]) async throws -> [String] {
        let images = pages.compactMap(\.cgImage)
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    var lines: [String] = []
                    for image in images {
                        let request = VNRecognizeTextRequest()
                        request.recognitionLevel = .accurate
                        request.usesLanguageCorrection = true
                        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
                        lines += rows(from: request.results ?? [])
                    }
                    continuation.resume(returning: lines)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// Groups text boxes into rows by vertical position, then reads each row left to right.
    nonisolated private static func rows(from observations: [VNRecognizedTextObservation]) -> [String] {
        // Vision's coordinates start at the bottom-left, so a larger y is higher on the page.
        let sorted = observations.sorted { $0.boundingBox.midY > $1.boundingBox.midY }
        var rows: [[VNRecognizedTextObservation]] = []

        for observation in sorted {
            if let last = rows.last?.last,
               abs(last.boundingBox.midY - observation.boundingBox.midY)
                   < min(last.boundingBox.height, observation.boundingBox.height) / 2 {
                rows[rows.count - 1].append(observation)
            } else {
                rows.append([observation])
            }
        }

        return rows.map { row in
            row.sorted { $0.boundingBox.minX < $1.boundingBox.minX }
                .compactMap { $0.topCandidates(1).first?.string }
                .joined(separator: " ")
        }
    }
}
