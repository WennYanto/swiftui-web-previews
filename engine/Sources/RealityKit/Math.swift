@_exported import SmallFoundation

public func dot(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float { (a * b).sum() }
public func cross(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> {
  [a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x]
}
public func length(_ a: SIMD3<Float>) -> Float { dot(a, a).squareRoot() }
public func normalize(_ a: SIMD3<Float>) -> SIMD3<Float> { a / length(a) }

/// A turn around an axis.
public struct simd_quatf: Equatable, Sendable {
  public var vector: SIMD4<Float>
  public init(ix: Float, iy: Float, iz: Float, r: Float) { vector = [ix, iy, iz, r] }
  public init(angle: Float, axis: SIMD3<Float>) {
    let part = axis * sin(angle / 2)
    vector = [part.x, part.y, part.z, cos(angle / 2)]
  }
  /// From three directions at right angles: where x, y and z go.
  init(_ x: SIMD3<Float>, _ y: SIMD3<Float>, _ z: SIMD3<Float>) {
    let trace = x.x + y.y + z.z
    if trace > 0 {
      let s = (trace + 1).squareRoot() * 2
      self.init(ix: (y.z - z.y) / s, iy: (z.x - x.z) / s, iz: (x.y - y.x) / s, r: s / 4)
    } else if x.x > y.y && x.x > z.z {
      let s = (1 + x.x - y.y - z.z).squareRoot() * 2
      self.init(ix: s / 4, iy: (y.x + x.y) / s, iz: (z.x + x.z) / s, r: (y.z - z.y) / s)
    } else if y.y > z.z {
      let s = (1 + y.y - x.x - z.z).squareRoot() * 2
      self.init(ix: (y.x + x.y) / s, iy: s / 4, iz: (z.y + y.z) / s, r: (z.x - x.z) / s)
    } else {
      let s = (1 + z.z - x.x - y.y).squareRoot() * 2
      self.init(ix: (z.x + x.z) / s, iy: (z.y + y.z) / s, iz: s / 4, r: (x.y - y.x) / s)
    }
  }

  public func act(_ point: SIMD3<Float>) -> SIMD3<Float> {
    let axis: SIMD3<Float> = [vector.x, vector.y, vector.z]
    let turned = cross(axis, point) * 2
    return point + turned * vector.w + cross(axis, turned)
  }
}

/// Where an entity is in the world: three directions and a place.
struct Placement {
  var x: SIMD3<Float> = [1, 0, 0], y: SIMD3<Float> = [0, 1, 0], z: SIMD3<Float> = [0, 0, 1]
  var place = SIMD3<Float>()

  func apply(_ point: SIMD3<Float>) -> SIMD3<Float> { turn(point) + place }
  func turn(_ direction: SIMD3<Float>) -> SIMD3<Float> { x * direction.x + y * direction.y + z * direction.z }
}
