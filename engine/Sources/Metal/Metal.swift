/// How a texture is read. Only repeating matters to the page: it always smooths textures.
public enum MTLSamplerAddressMode: Sendable { case clampToEdge, `repeat` }
public enum MTLSamplerMinMagFilter: Sendable { case nearest, linear }
public enum MTLSamplerMipFilter: Sendable { case notMipmapped, nearest, linear }

public final class MTLSamplerDescriptor {
  public var sAddressMode = MTLSamplerAddressMode.clampToEdge
  public var tAddressMode = MTLSamplerAddressMode.clampToEdge
  public var minFilter = MTLSamplerMinMagFilter.nearest
  public var magFilter = MTLSamplerMinMagFilter.nearest
  public var mipFilter = MTLSamplerMipFilter.notMipmapped
  public var maxAnisotropy = 1
  public init() {}
}
