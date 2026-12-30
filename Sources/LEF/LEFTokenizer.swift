import LayoutIR

/// Splits LEF text into tokens (words and punctuation).
public enum LEFTokenizer {

    /// - Parameter progress: Receives the completed work. Its errors end the operation.
    public static func tokenize(_ text: String, progress: CodecProgress = { _ in }) throws -> [String] {
        var tokens: [String] = []
        var current = ""
        var inComment = false
        var inQuote = false
        var traversed = 0

        for ch in text {
            if traversed == 4096 {
                try progress(256)
                traversed = 0
            }
            traversed += 1
            if inComment {
                if ch == "\n" { inComment = false }
                continue
            }

            if ch == "#" && !inQuote {
                if !current.isEmpty {
                    tokens.append(current)
                    current = ""
                }
                inComment = true
                continue
            }

            if ch == "\"" {
                if inQuote {
                    current.append(ch)
                    tokens.append(current)
                    current = ""
                    inQuote = false
                } else {
                    if !current.isEmpty {
                        tokens.append(current)
                        current = ""
                    }
                    current.append(ch)
                    inQuote = true
                }
                continue
            }

            if inQuote {
                current.append(ch)
                continue
            }

            if ch == ";" {
                if !current.isEmpty {
                    tokens.append(current)
                    current = ""
                }
                tokens.append(";")
            } else if ch.isWhitespace {
                if !current.isEmpty {
                    tokens.append(current)
                    current = ""
                }
            } else {
                current.append(ch)
            }
        }

        try progress(traversed / 16 + 1)
        guard !inQuote else { throw LEFError.unterminatedQuotedString }
        if !current.isEmpty {
            tokens.append(current)
        }

        return tokens
    }
}
