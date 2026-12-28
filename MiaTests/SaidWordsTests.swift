import Testing

@testable import Mia

struct SaidWordsTests {
  @Test func nothingIsShownBeforeTheSound() {
    var words = SaidWords()
    #expect(words.text(at: 5) == "")
    words.begin("Opening the garage.")
    #expect(words.text(at: 100) == "")
  }

  @Test func wordsComeWithTheVoice() {
    var words = SaidWords()
    words.begin("aaa bbb ccc ddd")
    words.add(sound: 4, at: 10)
    words.complete()

    #expect(words.text(at: 9) == "")
    #expect(words.text(at: 10) == "aaa")
    #expect(words.text(at: 11) == "aaa bbb")
    #expect(words.text(at: 12.5) == "aaa bbb ccc")
    #expect(words.text(at: 13) == "aaa bbb ccc ddd")
  }

  @Test func theNextSentenceWaitsForItsTurn() {
    var words = SaidWords()
    words.begin("One.")
    words.add(sound: 3, at: 0)
    words.complete()
    // Made long before it is heard.
    words.begin("Two.")
    words.add(sound: 1, at: 0.5)
    words.complete()

    #expect(words.text(at: 2.5) == "One.")
    #expect(words.text(at: 3) == "One. Two.")
  }

  @Test func silenceBetweenSentencesCounts() {
    var words = SaidWords()
    words.begin("Let me look.")
    words.add(sound: 1, at: 0)
    words.complete()
    #expect(words.text(at: 4) == "Let me look.")
    words.begin("aaa bbb")
    words.add(sound: 2, at: 5)
    words.complete()

    #expect(words.text(at: 4.5) == "Let me look.")
    #expect(words.text(at: 5) == "Let me look. aaa")
    #expect(words.text(at: 6) == "Let me look. aaa bbb")
  }

  @Test func theLengthIsGuessedWhileTheSoundIsBeingMade() {
    var words = SaidWords()
    words.begin("one two three four five six seven eight nine ten")
    words.add(sound: 0.2, at: 0)
    let first = words.text(at: 0.2)

    #expect(first.hasPrefix("one") && !first.contains("ten"))
    #expect(words.text(at: 60).hasSuffix("ten"))
  }

  @Test func aShownWordNeverGoesAway() {
    var words = SaidWords()
    words.begin("one two three four")
    words.add(sound: 0.1, at: 0)
    let early = words.text(at: 0.6)
    // The sentence turns out to be much longer than it was guessed.
    words.add(sound: 20, at: 0.6)
    words.complete()

    #expect(early.contains("two"))
    #expect(words.text(at: 0.7) == early)
  }

  @Test func thePaceIsLearnedFromTheSentenceBefore() {
    func shown(after seconds: Double) -> Int {
      var words = SaidWords()
      words.begin("aaaa bbbb cccc dddd")
      words.add(sound: seconds, at: 0)
      words.complete()
      words.begin("aaaa bbbb cccc dddd")
      words.add(sound: 0.1, at: seconds)

      return words.text(at: seconds + 1).split(separator: " ").count - 4
    }

    #expect(shown(after: 1) == 4)
    #expect(shown(after: 8) == 1)
  }

  @Test func figuresTakeLonger() {
    var words = SaidWords()
    words.begin("aa 1995 bb")
    words.add(sound: 23, at: 0)
    words.complete()

    #expect(words.text(at: 10) == "aa 1995")
    #expect(words.text(at: 20) == "aa 1995 bb")
  }

  @Test func soundWithoutASentenceIsIgnored() {
    var words = SaidWords()
    words.add(sound: 3, at: 0)
    words.complete()
    #expect(words.text(at: 10) == "")
  }
}
