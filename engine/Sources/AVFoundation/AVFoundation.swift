// Sound that an app makes itself, sample by sample. The page asks for the next samples and plays them.
import CHost
@_exported import SmallFoundation

public typealias OSStatus = Int32
public typealias AVAudioFrameCount = UInt32
public let noErr: OSStatus = 0

public final class AVAudioFormat: Sendable {
  public let sampleRate: Double
  public init?(standardFormatWithSampleRate rate: Double, channels: UInt32) { sampleRate = rate }
}

public struct AudioTimeStamp {}
public struct AudioBuffer {
  public var mData: UnsafeMutableRawPointer?
}
public struct AudioBufferList {
  var buffer: AudioBuffer
}
public struct UnsafeMutableAudioBufferListPointer {
  private let list: UnsafeMutablePointer<AudioBufferList>
  public init(_ list: UnsafeMutablePointer<AudioBufferList>) { self.list = list }
  public subscript(index: Int) -> AudioBuffer { list.pointee.buffer }
}

public final class AVAudioPCMBuffer {
  private let samples: UnsafeMutablePointer<Float>
  private let channel: UnsafeMutablePointer<UnsafeMutablePointer<Float>>
  public var frameLength: AVAudioFrameCount = 0

  public init?(pcmFormat: AVAudioFormat, frameCapacity: AVAudioFrameCount) {
    samples = .allocate(capacity: Int(frameCapacity))
    samples.initialize(repeating: 0, count: Int(frameCapacity))
    channel = .allocate(capacity: 1)
    channel.initialize(to: samples)
  }
  deinit {
    samples.deallocate()
    channel.deallocate()
  }
  public var floatChannelData: UnsafePointer<UnsafeMutablePointer<Float>>? { UnsafePointer(channel) }
}

/// Something that makes sound.
public class AVAudioNode {
  fileprivate func add(to samples: UnsafeMutableBufferPointer<Float>) {}
}

public final class AVAudioSourceNode: AVAudioNode {
  public typealias RenderBlock =
    (UnsafeMutablePointer<Bool>, UnsafePointer<AudioTimeStamp>, AVAudioFrameCount, UnsafeMutablePointer<AudioBufferList>) -> OSStatus
  private let render: RenderBlock
  public init(format: AVAudioFormat, renderBlock: @escaping RenderBlock) { render = renderBlock }

  override fileprivate func add(to samples: UnsafeMutableBufferPointer<Float>) {
    var isSilent = false, time = AudioTimeStamp()
    var own = [Float](repeating: 0, count: samples.count)
    own.withUnsafeMutableBytes {
      var list = AudioBufferList(buffer: AudioBuffer(mData: $0.baseAddress))
      _ = render(&isSilent, &time, AVAudioFrameCount(samples.count), &list)
    }
    for index in samples.indices { samples[index] += own[index] }
  }
}

public struct AVAudioPlayerNodeBufferOptions: OptionSet, Sendable {
  public let rawValue: Int
  public init(rawValue: Int) { self.rawValue = rawValue }
  public static let interrupts = AVAudioPlayerNodeBufferOptions(rawValue: 1)
}

public final class AVAudioPlayerNode: AVAudioNode {
  private var queue: [AVAudioPCMBuffer] = []
  private var position = 0
  private var isPlaying = false
  override public init() {}

  public func play() { isPlaying = true }
  public func stop() { (queue, position, isPlaying) = ([], 0, false) }
  public func scheduleBuffer(
    _ buffer: AVAudioPCMBuffer, at time: Never?, options: AVAudioPlayerNodeBufferOptions = [], completionHandler: (() -> Void)? = nil
  ) {
    if options.contains(.interrupts) { (queue, position) = ([], 0) }
    queue.append(buffer)
  }

  override fileprivate func add(to samples: UnsafeMutableBufferPointer<Float>) {
    guard isPlaying else { return }
    for index in samples.indices {
      guard let buffer = queue.first else { return }
      samples[index] += buffer.floatChannelData![0][position]
      position += 1
      if position >= Int(buffer.frameLength) { (_, position) = (queue.removeFirst(), 0) }
    }
  }
}

public final class AVAudioEngine {
  nonisolated(unsafe) fileprivate static var running: AVAudioEngine?      // safe: the browser gives Swift one thread
  fileprivate var nodes: [AVAudioNode] = []
  private var rate = 44_100.0
  public let mainMixerNode = AVAudioNode()
  public var isRunning: Bool { Self.running === self }
  public init() {}

  public func attach(_ node: AVAudioNode) {}
  public func connect(_ node: AVAudioNode, to mixer: AVAudioNode, format: AVAudioFormat?) {
    nodes.append(node)
    rate = format?.sampleRate ?? rate
  }
  public func start() throws {
    Self.running = self
    host_audio_start(rate)
  }
  public func stop() { if isRunning { Self.running = nil } }
}

nonisolated(unsafe) private var samples: [Float] = []

/// Makes the next samples and returns where they are.
@_expose(wasm, "swiftweb_audio") @_cdecl("swiftweb_audio")
func makeAudio(_ count: Int32) -> UnsafePointer<Float>? {
  samples = Array(repeating: 0, count: Int(count))
  return samples.withUnsafeMutableBufferPointer { buffer in
    for node in AVAudioEngine.running?.nodes ?? [] { node.add(to: buffer) }
    return UnsafePointer(buffer.baseAddress)
  }
}

/// The browser decides about other sounds itself.
public final class AVAudioSession: Sendable {
  public enum Category: Sendable { case playback, ambient }
  public struct CategoryOptions: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let mixWithOthers = CategoryOptions(rawValue: 1)
  }
  private static let shared = AVAudioSession()
  public static func sharedInstance() -> AVAudioSession { shared }
  public func setCategory(_ category: Category, options: CategoryOptions = []) throws {}
  public func setActive(_ isActive: Bool) throws {}
}
