import CHost
import SwiftUI

/// Everything that one `RealityView` shows.
@MainActor
public final class Scene {
  /// Zero is for a view that has not appeared yet.
  private(set) lazy var number: Int32 = {
    Self.count += 1
    return Self.count
  }()
  private static var count: Int32 = 0
  fileprivate static var open: [Scene] = []

  fileprivate let root = Entity()
  fileprivate var listeners: [Int: (SceneEvents.Update) -> Void] = [:]

  init() {}
}

public enum SceneEvents {
  /// Happens before every frame.
  public struct Update {
    public let scene: Scene
    public let deltaTime: TimeInterval
  }
}

/// Listens for as long as it is kept.
@MainActor
public final class EventSubscription {
  private let stop: @MainActor () -> Void
  init(_ stop: @escaping @MainActor () -> Void) { self.stop = stop }
  public func cancel() { stop() }
  isolated deinit { stop() }
}

@MainActor
public struct RealityViewContent {
  public enum Camera: Sendable { case virtual }
  let scene: Scene
  public var camera = Camera.virtual

  public func add(_ entity: Entity) { scene.root.addChild(entity) }
  public func subscribe(
    to event: SceneEvents.Update.Type, _ listener: @escaping (SceneEvents.Update) -> Void
  ) -> EventSubscription {
    let scene = scene
    let number = (scene.listeners.keys.max() ?? 0) + 1
    scene.listeners[number] = listener
    return EventSubscription { scene.listeners[number] = nil }
  }
}

public struct RealityView: View {
  @State private var scene = Scene()
  private let make: @MainActor (inout RealityViewContent) -> Void
  public init(make: @escaping @MainActor (inout RealityViewContent) -> Void) { self.make = make }

  public var body: some View {
    _PageView(attributes: "data-scene=\(scene.number)")
      .onAppear {
        scene.root.ownScene = scene
        Scene.open.append(scene)
        var content = RealityViewContent(scene: scene)
        make(&content)
      }
      .onDisappear { Scene.open.removeAll { $0 === scene } }
  }
}

// MARK: - Every frame

@_expose(wasm, "swiftweb_frame") @_cdecl("swiftweb_frame")
func drawFrame(_ seconds: Double) {
  MainActor.assumeIsolated {
    for scene in Scene.open {
      for listener in scene.listeners.values { listener(SceneEvents.Update(scene: scene, deltaTime: seconds)) }
    }
    for scene in Scene.open { scene.draw() }
  }
}

extension Scene {
  /// Sends the page these numbers: the camera's x, y and z directions and its place, field of view, near and far;
  /// the direction to the sun, its color times its lux, and how far shadows reach; the number and the brightness of the
  /// sky's image. Then for each model: mesh, image, color and opacity, flags (1 lit, 2 repeats, 4 gets light from the sky),
  /// and its x, y and z directions and place.
  fileprivate func draw() {
    var camera: (PerspectiveCameraComponent, Placement)?
    var sun: (light: DirectionalLight, direction: SIMD3<Float>)?
    var sky: ImageBasedLightComponent?
    var models: [Float] = []

    func visit(_ entity: Entity, _ outer: Placement) {
      guard entity.isEnabled else { return }
      let own = entity.placement(in: outer)
      if let model = entity.components[ModelComponent.self], let look = model.materials.first?._look {
        let isSkyLit = entity.components.has(ImageBasedLightReceiverComponent.self)
        models += [Float(model.mesh.number), Float(look.image), look.color.x, look.color.y, look.color.z, look.color.w,
                   (look.isLit ? 1 : 0) + (look.isRepeating ? 2 : 0) + (isSkyLit ? 4 : 0)]
        models += numbers(own)
      }
      if let component = entity.components[PerspectiveCameraComponent.self] { camera = (component, own) }
      if let light = entity as? DirectionalLight { sun = (light, normalize(own.z)) }
      if let light = entity.components[ImageBasedLightComponent.self] { sky = light }
      for child in entity.children { visit(child, own) }
    }
    visit(root, Placement())
    guard let camera, !models.isEmpty else { return }

    var packet = numbers(camera.1) + [camera.0.fieldOfViewInDegrees, camera.0.near, camera.0.far]
    let color = CIColor(color: sun?.light.light.color ?? .white)
    let lux = sun?.light.light.intensity ?? 0
    let direction = sun?.direction ?? [0, 1, 0]
    packet += [direction.x, direction.y, direction.z, Float(color.red), Float(color.green), Float(color.blue), lux,
               sun?.light.shadow?.maximumDistance ?? 0]
    if case .single(let image) = sky?.source { packet += [Float(image.number), exp2(sky?.intensityExponent ?? 0)] } else { packet += [-1, 1] }
    packet += models
    host_scene_draw(number, packet, Int32(packet.count))
  }

  private func numbers(_ placement: Placement) -> [Float] {
    [placement.x, placement.y, placement.z, placement.place].flatMap { [$0.x, $0.y, $0.z] }
  }
}
