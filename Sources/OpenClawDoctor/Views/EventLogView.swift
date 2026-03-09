import SwiftUI

/// Full event log view (opened from menu)
struct EventLogView: View {
    @ObservedObject var eventLog: EventLog
    @State private var selectedCategory: EventCategory? = nil
    @State private var searchText = ""

    private var filtered: [HealthEvent] {
        eventLog.events.filter { event in
            let matchCat = selectedCategory == nil || event.category == selectedCategory
            let matchSearch = searchText.isEmpty || event.title.localizedCaseInsensitiveContains(searchText) || event.detail.localizedCaseInsensitiveContains(searchText)
            return matchCat && matchSearch
        }
    }

    var body: some View {
        ZStack {
            DS.surface.ignoresSafeArea()

            VStack(spacing: 0) {
                // ── Title bar
                HStack(spacing: 10) {
                    Image(systemName: "list.bullet.rectangle")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(DS.healthy)
                    Text("事件日志")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(DS.textPrimary)
                    Spacer()
                    Text("\(filtered.count) / \(eventLog.events.count) 条")
                        .font(.system(size: 10, weight: .regular, design: .monospaced))
                        .foregroundStyle(DS.textMuted)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
                .background(
                    DS.surfaceHigh
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(DS.border).frame(height: 0.5)
                        }
                )

                // ── Filter bar
                HStack(spacing: 8) {
                    // Search
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 10))
                            .foregroundStyle(DS.textMuted)
                        TextField("搜索事件…", text: $searchText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 11))
                            .foregroundStyle(DS.textPrimary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(DS.surfaceHigh)
                            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(DS.border, lineWidth: 0.5))
                    )

                    // Category filter chips
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            CategoryChip(label: "全部", isSelected: selectedCategory == nil) {
                                selectedCategory = nil
                            }
                            ForEach([EventCategory.gateway, .config, .opencode, .report, .system], id: \.self) { cat in
                                CategoryChip(label: cat.rawValue, isSelected: selectedCategory == cat) {
                                    selectedCategory = (selectedCategory == cat) ? nil : cat
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(DS.surface.overlay(alignment: .bottom) { Rectangle().fill(DS.border).frame(height: 0.5) })

                // ── Event list
                if filtered.isEmpty {
                    VStack(spacing: 10) {
                        Spacer()
                        Image(systemName: "tray")
                            .font(.system(size: 28, weight: .light))
                            .foregroundStyle(DS.textMuted)
                        Text("暂无符合条件的事件")
                            .font(.system(size: 12))
                            .foregroundStyle(DS.textMuted)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(filtered) { event in
                                LogEventRow(event: event)
                                if event.id != filtered.last?.id {
                                    Rectangle()
                                        .fill(DS.border)
                                        .frame(height: 0.5)
                                        .padding(.horizontal, 14)
                                }
                            }
                        }
                        .padding(.vertical, 6)
                    }
                }
            }
        }
        .frame(minWidth: 400)
        .preferredColorScheme(.dark)
    }
}

// MARK: - Category Chip

struct CategoryChip: View {
    let label: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 10, weight: isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? DS.healthy : DS.textMuted)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    Capsule()
                        .fill(isSelected ? DS.healthy.opacity(0.12) : DS.surfaceHigh)
                        .overlay(Capsule().strokeBorder(isSelected ? DS.healthy.opacity(0.4) : DS.border, lineWidth: 0.5))
                )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Log Event Row

struct LogEventRow: View {
    let event: HealthEvent
    @State private var isHovered = false

    private var severityColor: Color {
        switch event.severity {
        case .info:     return DS.unknown
        case .warning:  return DS.degraded
        case .critical: return DS.down
        }
    }

    private var severityIcon: String {
        switch event.severity {
        case .info:     return "info.circle.fill"
        case .warning:  return "exclamationmark.triangle.fill"
        case .critical: return "xmark.octagon.fill"
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // Severity indicator bar
            RoundedRectangle(cornerRadius: 1.5)
                .fill(severityColor)
                .frame(width: 3)
                .padding(.vertical, 4)

            // Icon
            Image(systemName: severityIcon)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(severityColor)
                .padding(.top, 1)

            // Content
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(event.title)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(DS.textPrimary)
                        .lineLimit(1)
                    Spacer()
                    Text(formatDate(event.timestamp))
                        .font(.system(size: 9, weight: .regular, design: .monospaced))
                        .foregroundStyle(DS.textMuted)
                }
                if !event.detail.isEmpty {
                    Text(event.detail)
                        .font(.system(size: 10))
                        .foregroundStyle(DS.textMuted)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(event.category.rawValue)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(DS.textMuted)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(DS.border))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(isHovered ? DS.surfaceHigh : Color.clear)
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .onHover { isHovered = $0 }
    }

    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM-dd HH:mm:ss"
        return formatter.string(from: date)
    }
}
