// Stand-in: in IceCubes this is part of Status.swift, which needs the whole post model.
public enum Visibility: String, Codable, CaseIterable, Hashable, Sendable {
  case pub = "public", unlisted, priv = "private", direct
}
