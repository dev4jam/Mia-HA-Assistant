import Foundation
import Testing

@testable import Mia

struct PersonaTests {
  @Test func startsWithTheTextsOfTheApp() {
    let persona = Persona(folder: emptyFolder())

    #expect(persona.text(.identity).contains("Your name: Mia"))
    #expect(persona.text(.soul).contains("## Voice and style"))
    #expect(persona.text(.memory).isEmpty)
    #expect(PersonaFile.allCases.allSatisfy { persona.editDate($0) == nil })
  }

  /// The repository is public, so its texts call the owner "user" and say where to put the real name.
  @Test func theNameIsAskedForOnce() {
    let line = PersonaFile.identity.bundledText.split(separator: "\n").filter { $0.contains("User's name: user.") }

    #expect(line.count == 1)
    #expect(line.first?.contains("Replace") == true)
  }

  @Test func remembersEditedFiles() throws {
    let folder = emptyFolder()
    try Persona(folder: folder).save("Имя: Кай", as: .identity)
    let reopened = Persona(folder: folder)

    #expect(reopened.text(.identity) == "Имя: Кай")
    #expect(reopened.editDate(.identity) != nil)
    #expect(reopened.editDate(.soul) == nil)
    #expect(try String(contentsOf: folder.appending(path: "identity.md"), encoding: .utf8) == "Имя: Кай")
  }

  @Test func anEmptiedFileStaysEmpty() throws {
    let folder = emptyFolder()
    try Persona(folder: folder).save("", as: .soul)

    #expect(Persona(folder: folder).text(.soul).isEmpty)
    #expect(Persona(folder: folder).editDate(.soul) != nil)
  }

  @Test func savingTheSameTextChangesNothing() throws {
    let folder = emptyFolder()
    let persona = Persona(folder: folder)
    try persona.save(persona.text(.soul), as: .soul)

    #expect(persona.editDate(.soul) == nil)
    #expect(!FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)))
  }

  @Test func resetGoesBackToTheApp() throws {
    let folder = emptyFolder()
    let persona = Persona(folder: folder)
    try persona.reset(.soul)
    try persona.save("x", as: .soul)
    try persona.reset(.soul)

    #expect(persona.text(.soul) == PersonaFile.soul.bundledText)
    #expect(Persona(folder: folder).editDate(.soul) == nil)
  }

  @Test func reportsAFailedSaveAndKeepsTheOldText() throws {
    let file = emptyFolder()
    try Data().write(to: file)
    let persona = Persona(folder: file)

    #expect(throws: (any Error).self) { try persona.save("x", as: .soul) }
    #expect(persona.editDate(.soul) == nil)
  }

  @Test func promptJoinsTheFilesInOrder() throws {
    let persona = Persona(folder: emptyFolder())
    try persona.save("I am \n", as: .identity)
    try persona.save("\nsoul", as: .soul)
    #expect(persona.prompt == "I am\n\nsoul")

    try persona.save("Tom is a cat\n", as: .memory)
    #expect(persona.prompt == "I am\n\nsoul\n\nWHAT YOU REMEMBER\nTom is a cat")

    try persona.save(" \n", as: .soul)
    #expect(persona.prompt == "I am\n\nWHAT YOU REMEMBER\nTom is a cat")
  }
}
