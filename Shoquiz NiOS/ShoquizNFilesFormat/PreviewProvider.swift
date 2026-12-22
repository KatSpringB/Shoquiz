//
//  PreviewProvider.swift
//  PreviewProvider
//
//  Created by kat.
//
import QuickLook
import UniformTypeIdentifiers

class PreviewProvider: QLPreviewProvider, QLPreviewingController {

    func providePreview(for request: QLFilePreviewRequest) async throws -> QLPreviewReply {

        let reply = QLPreviewReply(dataOfContentType: .html, contentSize: CGSize(width: 800, height: 1000)) { replyToUpdate in
            let data = try Data(contentsOf: request.fileURL)
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
            let html = Self.buildHTML(from: json, fileName: request.fileURL.lastPathComponent)
            replyToUpdate.stringEncoding = .utf8
            guard let htmlData = html.data(using: .utf8) else {
                throw NSError(domain: "ShoquizPreview", code: 1)
            }
            return htmlData
        }

        return reply
    }

    static func buildHTML(from json: [String: Any], fileName: String) -> String {
        let title = (json["title"] as? String) ?? fileName
        let questions = (json["questions"] as? [String: Any]) ?? [:]

        var cardsHTML = ""
        for (key, value) in questions {
            guard let q = value as? [String: Any] else { continue }

            let type = (q["type"] as? [String])?.first ?? ""
            var prompt = (q["prompts"] as? [String])?.first ?? key

            var answerBlock = ""
            if type == "typed" {
                let answers = (q["answers"] as? [String]) ?? []
                answerBlock = """
                <div class="answer correct">✓ \(escape(answers.joined(separator: ", ")))</div>
                """
            } else if type == "2choice" {
                let correct = (q["checkanswers"] as? [String]) ?? []
                let wrong = (q["wronganswers"] as? [String]) ?? []
                answerBlock = """
                <div class="answer correct">✓ \(escape(correct.joined(separator: ", ")))</div>
                <div class="answer wrong">✗ \(escape(wrong.joined(separator: ", ")))</div>
                """
            } else if type == "blank" {
                let start = (q["start"] as? [String])?.first ?? ""
                let end = (q["end"] as? [String])?.first ?? ""
                let blanks = (q["blank"] as? [String]) ?? []

                // Rebuild the sentence with a placeholder where the blank goes
                prompt = [start, "____", end].filter { !$0.isEmpty }.joined(separator: " ")

                answerBlock = """
                <div class="answer correct">✓ \(escape(blanks.joined(separator: ", ")))</div>
                """
            }

            cardsHTML += """
            <div class="card">
                <div class="prompt">\(escape(prompt))</div>
                \(answerBlock)
            </div>
            """
        }

        return """
        <html>
        <head>
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
            body {
                font-family: -apple-system, sans-serif;
                margin: 0;
                padding: 24px;
                background: #f5f5f7;
                color: #1c1c1e;
            }
            h1 {
                font-size: 24px;
                margin-bottom: 20px;
            }
            .card {
                background: white;
                border-radius: 12px;
                padding: 16px;
                margin-bottom: 12px;
                box-shadow: 0 1px 3px rgba(0,0,0,0.1);
            }
            .prompt {
                font-size: 16px;
                font-weight: 600;
                margin-bottom: 8px;
            }
            .answer {
                font-size: 14px;
                padding: 4px 0;
            }
            .correct { color: #34a853; }
            .wrong { color: #ea4335; }
        </style>
        </head>
        <body>
            <h1>\(escape(title))</h1>
            \(cardsHTML)
        </body>
        </html>
        """
    }

    static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
         .replacingOccurrences(of: "<", with: "&lt;")
         .replacingOccurrences(of: ">", with: "&gt;")
    }
}

func ee() {
  
}
