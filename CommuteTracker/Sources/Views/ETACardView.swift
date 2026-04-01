import SwiftUI

struct ETACardView: View {
    let title: String
    let iconName: String
    let durationSeconds: Int?
    let distanceMeters: Int?
    let segments: [RouteSegment]
    let arrivalWeather: ArrivalWeather?
    let isLoading: Bool

    init(title: String, iconName: String, durationSeconds: Int? = nil, distanceMeters: Int? = nil, segments: [RouteSegment] = [], arrivalWeather: ArrivalWeather? = nil, isLoading: Bool = false) {
        self.title = title
        self.iconName = iconName
        self.durationSeconds = durationSeconds
        self.distanceMeters = distanceMeters
        self.segments = segments
        self.arrivalWeather = arrivalWeather
        self.isLoading = isLoading
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: iconName)
                    .foregroundStyle(.secondary)
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if isLoading {
                ProgressView()
                    .controlSize(.small)
            } else if let duration = durationSeconds {
                HStack(alignment: .firstTextBaseline) {
                    Text(formattedDuration(duration))
                        .font(.system(size: 28, weight: .semibold, design: .rounded))

                    Spacer()

                    if let weather = arrivalWeather {
                        HStack(spacing: 4) {
                            Image(systemName: weather.iconName)
                                .symbolRenderingMode(.multicolor)
                            Text("\(weather.temperatureF)°F")
                        }
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    }
                }

                if segments.count > 1 {
                    segmentBreakdownView
                }

                if let distance = distanceMeters {
                    Text(formattedDistance(distance))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("--")
                    .font(.system(size: 28, weight: .semibold, design: .rounded))
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.quaternary.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    @ViewBuilder
    private var segmentBreakdownView: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(segments.enumerated()), id: \.offset) { index, segment in
                HStack(spacing: 4) {
                    if index > 0 {
                        Text("+")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    Text("\(segment.durationSeconds / 60) min \(segment.label.lowercased())")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func formattedDuration(_ seconds: Int) -> String {
        let minutes = seconds / 60
        if minutes < 60 {
            return "\(minutes) min"
        }
        let hours = minutes / 60
        let remainingMinutes = minutes % 60
        return "\(hours)h \(remainingMinutes)m"
    }

    private func formattedDistance(_ meters: Int) -> String {
        let miles = Double(meters) / 1609.34
        return String(format: "%.1f miles", miles)
    }
}
