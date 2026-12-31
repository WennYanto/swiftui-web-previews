// The few UIKit and Core Image types that SwiftUI code names. They hold values and draw nothing.

public final class UIColor: Sendable {
  let color: Color
  public init(_ color: Color) { self.color = color }

  public static let label = UIColor(.primary)
  public static let secondaryLabel = UIColor(.secondary)
}

public final class CIColor: Sendable {
  public let red, green, blue, alpha: CGFloat
  public init(color: UIColor) {
    let resolved = color.color.resolve(in: EnvironmentValues())
    (red, green, blue, alpha) = (Double(resolved.red), Double(resolved.green), Double(resolved.blue), Double(resolved.opacity))
  }
}

/// Custom fonts can't be saved or loaded yet: the archiver below always fails, which apps handle.
public final class UIFont: Sendable {
  let font: Font
  init(_ font: Font) { self.font = font }
}

public struct UnsupportedError: Error {
  let feature: String
}

public enum NSKeyedArchiver {
  public static func archivedData(withRootObject object: Any, requiringSecureCoding: Bool) throws -> Data {
    throw UnsupportedError(feature: "NSKeyedArchiver")
  }
}

public enum NSKeyedUnarchiver {
  public static func unarchivedObject<T: AnyObject>(ofClass type: T.Type, from data: Data) throws -> T? {
    throw UnsupportedError(feature: "NSKeyedUnarchiver")
  }
}
