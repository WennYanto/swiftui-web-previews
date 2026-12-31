// What `import Foundation` gives an app: the small Foundation, the C library for `sin` and the like, and what
// Swift for WebAssembly has only in the large one, which would add about 10 MB to every download.
@_exported import FoundationEssentials
@_exported import WASILibc

extension String {
  /// Understands `%d`, `%f`, `%@` and `%%`, with a width, leading zeros and a number of decimals.
  public init(format: String, _ values: Any...) {
    var result = "", rest = format[...], values = values[...]
    while let percent = rest.firstIndex(of: "%") {
      result += rest[..<percent]
      rest = rest[rest.index(after: percent)...]
      let options = rest.prefix { "0123456789.".contains($0) }
      rest = rest[options.endIndex...].drop { $0 == "l" }
      guard let kind = rest.popFirst() else { break }
      if kind == "%" { result += "%"; continue }

      let value = values.popFirst()
      let parts = options.split(separator: ".", omittingEmptySubsequences: false)
      var text = value.map { "\($0)" } ?? ""
      if kind == "f", let number = value as? Double { text = Self.write(number, decimals: parts.count > 1 ? Int(parts[1]) ?? 0 : 6) }
      let missing = (parts.first.flatMap { Int($0) } ?? 0) - text.count
      if missing > 0 {
        let isNegative = text.hasPrefix("-")
        text = options.hasPrefix("0") ? (isNegative ? "-" : "") + String(repeating: "0", count: missing) + text.drop { $0 == "-" }
          : String(repeating: " ", count: missing) + text
      }
      result += text
    }
    self = result + rest
  }

  private static func write(_ number: Double, decimals: Int) -> String {
    let scale = pow(10, Double(decimals)), scaled = (abs(number) * scale).rounded()
    let whole = Int(scaled / scale), part = String(Int(scaled - Double(whole) * scale))
    let sign = number < 0 && scaled > 0 ? "-" : ""
    return sign + "\(whole)" + (decimals == 0 ? "" : "." + String(repeating: "0", count: decimals - part.count) + part)
  }
}
