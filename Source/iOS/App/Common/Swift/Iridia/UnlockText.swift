// SPDX-License-Identifier: GPL-2.0-or-later
//
// gc-emu: the unlock and free play wording, shared by the GameCube, Wii and Wii U tabs so every console says
// the same thing. Free play is described as a way to see how Iridia runs, never as a "trial" (Guideline 3.1.1).

#if os(iOS)
import Foundation
import IridiaStore

enum UnlockText {
  /// What the one purchase does, on every unlock screen and settings page.
  static var summary: String {
    L("One purchase unlocks unlimited play with no limits on GameCube, Wii, Wii U and 3DS, and on every console Iridia adds later.")
  }

  /// What free play is for and how much there is.
  static var freePlay: String {
    L("Each console gets 15 free minutes every 24 hours, so you can see how Iridia runs on your device.")
  }

  /// Settings footer before the purchase.
  static var settingsFooter: String { join(summary, freePlay) }

  /// Two sentences in a row: a space between them, except after a full-width stop (Japanese, Chinese).
  static func join(_ first: String, _ second: String) -> String {
    first.hasSuffix("。") || first.hasSuffix("．") ? first + second : first + " " + second
  }

  /// Settings footer after the purchase.
  static var unlockedFooter: String {
    L("Unlimited play on every console, now and later. Thank you for your support.")
  }

  /// The list on every unlock screen: (SF Symbol, text).
  static var benefits: [(String, String)] {
    [
      ("infinity", L("Unlimited play on every console, now and later")),
      ("gauge.with.dots.needle.67percent", L("Hide the FPS and speed readout")),
      ("sparkles", L("Every feature, plus future updates")),
      ("checkmark.seal", L("One-time purchase. No subscription, no ads.")),
    ]
  }

  /// The notice when a game starts on free play.
  static func started(left: TimeInterval, on console: FreePlayConsole) -> String {
    String(format: L("Free play: %1$@ left on %2$@."),
           duration(left), console.name)
  }

  static func oneMinuteLeft(on console: FreePlayConsole) -> String {
    String(format: L("1 minute of free play left on %@"), console.name)
  }

  static func backIn(_ seconds: TimeInterval, on console: FreePlayConsole) -> String {
    String(format: L("Free play on %1$@ is back in %2$@."), console.name, duration(seconds))
  }

  static var timeUpTitle: String { L("Free play time is up") }

  /// Opening a game on a console whose free minutes are used up.
  static func lockedTitle(_ seconds: TimeInterval) -> String {
    String(format: L("Free play is back in %@"), duration(seconds))
  }

  static func lockedBody(on console: FreePlayConsole) -> String {
    join(String(format: L("You've used the 15 free minutes on %@."), console.name), freePlay) + "\n\n" + summary
  }

  /// Time up in a GameCube or Wii game.
  static func timeUpBody(backIn seconds: TimeInterval, on console: FreePlayConsole) -> String {
    join(L("Your progress is saved."), backIn(seconds, on: console)) + "\n\n" + summary
  }

  /// Time up in a Wii U game.
  static func wiiUTimeUpBody(backIn seconds: TimeInterval) -> String {
    join(L("The game is paused. Quitting keeps everything the game has saved."), backIn(seconds, on: .wiiU))
      + "\n\n" + summary
  }

  /// "23h 12m" or "12 min" in the app's language. Minutes round up, so it never says "0 min".
  static func duration(_ seconds: TimeInterval) -> String {
    let minutes = max(1, Int((seconds / 60).rounded(.up)))
    let language = Bundle.main.preferredLocalizations.first ?? "en"
    let formatter = DateComponentsFormatter()
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = Locale(identifier: language)
    formatter.calendar = calendar
    // The short hour form in Traditional Chinese ("23時12分") reads as a clock time.
    formatter.unitsStyle = minutes < 60 || language == "zh-Hant" ? .short : .abbreviated
    formatter.allowedUnits = minutes >= 60 ? [.hour, .minute] : [.minute]
    formatter.zeroFormattingBehavior = .dropAll
    return formatter.string(from: TimeInterval(minutes * 60)) ?? "\(minutes) min"
  }

  /// The countdown next to the speed readout: "12:34".
  static func clock(_ seconds: TimeInterval) -> String {
    let s = max(0, Int(seconds.rounded(.up)))
    return String(format: "%d:%02d", s / 60, s % 60)
  }

  static func clockLabel(_ seconds: TimeInterval) -> String {
    String(format: L("Free play left: %@"), duration(seconds))
  }
}
#endif
