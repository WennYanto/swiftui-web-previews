// Stand-in for IceCubes' UserPreferences, which saves to disk and asks the server.
// A preview only needs to remember the settings while it runs.
import Models
import SwiftUI

@MainActor
@Observable public final class UserPreferences {
  public static let shared = UserPreferences()

  // Haptic feedback
  public var hapticTimelineEnabled = true
  public var hapticTabSelectionEnabled = true
  public var hapticButtonPressEnabled = true

  // Swipe actions
  public var swipeActionsStatusTrailingRight = StatusAction.favorite
  public var swipeActionsStatusTrailingLeft = StatusAction.boost
  public var swipeActionsStatusLeadingLeft = StatusAction.reply
  public var swipeActionsStatusLeadingRight = StatusAction.none
  public var swipeActionsUseThemeColor = false
  public var swipeActionsIconStyle = SwipeActionsIconStyle.iconWithText

  public enum SwipeActionsIconStyle: String, CaseIterable, Sendable {
    case iconWithText, iconOnly

    public var description: LocalizedStringKey {
      switch self {
      case .iconWithText: "enum.swipeactions.icon-with-text"
      case .iconOnly: "enum.swipeactions.icon-only"
      }
    }
  }

  // Content
  public var autoPlayVideo = true
  public var muteVideo = true
  public var animateEmojis = true
  public var showAltTextForMedia = true
  public var shareButtonBehavior = PreferredShareButtonBehavior.linkOnly
  public var collapseLongPosts = true
  public var notificationsTruncateStatusContent = true
  public var useInstanceContentSettings = true
  public var appAutoExpandSpoilers = false
  public var appAutoExpandMedia = ServerPreferences.AutoExpandMedia.hideSensitive
  public var appDefaultPostVisibility = Models.Visibility.pub
  public var appDefaultReplyVisibility = Models.Visibility.pub
  public var appDefaultPostsSensitive = false
  public var appRequireAltText = false

  // There is no server here, so its settings are the usual ones.
  public var postVisibility: Models.Visibility { useInstanceContentSettings ? .pub : appDefaultPostVisibility }
  public var postIsSensitive: Bool { useInstanceContentSettings ? false : appDefaultPostsSensitive }
  public var autoExpandSpoilers: Bool { useInstanceContentSettings ? true : appAutoExpandSpoilers }
  public var autoExpandMedia: ServerPreferences.AutoExpandMedia {
    useInstanceContentSettings ? .hideSensitive : appAutoExpandMedia
  }

  /// How many people can see a post: the higher, the more.
  public static func getIntOfVisibility(_ visibility: Models.Visibility) -> Int {
    switch visibility {
    case .direct: 0
    case .priv: 1
    case .unlisted: 2
    case .pub: 3
    }
  }

  /// A reply is never shown to more people than a post.
  public func conformReplyVisibilityConstraints() {
    if Self.getIntOfVisibility(postVisibility) < Self.getIntOfVisibility(appDefaultReplyVisibility) {
      appDefaultReplyVisibility = postVisibility
    }
  }
}
