import SwiftUI

struct DayNightBar: View {
    let timeZone: TimeZone
    let selectedDate: Date
    @Binding var hourOffset: Double
    /// Where the current drag began, or nil when not dragging.
    @State private var dragStart: (location: CGPoint, dayStart: Date, fraction: CGFloat)?

    private let markerSize: CGFloat = 24
    private let grabWidth: CGFloat = 32
    private let totalHeight: CGFloat = 24

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // Tick marks - every 15 minutes (96 ticks)
                ForEach(0..<97, id: \.self) { tick in
                    let hour = Double(tick) / 4.0
                    let x = CGFloat(tick) / 96.0 * geo.size.width
                    let isHourMark = tick % 4 == 0
                    let isMajorMark = tick % 24 == 0 // 0, 6, 12, 18, 24

                    let tickH: CGFloat = isMajorMark ? 14 : (isHourMark ? 9 : 5)
                    let tickW: CGFloat = 1.0
                    let isDaytime = hour >= 6 && hour <= 18
                    let tickColor = isDaytime ? Color.orange : Color(nsColor: NSColor(name: nil, dynamicProvider: { $0.bestMatch(from: [.darkAqua]) == .darkAqua ? NSColor(white: 0.4, alpha: 1) : .black }))

                    Rectangle()
                        .fill(tickColor)
                        .frame(width: tickW, height: tickH)
                        .position(x: x, y: totalHeight / 2)
                }

                // Draggable marker circle
                let clampedX = markerPosition(in: geo.size.width)
                ZStack {
                    Circle()
                        .fill(Color(white: 0.92))
                        .shadow(color: .black.opacity(0.3), radius: 2, x: 0, y: 1)
                    HStack(spacing: 1) {
                        Image(systemName: "chevron.left")
                        Image(systemName: "chevron.right")
                    }
                    .font(.system(size: 7, weight: .bold))
                    .foregroundColor(Color(white: 0.35))
                }
                .frame(width: markerSize, height: markerSize)
                .frame(width: grabWidth)
                .contentShape(Rectangle())
                .gesture(dragGesture(width: geo.size.width))
                .position(x: clampedX, y: totalHeight / 2)
            }
            .frame(height: totalHeight)
            .contentShape(Rectangle())
            // Simultaneous, so single clicks still reach the row and select the city.
            .simultaneousGesture(
                TapGesture(count: 2).onEnded {
                    withAnimation(.easeOut(duration: 0.3)) {
                        hourOffset = 0
                    }
                }
            )
        }
        .frame(height: totalHeight)
    }

    /// Only the handle is draggable, and a plain click on it does nothing, so a
    /// misclick on the timeline can't change the time.
    private func dragGesture(width: CGFloat) -> some Gesture {
        // Global coordinates, because the handle moves during the drag.
        DragGesture(minimumDistance: 3, coordinateSpace: .global)
            .onChanged { value in
                var cal = Calendar.current
                cal.timeZone = timeZone
                let start: (location: CGPoint, dayStart: Date, fraction: CGFloat)
                // Match the location too: a cancelled drag never reaches onEnded.
                if let current = dragStart, current.location == value.startLocation {
                    start = current
                } else {
                    start = (value.startLocation, cal.startOfDay(for: selectedDate), markerPosition(in: width) / width)
                    dragStart = start
                }

                // Stop at 23:59 so the drag stays within the day it started on.
                let fraction = start.fraction + value.translation.width / width
                let targetHour = max(0, min(fraction * 24, 24 - 1.0 / 60))
                let targetDate = start.dayStart.addingTimeInterval(targetHour * 3600)
                let diff = targetDate.timeIntervalSince(Date()) / 3600.0
                hourOffset = (diff * 60).rounded() / 60 // snap to 1 minute
            }
            .onEnded { _ in dragStart = nil }
    }

    private func markerPosition(in width: CGFloat) -> CGFloat {
        var cal = Calendar.current
        cal.timeZone = timeZone
        let hour = cal.component(.hour, from: selectedDate)
        let minute = cal.component(.minute, from: selectedDate)
        let fraction = (Double(hour) + Double(minute) / 60.0) / 24.0
        return fraction * width
    }
}
