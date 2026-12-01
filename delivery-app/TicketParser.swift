import Foundation

/// Order details guessed from a scanned ticket. Every field is a best guess and is
/// shown to the driver on the confirm screen before anything is saved.
struct ScannedTicket: Identifiable {
    let id = UUID()
    var restaurantName = ""
    var customerName = ""
    var address = ""
    var phone = ""
    var items = ""
    var total: Double?
    var notes = ""
    var rawText = ""
}

/// Turns recognized ticket lines into order fields.
///
/// - Phone and address come from Apple's NSDataDetector.
/// - Customer name and notes come from labels like "Customer:" or "Notes:".
/// - Total comes from a "Total" line (not "Subtotal").
/// - Items are lines that start with a quantity or end with a price.
/// - Restaurant is the first plain heading line near the top.
enum TicketParser {

    static func parse(lines rawLines: [String]) -> ScannedTicket {
        let lines = rawLines
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        var ticket = ScannedTicket()
        ticket.rawText = lines.joined(separator: "\n")
        var used = Set<Int>()   // lines already claimed by a field

        // Phone and address
        let (phone, phoneLines) = detect(.phoneNumber, in: lines)
        let (address, addressLines) = detect(.address, in: lines)
        ticket.phone = phone
        ticket.address = address
        used.formUnion(phoneLines)
        used.formUnion(addressLines)

        // Labeled fields
        if let (name, idx) = labeledValue(in: lines, labels: customerLabels) {
            ticket.customerName = name
            used.formUnion(idx)
        }
        var noteParts: [String] = []
        for (i, line) in lines.enumerated() where !used.contains(i) {
            if let value = value(after: noteLabels, in: line) {
                if !value.isEmpty { noteParts.append(value) }
                used.insert(i)
            } else if noteHints.contains(where: line.lowercased().contains) {
                noteParts.append(line)
                used.insert(i)
            }
        }
        ticket.notes = noteParts.joined(separator: "\n")

        // Total: last "total" line that isn't a subtotal; otherwise the largest amount.
        let totalLine = lines.indices.last { i in
            let lower = lines[i].lowercased()
            return lower.contains("total") && !lower.contains("sub") && money(in: lines[i]) != nil
        }
        if let i = totalLine {
            ticket.total = money(in: lines[i])
            used.insert(i)
        } else {
            ticket.total = lines.indices
                .filter { !used.contains($0) }
                .compactMap { money(in: lines[$0]) }
                .max()
        }

        // Customer name fallback: a name-looking line just above the address.
        if ticket.customerName.isEmpty, let first = addressLines.min(), first > 0,
           !used.contains(first - 1), looksLikeName(lines[first - 1]) {
            ticket.customerName = lines[first - 1]
            used.insert(first - 1)
        }

        // Items
        var itemLines: [String] = []
        for (i, line) in lines.enumerated() where !used.contains(i) && isItem(line) {
            itemLines.append(stripTrailingPrice(line))
            used.insert(i)
        }
        ticket.items = itemLines.joined(separator: "\n")

        // Restaurant: first unclaimed heading-like line in the first few lines.
        if let i = lines.indices.prefix(5).first(where: { !used.contains($0) && isHeading(lines[$0]) }) {
            ticket.restaurantName = lines[i]
        }

        return ticket
    }

    // MARK: - Word lists

    private static let customerLabels = ["customer", "deliver to", "name", "guest", "client"]
    private static let noteLabels = ["special instructions", "delivery instructions",
                                     "instructions", "notes", "note", "comments"]
    private static let noteHints = ["gate code", "buzz", "leave at", "ring bell", "don't ring",
                                    "do not ring", "apt", "allerg"]
    private static let nonItemWords = ["total", "tax", "tip", "gratuity", "fee", "service",
                                       "change", "cash", "card", "visa", "mastercard", "amex",
                                       "paid", "balance", "discount", "due", "order #", "order no",
                                       "phone", "tel"]
    private static let nonHeadingWords = ["order", "ticket", "receipt", "invoice", "delivery",
                                          "pickup", "table", "server", "#"]

