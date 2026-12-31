import CHost
import Metal
import SwiftUI

@MainActor private var count: Int32 = 0
@MainActor private func makeNumber() -> Int32 {
  count += 1
  return count
}

// MARK: - Meshes

public enum MeshBuffers {
  public typealias Positions = [SIMD3<Float>]
  public typealias Normals = [SIMD3<Float>]
  public typealias TextureCoordinates = [SIMD2<Float>]
}

public struct MeshDescriptor {
  public enum Primitives { case triangles([UInt32]) }
  public var positions: MeshBuffers.Positions = []
  public var normals: MeshBuffers.Normals = []
  public var textureCoordinates: MeshBuffers.TextureCoordinates = []
  public var primitives: Primitives?
  public init(name: String = "") {}
}

/// Corners and triangles. The page keeps them; Swift only remembers the number.
@MainActor
public final class MeshResource {
  let number = makeNumber()

  private init(_ mesh: MeshDescriptor) {
    guard case .triangles(let triangles) = mesh.primitives else { return }
    var corners: [Float] = []
    corners.reserveCapacity(mesh.positions.count * 8)
    for index in mesh.positions.indices {
      let place = mesh.positions[index]
      let direction = mesh.normals.indices.contains(index) ? mesh.normals[index] : [0, 1, 0]
      let spot = mesh.textureCoordinates.indices.contains(index) ? mesh.textureCoordinates[index] : [0, 0]
      corners += [place.x, place.y, place.z, direction.x, direction.y, direction.z, spot.x, spot.y]
    }
    host_scene_mesh(number, corners, Int32(mesh.positions.count), triangles, Int32(triangles.count))
  }

  public static func generate(from meshes: [MeshDescriptor]) throws -> MeshResource {
    var all = MeshDescriptor(), triangles: [UInt32] = []
    for mesh in meshes {
      let first = UInt32(all.positions.count)
      all.positions += mesh.positions
      all.normals += mesh.normals
      all.textureCoordinates += mesh.textureCoordinates
      if case .triangles(let own) = mesh.primitives { triangles += own.map { $0 + first } }
    }
    all.primitives = .triangles(triangles)
    return MeshResource(all)
  }

  /// A flat rectangle that looks toward +z.
  public static func generatePlane(width: Float, height: Float) -> MeshResource {
    makeSurface(1, 1) { x, y in ([(x - 0.5) * width, (y - 0.5) * height, 0], [0, 0, 1]) }
  }

  public static func generateSphere(radius: Float) -> MeshResource {
    makeSurface(48, 24) { x, y in
      let around = x * 2 * .pi, up = (y - 0.5) * .pi
      let direction: SIMD3<Float> = [cos(up) * sin(around), sin(up), cos(up) * cos(around)]
      return (direction * radius, direction)
    }
  }

  /// Stands upright, around the y axis.
  public static func generateCylinder(height: Float, radius: Float) -> MeshResource {
    // Around the outline: the middle of the bottom, its edge, the side, the edge of the top and its middle.
    let outline: [(radius: Float, y: Float, out: Float, up: Float)] = [
      (0, -1, 0, -1), (radius, -1, 0, -1), (radius, -1, 1, 0), (radius, 1, 1, 0), (radius, 1, 0, 1), (0, 1, 0, 1),
    ]
    return makeSurface(32, outline.count - 1) { x, y in
      let point = outline[Int((y * Float(outline.count - 1)).rounded())]
      let around = x * 2 * .pi
      return ([sin(around) * point.radius, point.y * height / 2, cos(around) * point.radius],
              [sin(around) * point.out, point.up, cos(around) * point.out])
    }
  }

