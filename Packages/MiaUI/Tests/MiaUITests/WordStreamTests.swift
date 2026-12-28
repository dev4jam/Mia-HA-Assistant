import Testing

@testable import MiaUI

struct WordStreamTests {
  private func stream(_ texts: String...) -> WordStream {
    var stream = WordStream()

    for text in texts { stream.update(to: text) }

    return stream
  }

  private func ids(_ stream: WordStream) -> [Int] { stream.words.map(\.id) }

  @Test func onlyNewWordsAreNew() {
    #expect(ids(stream("turn on", "turn on the lamp")) == [0, 1, 2, 3])
    #expect(stream("turn on", "turn on the lamp").words.map(\.text) == ["turn", "on", "the", "lamp"])
  }

  @Test func capitalsAndCommasSettleInPlace() {
    let result = stream("turn it on", "Turn it on, please.")
    #expect(ids(result) == [0, 1, 2, 3])
    #expect(result.words.map(\.text) == ["Turn", "it", "on,", "please."])
  }

  @Test func aWordHeardWrongIsReplacedAndTheOthersStay() {
    let result = stream("включи цвет на кухне", "включи свет на кухне")
    #expect(ids(result) == [0, 4, 2, 3])
    #expect(result.words[1].text == "свет")
  }

  @Test func wordsInFrontAndInTheMiddleKeepTheOthers() {
    #expect(ids(stream("the lamp", "turn on the big lamp")) == [2, 3, 0, 4, 1])
  }

  @Test func theSameWordTwiceIsTwoWords() {
    #expect(ids(stream("very", "very very", "very very good")) == [0, 1, 2])
    #expect(ids(stream("very very", "very")).count == 1)
  }

  @Test func anEmptyTextForgetsTheWordsAndNoIdentityComesBack() {
    #expect(stream("one two", "").words.isEmpty)
    #expect(ids(stream("one two", " ", "one two")) == [2, 3])
  }

  @Test func signsWithoutLettersAreWordsToo() {
    #expect(ids(stream("5 + 5", "5 - 5")) == [0, 3, 2])
  }

  @Test func wordsThatComeTogetherAppearOneAfterTheOther() {
    #expect(stream("one", "one two three").words.map(\.delay) == [0, 0, 0.07])

    let many = stream(Array(repeating: "word", count: 40).joined(separator: " ")).words.map(\.delay)
    #expect(many == many.sorted())
    #expect((many.last ?? 1) < 0.42)
  }
}
