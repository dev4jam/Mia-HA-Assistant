/// What the app asks the phone for, in the order it asks. Without the microphone Mia can only be typed to,
/// without the local network she does not reach Home Assistant, without the location the place for the weather is
/// picked by hand.
nonisolated enum AppPermission: CaseIterable, Identifiable {
  case microphone, localNetwork, location

  enum Status: Equatable {
    /// The system question has not been shown: Continue shows it.
    case notAsked
    case granted
    /// Refused: only the Settings app can change it now.
    case turnedOff
    /// Asked, but the phone gives no clear answer.
    case unclear
  }

  var id: Self { self }
}
