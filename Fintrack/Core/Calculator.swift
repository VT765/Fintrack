import Foundation

/// Calculator-style amount input. Holds the typed expression ("120+80×2")
/// and evaluates it with normal precedence. `%` after a number means
/// "percent of the running value" after + or − (200+10% = 220), otherwise /100.
struct Calculator: Equatable, Sendable {
    enum Key: Hashable, Sendable {
        case digit(Int), doubleZero, dot
        case op(Op)
        case percent, clear, backspace
    }

    enum Op: Character, CaseIterable, Sendable {
        case add = "+", subtract = "−", multiply = "×", divide = "÷"
    }

    private(set) var expression: String = ""

    nonisolated init(expression: String = "") { self.expression = expression }

    nonisolated init(paise: Paise) {
        guard paise > 0 else { self.expression = ""; return }
        let rupees = paise / 100, fraction = paise % 100
        if fraction == 0 { expression = String(rupees) }
        else { expression = "\(rupees)." + (fraction < 10 ? "0" : "") + String(fraction) }
    }

    nonisolated static let maxIntegerDigits = 9

    // MARK: Input

    nonisolated mutating func press(_ key: Key) {
        switch key {
        case .digit(let d): appendDigit(Character(String(d)))
        case .doubleZero:
            let n = currentNumber
            guard !n.isEmpty, n != "0" else { return }
            appendDigit("0"); appendDigit("0")
        case .dot:
            let n = currentNumber
            if n.contains(".") || n.hasSuffix("%") { return }
            expression += n.isEmpty ? "0." : "."
        case .op(let op):
            guard !expression.isEmpty else { return }
            if expression.hasSuffix(".") { expression.removeLast() }
            if let last = expression.last, Op(rawValue: last) != nil { expression.removeLast() }
            expression.append(op.rawValue)
        case .percent:
            let n = currentNumber
            guard !n.isEmpty, !n.hasSuffix("%") else { return }
            if expression.hasSuffix(".") { expression.removeLast() }
            expression.append("%")
        case .clear:
            expression = ""
        case .backspace:
            if !expression.isEmpty { expression.removeLast() }
        }
    }

    /// The number currently being typed (after the last operator).
    nonisolated var currentNumber: String {
        var out = ""
        for ch in expression.reversed() {
            if Op(rawValue: ch) != nil { break }
            out.insert(ch, at: out.startIndex)
        }
        return out
    }

    private nonisolated mutating func appendDigit(_ d: Character) {
        let n = currentNumber
        if n.hasSuffix("%") { return }
        if let dot = n.firstIndex(of: ".") {
            if n[n.index(after: dot)...].count >= 2 { return } // max 2 decimals
        } else {
            if n == "0" { expression.removeLast(); expression.append(d); return }
            if n.count >= Self.maxIntegerDigits { return }
        }
        expression.append(d)
    }

    // MARK: Evaluation

    nonisolated var hasOperator: Bool {
        expression.dropFirst().contains { Op(rawValue: $0) != nil } || expression.contains("%")
    }

    nonisolated var isEmpty: Bool { expression.isEmpty }

    /// The live result in paise, rounded half-up to 2 decimals. Nil when empty or invalid (÷0).
    nonisolated var paise: Paise? {
        guard let value = Self.evaluate(expression) else { return nil }
        var v = value * 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &v, 0, .plain)
        let n = NSDecimalNumber(decimal: rounded)
        guard n.doubleValue.magnitude < 1e15 else { return nil }
        return n.intValue
    }

    nonisolated static func evaluate(_ expr: String) -> Decimal? {
        // Tokenise
        enum Tok { case num(Decimal, percent: Bool), op(Op) }
        var tokens: [Tok] = []
        var buffer = ""
        func flush() -> Bool {
            guard !buffer.isEmpty else { return true }
            let pct = buffer.hasSuffix("%")
            let raw = pct ? String(buffer.dropLast()) : buffer
            guard let d = Decimal(string: raw, locale: Locale(identifier: "en_US_POSIX")) else { return false }
            tokens.append(.num(d, percent: pct))
            buffer = ""
            return true
        }
        for ch in expr {
            if let op = Op(rawValue: ch) {
                guard flush() else { return nil }
                tokens.append(.op(op))
            } else {
                buffer.append(ch)
            }
        }
        guard flush() else { return nil }
        // Drop a trailing operator ("120+" evaluates as 120).
        if case .op = tokens.last { tokens.removeLast() }
        guard !tokens.isEmpty else { return nil }
        // A leading operator is not allowed.
        if case .op = tokens.first { return nil }

        // Pass 1: × and ÷ (percent without +/- context = /100)
        var terms: [(Op, Decimal)] = [] // additive op + term value
        var pendingAdd: Op = .add
        var current: Decimal?
        var i = 0
        func resolve(_ value: Decimal, percent: Bool, base: Decimal?) -> Decimal {
            guard percent else { return value }
            if let base { return base * value / 100 }
            return value / 100
        }
        while i < tokens.count {
            switch tokens[i] {
            case .num(let v, let pct):
                // For + / − with a percent term, the base is the running total so far.
                let runningTotal = terms.reduce(Decimal(0)) { $1.0 == .add ? $0 + $1.1 : $0 - $1.1 }
                if current == nil {
                    let base: Decimal? = (pct && !terms.isEmpty) ? runningTotal : nil
                    current = resolve(v, percent: pct, base: base)
                }
                i += 1
            case .op(let op):
                guard i + 1 < tokens.count, case .num(let next, let pct) = tokens[i + 1] else { return nil }
                switch op {
                case .multiply:
                    current = (current ?? 0) * resolve(next, percent: pct, base: nil)
                    i += 2
                case .divide:
                    let d = resolve(next, percent: pct, base: nil)
                    if d == 0 { return nil }
                    current = (current ?? 0) / d
                    i += 2
                case .add, .subtract:
                    terms.append((pendingAdd, current ?? 0))
                    pendingAdd = op
                    current = nil
                    i += 1
                }
            }
        }
        terms.append((pendingAdd, current ?? 0))
        return terms.reduce(Decimal(0)) { $1.0 == .add ? $0 + $1.1 : $0 - $1.1 }
    }
}
