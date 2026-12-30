import SwiftUI
import ServiceManagement

struct ContentView: View {
    @EnvironmentObject var store: TimezoneStore
    @State private var now = Date()
    @State private var showingAdd = false
    @State private var showingSettings = false
    @State private var panelHeight: CGFloat = {
        let saved = UserDefaults.standard.double(forKey: "timezones_panelHeight")
        return CGFloat(saved > 0 ? saved : 500).clamped(min: 300, max: 900)
    }()
    @State private var isDragging = false
    @State private var renamingTimezone: WorldTimezone? = nil
    @State private var renameText = ""
    @State private var colorPickingTimezone: WorldTimezone? = nil
    @State private var pickerColor: Color = .white
    @State private var pickingReferenceHighlight = false
    @State private var showingDatePicker = false
    @State private var keyMonitor: Any?
    /// Incremented on each reset, to scroll to and flash the local timezone.
    @State private var resetCount = 0
    @State private var flashedTimezoneId: String?
    @State private var flashTask: Task<Void, Never>?
    @State private var pickerTimeZone = TimeZone.current
    /// `hourOffset` when the date picker was opened, to tell if a new date was picked.
    @State private var pickerInitialOffset: Double = 0

    let timer = Timer.publish(every: 15, on: .main, in: .common).autoconnect()

    var selectedDate: Date {
        now.addingTimeInterval(store.hourOffset * 3600)
    }

