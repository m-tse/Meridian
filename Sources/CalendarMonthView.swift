import SwiftUI

/// A month grid for picking a day, as seen in `timeZone`.
struct CalendarMonthView: View {
    let selection: Date
    let today: Date
    let timeZone: TimeZone
    let onSelect: (Date) -> Void
    /// Called when a day is double-clicked, after `onSelect`.
    let onConfirm: () -> Void

    @State private var displayedMonth: Date
    @State private var hasClickedDay = false

    init(selection: Date, today: Date, timeZone: TimeZone, onSelect: @escaping (Date) -> Void, onConfirm: @escaping () -> Void) {
        self.selection = selection
        self.today = today
        self.timeZone = timeZone
        self.onSelect = onSelect
        self.onConfirm = onConfirm
        _displayedMonth = State(initialValue: selection)
    }

    private var calendar: Calendar {
        var cal = Calendar.current
        cal.timeZone = timeZone
        return cal
    }

    var body: some View {
        let cal = calendar
        let days = Self.gridDays(for: displayedMonth, calendar: cal)

        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Text(monthTitle)
                    .font(.system(size: 18, weight: .semibold))
                Spacer()
                monthButton("chevron.left", label: "Previous month", offset: -1)
                monthButton("chevron.right", label: "Next month", offset: 1)
            }
            .padding(.leading, 10)
            .padding(.bottom, 4)

            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    Text(cal.shortStandaloneWeekdaySymbols[(i + cal.firstWeekday - 1) % 7])
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.bottom, 4)

            // Always six weeks, so the layout doesn't jump between months.
            ForEach(0..<6, id: \.self) { week in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { weekday in
                        let day = days[week * 7 + weekday]
                        CalendarDayButton(
                            day: cal.component(.day, from: day),
                            isInMonth: cal.isDate(day, equalTo: displayedMonth, toGranularity: .month),
                            isSelected: cal.isDate(day, inSameDayAs: selection),
                            isToday: cal.isDate(day, inSameDayAs: today),
                            isPast: day < cal.startOfDay(for: today)
                        ) {
                            handleClick(on: day)
                        }
                    }
                }
                .frame(minHeight: 24, maxHeight: 44)
            }
        }
        // Compare days, not instants: `selection` also moves as the clock ticks,
        // which mustn't pull the user back from a month they're browsing.
        .onChange(of: cal.startOfDay(for: selection)) { newValue in
            displayedMonth = newValue
        }
    }

    private func handleClick(on day: Date) {
        // Reading the click count, rather than using a double-tap gesture, lets
        // the first click select immediately.
        if let event = NSApp.currentEvent, event.type == .leftMouseUp, event.clickCount > 1 {
            // The first click already selected the day. Don't select again: if it
            // was in a neighbouring month, a different day is under the cursor now.
            // Without a first click here, this is the tail of a double-click on
            // whatever opened the calendar, so ignore it.
            if hasClickedDay { onConfirm() }
            return
        }
        hasClickedDay = true
        onSelect(day)
    }

    private var monthTitle: String {
        let fmt = DateFormatter()
        fmt.timeZone = timeZone
        fmt.setLocalizedDateFormatFromTemplate("MMMM yyyy")
        return fmt.string(from: displayedMonth)
    }

    private func monthButton(_ icon: String, label: String, offset: Int) -> some View {
        Button {
            if let month = calendar.date(byAdding: .month, value: offset, to: displayedMonth) {
                displayedMonth = month
            }
        } label: {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.secondary)
                .frame(width: 24, height: 24)
        }
        .buttonStyle(HoverHighlightStyle())
        .accessibilityLabel(label)
    }

    /// The 42 days shown for a month, including the neighbouring months' days.
    static func gridDays(for month: Date, calendar: Calendar) -> [Date] {
        let comps = calendar.dateComponents([.era, .year, .month], from: month)
        let first = calendar.date(from: comps) ?? month
        let leading = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        return (0..<42).map { calendar.date(byAdding: .day, value: $0 - leading, to: first) ?? first }
    }
}

private struct CalendarDayButton: View {
    let day: Int
    let isInMonth: Bool
    let isSelected: Bool
    let isToday: Bool
    let isPast: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Text("\(day)")
                .font(.system(size: 15, weight: isSelected || isToday ? .semibold : .regular))
                .monospacedDigit()
                .foregroundColor(textColor)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    Circle()
                        .fill(fillColor)
                        .padding(2)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var textColor: Color {
        if isSelected { return .white }
        if isToday { return .accentColor }
        // Past days are only dimmed; they can still be picked.
        if isPast { return .secondary.opacity(0.45) }
        // Upcoming days of a neighbouring month sit between past and current.
        return isInMonth ? .primary : .primary.opacity(0.6)
    }

    private var fillColor: Color {
        if isSelected { return .accentColor }
        return isHovered ? Color.primary.opacity(0.1) : .clear
    }
}
