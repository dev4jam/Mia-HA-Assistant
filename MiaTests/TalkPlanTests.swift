import Foundation
import SwiftUI
import Testing

@testable import Mia

nonisolated struct Room: Sendable, CustomTestStringConvertible {
  let name: String
  let width: CGFloat
  let height: CGFloat
  var leading: CGFloat = 0
  var trailing: CGFloat = 0
  var fold: CGRect?
  var panel: HorizontalEdge?

  var testDescription: String { name }
  var plan: TalkPlan {
    TalkPlan(size: CGSize(width: width, height: height), leading: leading, trailing: trailing, fold: fold,
      panel: panel)
  }

  var parts: TalkPlan.Parts {
    let header: CGFloat = plan.hasCompactHeader ? 70 : 170

    return plan.parts(header: header * plan.factor)
  }

  /// Sizes measured on the simulator.
  static let all = [
    Room(name: "iPhone", width: 402, height: 778),
    Room(name: "iPhone on its side", width: 874, height: 381, leading: 62, trailing: 62),
    Room(name: "Duo closed", width: 466, height: 644, trailing: 84),
    Room(name: "Duo closed on its side", width: 678, height: 432, trailing: 84),
    Room(name: "Duo closed on the other side", width: 678, height: 432, leading: 84),
    Room(name: "Duo open", width: 951, height: 635, panel: .trailing),
    Room(name: "Duo open upright", width: 669, height: 917),
    Room(
      name: "Duo half open like a book", width: 951, height: 635,
      fold: CGRect(x: 455.5, y: 0, width: 40, height: 669), panel: .trailing),
    Room(
      name: "Duo half open like a laptop", width: 669, height: 917,
      fold: CGRect(x: 0, y: 455.5, width: 669, height: 40)),
    Room(name: "iPad", width: 1_032, height: 1_332),
    Room(name: "iPad on its side", width: 1_376, height: 988),
    Room(name: "iPad mini on its side", width: 1_133, height: 700),
    Room(name: "iPad, a third of the window", width: 375, height: 1_000),
    Room(name: "iPad, half of the window", width: 683, height: 980),
  ]
}

struct TalkPlanTests {
  @Test(arguments: Room.all) func everythingIsOnTheScreenAndNothingOverlaps(_ room: Room) {
    let screen = CGRect(x: 0, y: 0, width: room.width, height: room.height)
    let parts = room.parts.all

    for (index, part) in parts.enumerated() {
      #expect(screen.contains(part), "part \(index)")

      for other in parts.dropFirst(index + 1) { #expect(!part.insetBy(dx: 0.5, dy: 0.5).intersects(other)) }
    }
  }

  @Test(arguments: Room.all) func theDialIsLargeEnoughToRead(_ room: Room) {
    #expect(room.parts.dial.width == room.parts.dial.height)
    #expect(room.parts.dial.width >= 220)
  }

  @Test(arguments: Room.all) func theFoldStaysEmpty(_ room: Room) {
    guard let fold = room.fold else { return }

    #expect(room.parts.all.allSatisfy { !$0.intersects(fold) })
  }

  /// Only the buttons may stand in the strip beside the outer screen, and not over the camera in its corner.
  @Test(arguments: Room.all) func theSidesAreKeptFree(_ room: Room) {
    let plan = room.plan
    let safe = plan.leading...(room.width - plan.trailing)

    #expect(room.parts.all.dropLast().allSatisfy { safe.contains($0.minX) && safe.contains($0.maxX) })

    if abs(plan.leading - plan.trailing) > 1 {
      #expect(!safe.contains(room.parts.bar.midX))
      #expect(room.parts.bar.minY >= 84 && room.parts.bar.maxY <= room.height - 84)
    }
  }

  @Test func choosesTheShapeByTheRoom() {
    #expect(
      Room.all.map(\.plan.shape) == [
        .tall, .low, .tall, .low, .low, .wide, .tall, .wide, .tall, .tall, .wide, .wide, .tall, .tall,
      ])
  }

  /// The row stands at the same edge of the phone, so it must be as long, and its buttons in the same places.
  @Test func aTurnedPhoneKeepsItsRowOfButtons() {
    let upright = Room.all[0].plan
    let turned = Room.all[1].plan

    #expect(abs(upright.bar.width - turned.bar.height) <= 1 && upright.bar.height == turned.bar.width)
    #expect(!turned.isBarSmall && turned.barItems == upright.barItems.reversed())
    #expect(upright.barItems.first == .chat && turned.barItems.last == .chat)
  }

  /// The outer screen of an iPhone Duo has its buttons in the strip in every direction, so they never change places.
  @Test func theStripKeepsItsOrder() {
    for room in Room.all[2...4] { #expect(room.plan.isBarSmall) }

    for room in Room.all[2...5] { #expect(room.plan.barItems.first == .chat) }
  }

  /// The open iPhone Duo has its buttons in the panel at the side, as large and as far apart as on an iPhone.
  @Test func theOpenScreenHasTheRowAtItsSide() {
    let room = Room.all[5]
    let bar = room.parts.bar

    #expect(room.plan.isBarVertical && !room.plan.isBarSmall && bar.size == CGSize(width: 88, height: 360))
    #expect(bar.minX > room.width - 104 && bar.maxX < room.width && abs(bar.midY - room.height / 2) < 1)
    // Upright there is no panel at the side, whatever the system says.
    #expect(!TalkPlan(size: CGSize(width: 669, height: 917), panel: .trailing).isBarVertical)
  }

  /// The system keeps room at the side only for a moment after the start. Nothing may jump then.
  @Test func theRoomOfTheSystemChangesNothing() {
    let size = CGSize(width: 951, height: 635)

    #expect(TalkPlan(size: size, trailing: 84, panel: .trailing) == TalkPlan(size: size, panel: .trailing))
  }

  @Test func aVeryLowWindowGetsTheSmallRow() {
    let plan = TalkPlan(size: CGSize(width: 700, height: 310))
    #expect(plan.isBarSmall && plan.parts(header: 100).bar.maxY <= 310)
  }

  /// Folding and unfolding must not make things jump.
  @Test func theBookPoseLooksLikeTheOpenScreen() {
    let flat = Room.all[5].parts
    let half = Room.all[7].parts

    #expect(abs(flat.dial.midX - half.dial.midX) < 15 && abs(flat.bar.midX - half.bar.midX) < 15)
  }

  @Test func partsAreLargerOnALargeScreen() {
    #expect(Room.all[0].plan.factor == 1 && Room.all[9].plan.factor == 1.6)
  }
}
