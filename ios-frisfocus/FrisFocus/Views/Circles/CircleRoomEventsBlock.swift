//
//  CircleRoomEventsBlock.swift
//  FrisFocus
//
//  The circle room's events foothold (VISION §16): the Events section
//  for this circle, the "New event" form, and the event page — all
//  self-contained so the room only has to place it.
//

import SwiftUI

struct CircleRoomEventsBlock: View {
    let circleId: UUID

    @Environment(Store.self) private var store
    @State private var creating: FFCircle?
    @State private var openEvent: CircleRoomEventTarget?

    var body: some View {
        Group {
            if let circle = store.circle(by: circleId) {
                CircleEventsSection(
                    circle: circle,
                    onCreate: { creating = circle },
                    onOpenEvent: { openEvent = CircleRoomEventTarget(id: $0.id) }
                )
            }
        }
        .onAppear { store.refreshRecurringEvents() }
        .sheet(item: $creating) { circle in
            CreateCircleEventView(circle: circle) { event in
                // Open the new event once the form has gone.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    openEvent = CircleRoomEventTarget(id: event.id)
                }
            }
            .environment(store)
        }
        .fullScreenCover(item: $openEvent) { target in
            CircleEventDetailView(eventId: target.id)
                .environment(store)
        }
    }
}

private struct CircleRoomEventTarget: Identifiable {
    let id: UUID
}
