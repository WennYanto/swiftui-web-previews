// Swift's `Task`s in the browser. Swift hands us each piece of work, a job, and we run them between the page's events.
@_spi(ExperimentalCustomExecutors) @_spi(ExperimentalScheduling) import _Concurrency
import CHost

/// The jobs that wait for their turn, the first one first.
private enum Jobs {
  private struct Entry {
    let due: ContinuousClock.Instant
    let run: () -> Void
  }
  // Safe: the browser gives Swift one thread.
  nonisolated(unsafe) private static var waiting: [Entry] = []

  static func add(after delay: Duration = .zero, _ run: @escaping () -> Void) {
    let due = ContinuousClock.now + max(delay, .zero)
    let place = waiting.firstIndex { $0.due > due } ?? waiting.count
    waiting.insert(Entry(due: due, run: run), at: place)
    if place == 0 { wake(after: delay) }
  }

  /// Runs what is due now. Jobs that these add wait for the next call, so the page can draw in between.
  static func runDue() {
    let limit = ContinuousClock.now
    while let first = waiting.first, first.due <= limit {
      waiting.removeFirst()
      first.run()
    }
    if let first = waiting.first { wake(after: first.due - limit) }
  }

  private static func wake(after delay: Duration) { host_wake(max(0, delay / .milliseconds(1))) }
}

@_expose(wasm, "swiftweb_run_tasks") @_cdecl("swiftweb_run_tasks")
func runTasks() { Jobs.runDue() }

/// Runs the main actor's work.
private final class PageExecutor: MainExecutor, SchedulingExecutor {
  func enqueue(_ job: consuming ExecutorJob) {
    let job = UnownedJob(job)
    Jobs.add { job.runSynchronously(on: self.asUnownedSerialExecutor()) }
  }
  func enqueue<C: Clock>(_ job: consuming ExecutorJob, after delay: C.Duration, tolerance: C.Duration?, clock: C) {
    let job = UnownedJob(job)
    Jobs.add(after: delay as? Duration ?? .zero) { job.runSynchronously(on: self.asUnownedSerialExecutor()) }
  }

  // There is one thread, so everything is on the main actor's.
  func checkIsolated() {}
  func isIsolatingCurrentContext() -> Bool? { true }

  // The page runs the loop, not Swift.
  func run() {}
  func runUntil(_ condition: () -> Bool) {}
  func stop() {}
}

/// Runs work that belongs to no actor.
private final class SharedExecutor: TaskExecutor, SchedulingExecutor {
  func enqueue(_ job: consuming ExecutorJob) {
    let job = UnownedJob(job)
    Jobs.add { job.runSynchronously(on: self.asUnownedTaskExecutor()) }
  }
  func enqueue<C: Clock>(_ job: consuming ExecutorJob, after delay: C.Duration, tolerance: C.Duration?, clock: C) {
    let job = UnownedJob(job)
    Jobs.add(after: delay as? Duration ?? .zero) { job.runSynchronously(on: self.asUnownedTaskExecutor()) }
  }
}

enum PageExecutors: ExecutorFactory {
  static let mainExecutor: any MainExecutor = PageExecutor()
  static let defaultExecutor: any TaskExecutor = SharedExecutor()

  /// Called once, before the app starts.
  static func start() { _createExecutors(factory: Self.self) }
}