    var body: some View {
        VStack(spacing: 0) {
            if showingSettings {
                settingsView
            } else if showingAdd {
                AddTimezoneView(isShowing: $showingAdd)
                    .environmentObject(store)
            } else if showingDatePicker {
                datePickerView
            } else if let tz = colorPickingTimezone {
                colorPickerView(for: tz)
            } else if pickingReferenceHighlight {
                referenceHighlightPickerView
            } else {
                mainView
            }
        }
        .frame(width: 360, height: panelHeight)
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.4))
        .onReceive(timer) { _ in
            now = Date()
        }
        .onAppear {
            now = Date()
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                if event.keyCode == 53 { // escape
                    if renamingTimezone != nil {
                        // Let the rename field handle escape so it cancels
                        // (rather than commits) the edit.
                        return event
                    }
                    (event.window ?? NSApp.keyWindow)?.orderOut(nil)
                    return nil
                }
                if showingDatePicker {
                    switch event.keyCode {
                    case 123: moveSelectedDay(by: -1) // left arrow
                    case 124: moveSelectedDay(by: 1) // right arrow
                    case 126: moveSelectedDay(by: -7) // up arrow
                    case 125: moveSelectedDay(by: 7) // down arrow
                    default: return event
                    }
                    return nil
                }
                guard !showingAdd && !showingSettings && !showingDatePicker && renamingTimezone == nil && colorPickingTimezone == nil && !pickingReferenceHighlight else {
                    return event
                }
                let modifiers = event.modifierFlags.intersection([.command, .control, .option])
                if modifiers.isEmpty,
                   event.charactersIgnoringModifiers?.lowercased() == "r" {
                    resetToLocal()
                    return nil
                }
                let step = event.modifierFlags.contains(.shift) ? 1.0 : 1.0 / 60.0
                switch event.keyCode {
                case 123: // left arrow
                    store.hourOffset -= step
                    return nil
                case 124: // right arrow
                    store.hourOffset += step
                    return nil
                case 126: // up arrow
                    selectAdjacentTimezone(offset: -1)
                    return nil
                case 125: // down arrow
                    selectAdjacentTimezone(offset: 1)
                    return nil
                default:
                    return event
                }
            }
        }
        .onDisappear {
            if let monitor = keyMonitor {
                NSEvent.removeMonitor(monitor)
                keyMonitor = nil
            }
            flashTask?.cancel()
            flashedTimezoneId = nil
        }
    }

    static let presetColors: [(name: String, hex: String)] = [
        ("Red",    "#FFB3B3B3"),
        ("Orange", "#FFD29EB3"),
        ("Yellow", "#FFF6C9B3"),
        ("Green",  "#B8E3B8B3"),
        ("Teal",   "#B3E0E0B3"),
        ("Blue",   "#B3CCFFB3"),
        ("Purple", "#D9B3FFB3"),
        ("Pink",   "#FFCCE6B3"),
        ("Gray",   "#D9D9D9B3"),
    ]

    @ViewBuilder
    func colorPickerView(for tz: WorldTimezone) -> some View {
        VStack(spacing: 0) {
            HStack {
                Button {
                    colorPickingTimezone = nil
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                        Text("Back")
                    }
                    .font(.caption)
                }
                .buttonStyle(.borderless)
                Spacer()
                Text("Background Color")
                    .font(.headline)
                Spacer()
                Text("Back  ")
                    .font(.caption)
                    .hidden()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            Text(tz.label)
                .font(.system(size: 13))
                .foregroundColor(.secondary)
                .padding(.bottom, 12)

            ColorPicker("Pick a color", selection: $pickerColor, supportsOpacity: true)
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
                .onChange(of: pickerColor) { newColor in
                    if let hex = newColor.toHexString() {
                        store.setBackgroundColor(tz, hex: hex)
                    }
                }

            HStack {
                Button("Clear") {
                    store.setBackgroundColor(tz, hex: nil)
                    colorPickingTimezone = nil
                }
                .buttonStyle(.borderless)
                .foregroundColor(.secondary)

                Spacer()

                Button("Done") {
                    colorPickingTimezone = nil
                }
                .buttonStyle(.borderless)
            }
            .font(.system(size: 12))
            .padding(.horizontal, 16)
            .padding(.bottom, 12)

            Spacer()
        }
    }

    @ViewBuilder
    var referenceHighlightPickerView: some View {
        VStack(spacing: 0) {
            HStack {
                Button {
                    pickingReferenceHighlight = false
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                        Text("Back")
                    }
                    .font(.caption)
                }
                .buttonStyle(.borderless)
                Spacer()
                Text("Reference Highlight")
                    .font(.headline)
                Spacer()
                Text("Back  ")
                    .font(.caption)
                    .hidden()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            ColorPicker("Pick a color", selection: $pickerColor, supportsOpacity: true)
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
                .onChange(of: pickerColor) { newColor in
                    if let hex = newColor.toHexString() {
                        store.referenceHighlightHex = hex
                    }
                }

            HStack {
                Button("Reset to default") {
                    store.referenceHighlightHex = nil
                    pickingReferenceHighlight = false
                }
                .buttonStyle(.borderless)
                .foregroundColor(.secondary)

                Spacer()

                Button("Done") {
                    pickingReferenceHighlight = false
                }
                .buttonStyle(.borderless)
            }
            .font(.system(size: 12))
            .padding(.horizontal, 16)
            .padding(.bottom, 12)

            Spacer()
        }
    }

    @ViewBuilder
    var settingsView: some View {
        VStack(spacing: 0) {
            HStack {
                Button {
                    showingSettings = false
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                        Text("Back")
                    }
                    .font(.caption)
                }
                .buttonStyle(.borderless)
                Spacer()
                Text("Settings")
                    .font(.headline)
                Spacer()
                Text("Back  ")
                    .font(.caption)
                    .hidden()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            VStack(spacing: 12) {
                Toggle("24-hour time", isOn: $store.use24Hour)
                    .toggleStyle(.switch)

                Toggle("Launch on login", isOn: Binding(
                    get: { SMAppService.mainApp.status == .enabled },
                    set: { newValue in
                        do {
                            if newValue {
                                try SMAppService.mainApp.register()
                            } else {
                                try SMAppService.mainApp.unregister()
                            }
                        } catch {
                            // silently ignore
                        }
                    }
                ))
                .toggleStyle(.switch)

                VStack(spacing: 10) {
                    HStack {
                        Text("Menu bar display")
                        Spacer()
                        Picker("", selection: Binding(
                            get: { store.menuBarShowsTime },
                            set: { store.menuBarShowsTime = $0 }
                        )) {
                            Text("Globe icon").tag(false)
                            Text("Time").tag(true)
                        }
                        .frame(width: 120)
                    }

                    if store.menuBarShowsTime {
                        Toggle("Show day of week", isOn: $store.menuBarShowDayOfWeek)
                            .toggleStyle(.switch)
                        Toggle("Show date", isOn: $store.menuBarShowDate)
                            .toggleStyle(.switch)
                        Toggle("Show timezone abbreviation", isOn: $store.menuBarShowAbbreviation)
                            .toggleStyle(.switch)
                    }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 8).fill(.quaternary.opacity(0.5)))

            }
            .padding(.horizontal, 16)

            VStack(alignment: .leading, spacing: 6) {
                Text("Tips")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.secondary)
                Text("\u{2022} Click a time zone to make it the reference, or use \u{2191} \u{2193}")
                Text("\u{2022} Right-click a time zone to rename, recolor, or remove it")
                Text("\u{2022} Drag the slider handle to change the time")
                Text("\u{2022} Use \u{2190} \u{2192} to move by one minute, or hold Shift for one hour")
                Text("\u{2022} Double-click the slider to return to the current time")
                Text("\u{2022} Press R to reset to the current time and your local time zone")
                Text("\u{2022} Click a date, then double-click a day to jump to it")
                Text("\u{2022} In the calendar, arrow keys pick a day, Return confirms")
            }
            .font(.system(size: 11))
            .foregroundColor(.secondary)
            .padding(.horizontal, 16)
            .padding(.top, 16)

            Spacer()
        }
    }

    @ViewBuilder
    var datePickerView: some View {
        // No spacers: the panel centers the header, calendar and footer as a group.
        VStack(spacing: 0) {
            HStack {
                Button {
                    showingDatePicker = false
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                        Text("Back")
                    }
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)
                    .frame(height: 24)
                }
                .buttonStyle(HoverHighlightStyle())
                .frame(width: 80, alignment: .leading)
                Spacer()
                Text("Jump to Date")
                    .font(.headline)
                Spacer()
                Color.clear.frame(width: 80, height: 1) // balances Back
            }
            .padding(.horizontal, 18) // with Back's inset, lines up with the month title
            .padding(.vertical, 8)

            CalendarMonthView(
                selection: selectedDate,
                today: now,
                timeZone: pickerTimeZone,
                onSelect: jumpToDay,
                onConfirm: { showingDatePicker = false }
            )
            .padding(.horizontal, 16)

            HStack(spacing: 8) {
                Button("Today") {
                    store.hourOffset = 0
                    showingDatePicker = false
                }
                .buttonStyle(PickerButtonStyle(isProminent: false))

                Button("Done") {
                    showingDatePicker = false
                }
                .buttonStyle(PickerButtonStyle(isProminent: hasPickedNewDate))
                .keyboardShortcut(.defaultAction)
                .animation(.easeOut(duration: 0.15), value: hasPickedNewDate)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 12)
        }
    }

    @ViewBuilder
    var mainView: some View {
        // Timezone list
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 0) {
                    ForEach(store.sortedTimezones(for: selectedDate)) { tz in
                        let isReference = tz.identifier == store.referenceTimezoneId
                        TimezoneRowView(
                            timezone: tz,
                            selectedDate: selectedDate,
                            localTimeZone: store.referenceTimeZone,
                            hourOffset: $store.hourOffset,
                            isHighlighted: isReference,
                            highlightColor: store.referenceHighlightColor,
                            use24Hour: store.use24Hour,
                            onDateTap: {
                                pickerTimeZone = tz.timeZone
                                pickerInitialOffset = store.hourOffset
                                showingDatePicker = true
                            },
                            isRenaming: renamingTimezone?.identifier == tz.identifier,
                            renameText: $renameText,
                            onRenameCommit: {
                                if !renameText.isEmpty {
                                    store.rename(tz, to: renameText)
                                }
                                renamingTimezone = nil
                            },
                            onRenameCancel: {
                                renamingTimezone = nil
                            }
                        )
                        .overlay(
                            Color.accentColor
                                .opacity(flashedTimezoneId == tz.identifier ? 0.35 : 0)
                                .allowsHitTesting(false)
                        )
                        .onTapGesture {
                            store.referenceTimezoneId = tz.identifier
                        }
                        .contextMenu {
                            if !isReference {
                                Button("Set as reference") {
                                    store.referenceTimezoneId = tz.identifier
                                }
                            }
                            Button("Rename…") {
                                renameText = tz.label
                                renamingTimezone = tz
                            }
                            Menu("Background color") {
                                ForEach(Self.presetColors, id: \.name) { preset in
                                    Button(preset.name) {
                                        store.setBackgroundColor(tz, hex: preset.hex)
                                    }
                                }
                                Divider()
                                Button("Custom…") {
                                    pickerColor = tz.backgroundColor ?? .white
                                    colorPickingTimezone = tz
                                }
                                if tz.backgroundColorHex != nil {
                                    Divider()
                                    Button("Clear color") {
                                        store.setBackgroundColor(tz, hex: nil)
                                    }
                                }
                            }
                            if isReference {
                                Menu("Reference highlight color") {
                                    ForEach(Self.presetColors, id: \.name) { preset in
                                        Button(preset.name) {
                                            store.referenceHighlightHex = preset.hex
                                        }
                                    }
                                    Divider()
                                    Button("Custom…") {
                                        pickerColor = store.referenceHighlightColor
                                        pickingReferenceHighlight = true
                                    }
                                    if store.referenceHighlightHex != nil {
                                        Divider()
                                        Button("Reset to default") {
                                            store.referenceHighlightHex = nil
                                        }
                                    }
                                }
                            }
                            if tz.timeZone.identifier != TimeZone.current.identifier {
                                Button("Remove") { store.remove(tz) }
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            .onChange(of: resetCount) { _ in
                withAnimation(.easeOut(duration: 0.3)) {
                    proxy.scrollTo(store.referenceTimezoneId, anchor: .center)
                }
            }
        }

        Divider()

        // Footer
        VStack(spacing: 6) {
            Button {
                resetToLocal()
            } label: {
                Text("Reset")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(store.canReset ? .white : .secondary.opacity(0.35))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .buttonStyle(ResetButtonStyle(isActive: store.canReset))
            .disabled(!store.canReset)

            HStack {
                Button { showingAdd = true } label: {
                    Label("Add", systemImage: "plus")
                        .labelStyle(TightLabelStyle())
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(HoverHighlightStyle())
                Spacer()
                Button {
                    showingSettings = true
                } label: {
                    Label("Settings", systemImage: "gearshape")
                        .labelStyle(TightLabelStyle())
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(HoverHighlightStyle())
                Spacer()
                Button {
                    NSApplication.shared.terminate(nil)
                } label: {
                    Label("Quit", systemImage: "power")
                        .labelStyle(TightLabelStyle())
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(HoverHighlightStyle())
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 2)

        // Resize handle
        ResizeHandle(isDragging: $isDragging) { delta in
            let newHeight = (panelHeight + delta).clamped(min: 300, max: 900)
            panelHeight = newHeight
            UserDefaults.standard.set(Double(newHeight), forKey: "timezones_panelHeight")
        }
    }

    /// Resets the time and reference city, then scrolls to the local timezone and flashes it.
    func resetToLocal() {
        withAnimation(.easeOut(duration: 0.3)) {
            store.reset()
        }
        resetCount += 1

        flashTask?.cancel()
        flashedTimezoneId = nil
        let localId = store.referenceTimezoneId
        flashTask = Task { @MainActor in
            // Let the scroll finish first, so the flash is seen.
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.12)) { flashedTimezoneId = localId }
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.5)) { flashedTimezoneId = nil }
        }
    }

    var hasPickedNewDate: Bool {
        // Offsets are whole minutes; allow for floating point error.
        abs(store.hourOffset - pickerInitialOffset) > 0.5 / 60
    }

    /// Moves to the given day in the picker's timezone, keeping the time of day.
    func jumpToDay(_ day: Date) {
        var cal = Calendar.current
        cal.timeZone = pickerTimeZone
        var target = cal.dateComponents([.era, .year, .month, .day], from: day)
        let time = cal.dateComponents([.hour, .minute, .second], from: selectedDate)
        target.hour = time.hour
        target.minute = time.minute
        target.second = time.second
        if let date = cal.date(from: target) {
            let diff = date.timeIntervalSince(now) / 3600.0
            store.hourOffset = (diff * 60).rounded() / 60
        }
    }

    func moveSelectedDay(by days: Int) {
        var cal = Calendar.current
        cal.timeZone = pickerTimeZone
        if let day = cal.date(byAdding: .day, value: days, to: selectedDate) {
            jumpToDay(day)
        }
    }

    func selectAdjacentTimezone(offset: Int) {
        let sorted = store.sortedTimezones(for: selectedDate)
        guard !sorted.isEmpty else { return }
        if let currentIdx = sorted.firstIndex(where: { $0.identifier == store.referenceTimezoneId }) {
            let newIdx = currentIdx + offset
            guard newIdx >= 0 && newIdx < sorted.count else { return }
            store.referenceTimezoneId = sorted[newIdx].identifier
        } else {
            store.referenceTimezoneId = sorted[0].identifier
        }
    }

    var offsetLabel: String {
        let h = Int(store.hourOffset)
        let m = Int((store.hourOffset - Double(h)) * 60)
        let sign = store.hourOffset >= 0 ? "+" : ""
        if m == 0 {
            return "\(sign)\(h)h from now"
        } else {
            return "\(sign)\(h)h \(abs(m))m from now"
        }
    }
}

struct ResetButtonStyle: ButtonStyle {
    let isActive: Bool
    @State private var isHovered = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(backgroundColor(pressed: configuration.isPressed))
            )
            .contentShape(Rectangle())
            .onHover { isHovered = $0 }
    }
    private func backgroundColor(pressed: Bool) -> Color {
        if !isActive {
            return Color.primary.opacity(0.025)
        }
        if pressed { return Color.primary.opacity(0.26) }
        if isHovered { return Color.primary.opacity(0.30) }
        return Color.primary.opacity(0.23)
    }
}

struct PickerButtonStyle: ButtonStyle {
    let isProminent: Bool
    @State private var isHovered = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(isProminent ? .white : .primary)
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(isProminent ? Color.accentColor : Color.primary.opacity(isHovered ? 0.16 : 0.09))
            )
            .brightness(isProminent && isHovered ? 0.06 : 0)
            .contentShape(Rectangle())
            .onHover { isHovered = $0 }
            .opacity(configuration.isPressed ? 0.7 : 1.0)
    }
}

struct TightLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon
            configuration.title
        }
    }
}

struct HoverHighlightStyle: ButtonStyle {
    @State private var isHovered = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(Color.primary.opacity(isHovered ? 0.12 : 0))
            )
            .contentShape(Rectangle())
            .onHover { isHovered = $0 }
            .opacity(configuration.isPressed ? 0.7 : 1.0)
    }
}
