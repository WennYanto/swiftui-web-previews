import SwiftUI

/// A thing in the 3D world. It moves with its parent.
@MainActor
open class Entity {
  public private(set) weak var parent: Entity?
  public private(set) var children: [Entity] = []
  public var components = ComponentSet()
  /// An entity that is not enabled is not drawn, nor are its children.
  public var isEnabled = true
  public var position = SIMD3<Float>()
  public var orientation = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
  public var scale: SIMD3<Float> = [1, 1, 1]
  var ownScene: Scene?

  public required init() {}

  public var scene: Scene? { ownScene ?? parent?.scene }

  public func addChild(_ child: Entity) {
    child.removeFromParent()
    child.parent = self
    children.append(child)
  }
  public func removeFromParent() {
    parent?.children.removeAll { $0 === self }
    parent = nil
  }

  public func clone(recursive: Bool) -> Self {
    let copy = Self()
    (copy.components, copy.isEnabled) = (components, isEnabled)
    (copy.position, copy.orientation, copy.scale) = (position, orientation, scale)
    if recursive { for child in children { copy.addChild(child.clone(recursive: true)) } }
    return copy
  }

  /// Turns the entity's -z side to a point. Without a parent that has moved, places are in the world.
  public func look(at target: SIMD3<Float>, from place: SIMD3<Float>, upVector: SIMD3<Float> = [0, 1, 0], relativeTo: Entity?) {
    let z = normalize(place - target)
    let x = normalize(cross(upVector, z))
    position = place
    orientation = simd_quatf(x, cross(z, x), z)
  }

  func placement(in outer: Placement) -> Placement {
    Placement(
      x: outer.turn(orientation.act([scale.x, 0, 0])), y: outer.turn(orientation.act([0, scale.y, 0])),
      z: outer.turn(orientation.act([0, 0, scale.z])), place: outer.apply(position)
    )
  }
}

public protocol Component {}

public struct ComponentSet {
  private var all: [ObjectIdentifier: any Component] = [:]
  public subscript<C: Component>(type: C.Type) -> C? {
    get { all[ObjectIdentifier(type)] as? C }
    set { all[ObjectIdentifier(type)] = newValue }
  }
  public mutating func set<C: Component>(_ component: C) { self[C.self] = component }
  public func has<C: Component>(_ type: C.Type) -> Bool { all[ObjectIdentifier(type)] != nil }
}

// MARK: - Things to see

public struct ModelComponent: Component {
  public var mesh: MeshResource
  public var materials: [any Material]
}

public final class ModelEntity: Entity {
  public required init() { super.init() }
  public convenience init(mesh: MeshResource, materials: [any Material]) {
    self.init()
    components.set(ModelComponent(mesh: mesh, materials: materials))
  }
}

public struct PerspectiveCameraComponent: Component {
  public var near: Float = 0.01
  public var far: Float = .infinity
  /// From the bottom of the picture to the top.
  public var fieldOfViewInDegrees: Float = 60
}

public final class PerspectiveCamera: Entity {
  public var camera: PerspectiveCameraComponent {
    get { components[PerspectiveCameraComponent.self] ?? .init() }
    set { components.set(newValue) }
  }
  public required init() {
    super.init()
    camera = .init()
  }
}

// MARK: - Light

public struct DirectionalLightComponent: Component {
  public struct Shadow {
    public var maximumDistance, depthBias: Float
    public init(maximumDistance: Float = 5, depthBias: Float = 1) { (self.maximumDistance, self.depthBias) = (maximumDistance, depthBias) }
  }
  public var color = UIColor.white
  /// In lux.
  public var intensity: Float = 2145.7078
}

public final class DirectionalLight: Entity {
  public var shadow: DirectionalLightComponent.Shadow?
  public var light: DirectionalLightComponent {
    get { components[DirectionalLightComponent.self] ?? .init() }
    set { components.set(newValue) }
  }
  public required init() {
    super.init()
    light = .init()
  }
}

/// Light from all around, taken from a picture of the sky.
public struct ImageBasedLightComponent: Component {
  public enum Source { case single(EnvironmentResource) }
  public var source: Source
  /// One more is twice as bright.
  public var intensityExponent: Float
  public init(source: Source, intensityExponent: Float = 0) { (self.source, self.intensityExponent) = (source, intensityExponent) }
}

public struct ImageBasedLightReceiverComponent: Component {
  let light: Entity
  public init(imageBasedLight: Entity) { light = imageBasedLight }
}
