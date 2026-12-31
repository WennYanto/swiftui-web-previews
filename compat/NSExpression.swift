// Stands in for Foundation's NSExpression in apps that use it as a calculator:
//
//     NSExpression(format: "2+3*4").expressionValue(with: nil, context: nil) as? Double
//
// SwiftUIWeb has no `init(format:)`. This one handles numbers and + - * /, and gives the same
// answers as Apple's, which tests/test_compat.py checks on a Mac. Notably, whole numbers divide
// as integers (7/2 is 3), an integer divided by zero is 0, and a malformed expression ("2.+3")
// stops the program, as it does on an iPhone.

final class NSExpression {
    private enum Number {
        case integer(Int64) // Int is 32 bits in WebAssembly
        case real(Double)

        var double: Double {
            switch self {
            case .integer(let value): return Double(value)
            case .real(let value): return value
            }
        }
    }

    private let value: Number

    init(format: String, _ arguments: Any...) {
        var parser = Parser(format)
        guard arguments.isEmpty, let value = parser.parse() else {
            fatalError("Unable to parse the format string \"\(format)\"")
        }
        self.value = value
    }

    func expressionValue(with object: Any?, context: [String: Any]?) -> Any? {
        switch value {
        case .real(let value): return value
        // Apple returns an NSNumber, which casts to Double only when nothing is lost.
        case .integer(let value): return Double(exactly: value) ?? (value as Any)
        }
    }

    private struct Parser {
        private let characters: [Character]
        private var position = 0

        init(_ text: String) { characters = text.filter { $0 != " " }.map { $0 } }

        mutating func parse() -> Number? {
            let result = sum()
            return position == characters.count ? result : nil
        }

        private mutating func take(_ options: String) -> Character? {
            guard position < characters.count, options.contains(characters[position]) else { return nil }
            defer { position += 1 }
            return characters[position]
        }

        private mutating func sum() -> Number? {
            guard var left = product() else { return nil }
            while let sign = take("+-") {
                guard let right = product() else { return nil }
                left = sign == "+" ? combine(left, right, &+, +) : combine(left, right, &-, -)
            }
            return left
        }

        private mutating func product() -> Number? {
            guard var left = signed() else { return nil }
            while let sign = take("*/") {
                guard let right = signed() else { return nil }
                left = sign == "*" ? combine(left, right, &*, *) : combine(left, right, divide, /)
            }
            return left
        }

        private mutating func signed() -> Number? {
            guard take("-") != nil else { return number() }
            return signed().map { combine(.integer(0), $0, &-, { _, value in -value }) }
        }

        private mutating func number() -> Number? {
            let whole = digits()
            guard take(".") != nil else { return Int64(whole).map(Number.integer) ?? Double(whole).map(Number.real) }
            let fraction = digits()
            guard !fraction.isEmpty else { return nil }
            return Double("\(whole.isEmpty ? "0" : whole).\(fraction)").map(Number.real)
        }

        private mutating func digits() -> String {
            var found = ""
            while let digit = take("0123456789") { found.append(digit) }
            return found
        }

        private func divide(_ left: Int64, _ right: Int64) -> Int64 {
            right == 0 ? 0 : left.dividedReportingOverflow(by: right).partialValue
        }

        private func combine(_ left: Number, _ right: Number, _ integers: (Int64, Int64) -> Int64,
                             _ reals: (Double, Double) -> Double) -> Number {
            if case .integer(let l) = left, case .integer(let r) = right { return .integer(integers(l, r)) }
            return .real(reals(left.double, right.double))
        }
    }
}
