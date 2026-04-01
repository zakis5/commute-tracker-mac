import SwiftUI

struct StatusBarView: View {
    let lastRefreshDate: Date?
    let secondsUntilNextRefresh: Int

    var body: some View {
        HStack {
            if let lastRefresh = lastRefreshDate {
                Text("Updated \(lastRefresh, format: .dateTime.hour().minute())")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            Spacer()

            Text("Next in \(formattedCountdown)")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }

    private var formattedCountdown: String {
        let minutes = secondsUntilNextRefresh / 60
        let seconds = secondsUntilNextRefresh % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}
