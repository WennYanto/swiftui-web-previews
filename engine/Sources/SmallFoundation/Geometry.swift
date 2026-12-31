// The wasm SDK has these in Foundation only, which would add about 10 MB to every download.
public typealias CGFloat = Double

public struct CGPoint: Equatable, Hashable, Sendable {
  public var x, y: Double
  public init(x: Double = 0, y: Double = 0) { (self.x, self.y) = (x, y) }
  public static let zero = CGPoint()
}

public struct CGSize: Equatable, Hashable, Sendable {
  public var width, height: Double
  public init(width: Double = 0, height: Double = 0) { (self.width, self.height) = (width, height) }
  public init(width: Int, height: Int) { self.init(width: Double(width), height: Double(height)) }
  public static let zero = CGSize()
}

public struct CGRect: Equatable, Hashable, Sendable {
  public var origin: CGPoint
  public var size: CGSize
  public init(origin: CGPoint = .zero, size: CGSize = .zero) { (self.origin, self.size) = (origin, size) }
  public static let zero = CGRect()
  public init(x: Double, y: Double, width: Double, height: Double) {
    self.init(origin: CGPoint(x: x, y: y), size: CGSize(width: width, height: height))
  }

  public init(x: Int, y: Int, width: Int, height: Int) {
    self.init(x: Double(x), y: Double(y), width: Double(width), height: Double(height))
  }

  public var width: Double { size.width }
  public var height: Double { size.height }
  public var minX: Double { origin.x }
  public var minY: Double { origin.y }
  public var midX: Double { origin.x + size.width / 2 }
  public var midY: Double { origin.y + size.height / 2 }
  public var maxX: Double { origin.x + size.width }
  public var maxY: Double { origin.y + size.height }
  public func insetBy(dx: Double, dy: Double) -> CGRect {
    CGRect(x: minX + dx, y: minY + dy, width: max(0, width - 2 * dx), height: max(0, height - 2 * dy))
  }
}