    // MARK: - Helpers

    /// Finds the first phone number or address and the line numbers it spans.
    private static func detect(_ type: NSTextCheckingResult.CheckingType,
                               in lines: [String]) -> (String, Set<Int>) {
        guard let detector = try? NSDataDetector(types: type.rawValue) else { return ("", []) }
        let text = lines.joined(separator: "\n")
        let ns = text as NSString
        guard let match = detector.firstMatch(in: text, range: NSRange(location: 0, length: ns.length))
        else { return ("", []) }

        // Work out which lines the match touches.
        var spanned = Set<Int>()
        var offset = 0
        for (i, line) in lines.enumerated() {
            let length = (line as NSString).length
            if NSIntersectionRange(NSRange(location: offset, length: length), match.range).length > 0 {
                spanned.insert(i)
            }
            offset += length + 1
        }

        let found = (type == .phoneNumber ? match.phoneNumber : nil) ?? ns.substring(with: match.range)
        let flattened = found
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
        return (flattened, spanned)
    }

    /// If the line starts with one of the labels (e.g. "Notes: gate 4412"), returns what follows.
    private static func value(after labels: [String], in line: String) -> String? {
        let lower = line.lowercased()
        for label in labels where lower.hasPrefix(label) {
            let rest = line.dropFirst(label.count)
            guard rest.isEmpty || rest.first == ":" || rest.first == "-" || rest.first == " " else { continue }
            return rest.trimmingCharacters(in: CharacterSet(charactersIn: ":- ").union(.whitespaces))
        }
        return nil
    }

    /// Finds a labeled value; if the label is alone on its line, uses the next line.
    private static func labeledValue(in lines: [String], labels: [String]) -> (String, Set<Int>)? {
        for (i, line) in lines.enumerated() {
            guard let value = value(after: labels, in: line) else { continue }
            if !value.isEmpty { return (value, [i]) }
            if i + 1 < lines.count { return (lines[i + 1], [i, i + 1]) }
        }
        return nil
    }

    /// Pulls a dollar amount like "$14.00" or "14,00" out of a line (the last one, if several).
    static func money(in line: String) -> Double? {
        guard let regex = try? NSRegularExpression(pattern: #"(\d{1,4})[.,](\d{2})(?!\d)"#) else { return nil }
        let ns = line as NSString
        guard let match = regex.matches(in: line, range: NSRange(location: 0, length: ns.length)).last
        else { return nil }
        let dollars = ns.substring(with: match.range(at: 1))
        let cents = ns.substring(with: match.range(at: 2))
        return Double("\(dollars).\(cents)")
    }

    private static func isItem(_ line: String) -> Bool {
        let lower = line.lowercased()
        if nonItemWords.contains(where: lower.contains) { return false }
        let startsWithQuantity = line.range(of: #"^\d{1,2}\s*[x×]?\s+\D"#, options: .regularExpression) != nil
        let endsWithPrice = line.range(of: #"\d[.,]\d{2}\s*$"#, options: .regularExpression) != nil
        return startsWithQuantity || endsWithPrice
    }

    private static func stripTrailingPrice(_ line: String) -> String {
        line.replacingOccurrences(of: #"\s*\$?\s*\d{1,4}[.,]\d{2}\s*$"#, with: "", options: .regularExpression)
    }

    private static func looksLikeName(_ line: String) -> Bool {
        line.range(of: #"^[A-Za-z][A-Za-z.'\-]*(\s+[A-Za-z][A-Za-z.'\-]*){1,3}$"#,
                   options: .regularExpression) != nil
    }

    private static func isHeading(_ line: String) -> Bool {
        let lower = line.lowercased()
        guard line.contains(where: \.isLetter) else { return false }
        if nonHeadingWords.contains(where: lower.contains) { return false }
        if line.range(of: #"\d{1,2}[/:]\d{2}"#, options: .regularExpression) != nil { return false } // date/time
        if money(in: line) != nil { return false }
        return true
    }
}
