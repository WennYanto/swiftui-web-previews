import CHost

/// Swift's side of the web page.
enum Host {
  static func measure(_ text: String, css: String, maxWidth: Double) -> (width: Double, lines: Int) {
    var result = (0.0, 0.0)
    withBytes(text) { text, length in
      withBytes(css) { css, cssLength in
        withUnsafeMutablePointer(to: &result) {
          $0.withMemoryRebound(to: Double.self, capacity: 2) {
            host_measure_text(text, length, css, cssLength, maxWidth, $0)
          }
        }
      }
    }
    return (result.0, Int(result.1))
  }

  static func commit(_ screen: String) { withBytes(screen) { host_commit($0, $1) } }
  static func schedule() { host_schedule() }
  static func log(_ message: String) { withBytes(message) { host_log($0, $1) } }

  static func load(_ key: String) -> String? {
    var capacity = 1024
    while true {
      var buffer = [UInt8](repeating: 0, count: capacity)
      let length = Int(withBytes(key) { host_load($0, $1, &buffer, Int32(capacity)) })
      if length < 0 { return nil }
      if length <= capacity { return String(decoding: buffer[..<length], as: UTF8.self) }
      capacity = length
    }
  }

  static func save(_ value: String?, for key: String) {
    withBytes(key) { key, length in
      if let value {
        withBytes(value) { host_save(key, length, $0, $1) }
      } else {
        host_save(key, length, nil, -1)
      }
    }
  }

  @discardableResult
  private static func withBytes<R>(_ text: String, _ body: (UnsafePointer<UInt8>?, Int32) -> R) -> R {
    var text = text
    return text.withUTF8 { body($0.baseAddress, Int32($0.count)) }
  }
}