  /// A sheet of `columns` by `rows` squares, bent by `bend`, which gets the share of the way across and up.
  private static func makeSurface(
    _ columns: Int, _ rows: Int, _ bend: (Float, Float) -> (place: SIMD3<Float>, direction: SIMD3<Float>)
  ) -> MeshResource {
    var mesh = MeshDescriptor(), triangles: [UInt32] = []
    for row in 0...rows {
      for column in 0...columns {
        let spot: SIMD2<Float> = [Float(column) / Float(columns), Float(row) / Float(rows)]
        let (place, direction) = bend(spot.x, spot.y)
        mesh.positions.append(place)
        mesh.normals.append(direction)
        mesh.textureCoordinates.append(spot)
        if row < rows && column < columns {
          let a = UInt32(row * (columns + 1) + column), c = a + UInt32(columns + 1)
          triangles += [a, a + 1, c + 1, a, c + 1, c]
        }
      }
    }
    mesh.primitives = .triangles(triangles)
    return MeshResource(mesh)
  }
}

// MARK: - Images

@MainActor
public final class TextureResource {
  public struct CreateOptions {
    public enum Semantic: Sendable { case color, raw, normal }
    public init(semantic: Semantic?) {}
  }
  let number = makeNumber()
  public init(image: CGImage, options: CreateOptions) throws { sendImage(image, number) }
}

@MainActor
public final class EnvironmentResource {
  let number = makeNumber()
  public init(equirectangular image: CGImage, withName name: String? = nil) async throws { sendImage(image, number) }
}

@MainActor private func sendImage(_ image: CGImage, _ number: Int32) {
  var drawing = image.drawing
  drawing.withUTF8 { host_scene_image(number, $0.baseAddress, Int32($0.count)) }
}

// MARK: - Materials

/// How a surface looks, in the few terms that the page understands.
public struct _Look {
  var color: SIMD4<Float> = [1, 1, 1, 1]
  var image: Int32 = -1
  var isLit = true
  var isRepeating = false
}

@MainActor
public protocol Material {
  var _look: _Look { get }
}

/// A number from 0 to 1, or the same for a whole surface.
public struct MaterialScalarParameter: ExpressibleByFloatLiteral, Sendable {
  let value: Float
  public init(floatLiteral value: Float) { self.value = value }
}

@MainActor
public struct MaterialColorParameter {
  public struct Texture {
    public struct Sampler {
      let isRepeating: Bool
      public init(_ descriptor: MTLSamplerDescriptor) { isRepeating = descriptor.sAddressMode == .repeat }
    }
    let resource: TextureResource
    let isRepeating: Bool
    @MainActor public init(_ resource: TextureResource) { (self.resource, isRepeating) = (resource, false) }
    @MainActor public init(_ resource: TextureResource, sampler: Sampler) { (self.resource, isRepeating) = (resource, sampler.isRepeating) }
  }
  let tint: UIColor
  let texture: Texture?
  public init(tint: UIColor = .white, texture: Texture? = nil) { (self.tint, self.texture) = (tint, texture) }

  func look(isLit: Bool, _ blending: MaterialBlending) -> _Look {
    let color = CIColor(color: tint)
    var opacity = Float(color.alpha)
    if case .transparent(let value) = blending { opacity *= value.value }
    return _Look(color: [Float(color.red), Float(color.green), Float(color.blue), opacity],
                 image: texture?.resource.number ?? -1, isLit: isLit, isRepeating: texture?.isRepeating ?? false)
  }
}

public enum MaterialBlending { case opaque, transparent(opacity: MaterialScalarParameter) }

/// The page draws all lit surfaces as dull ones: `roughness` and `metallic` are not used yet.
public struct SimpleMaterial: Material {
  let color: UIColor
  public init(color: UIColor, roughness: MaterialScalarParameter, isMetallic: Bool) { self.color = color }
  public var _look: _Look { MaterialColorParameter(tint: color).look(isLit: true, .opaque) }
}

public struct PhysicallyBasedMaterial: Material {
  public var baseColor = MaterialColorParameter()
  public var roughness: MaterialScalarParameter = 0.5
  public var metallic: MaterialScalarParameter = 0.0
  public var blending = MaterialBlending.opaque
  public init() {}
  public var _look: _Look { baseColor.look(isLit: true, blending) }
}

/// Always shows its own color.
public struct UnlitMaterial: Material {
  public var color = MaterialColorParameter()
  public var blending = MaterialBlending.opaque
  public init(applyPostProcessToneMap: Bool = true) {}
  public var _look: _Look { color.look(isLit: false, blending) }
}
