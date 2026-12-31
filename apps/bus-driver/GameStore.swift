// Stands in for Clients/GameStore.swift: a preview keeps games in memory, because the browser gives it no files.
import GameCore

actor GameStore {
  private var games: [GameKind: SavedGame] = [:]

  func load(_ kind: GameKind) -> SavedGame? { games[kind] }
  func save(_ game: SavedGame) { games[game.kind] = game }
  func delete(_ kind: GameKind) { games[kind] = nil }
}
