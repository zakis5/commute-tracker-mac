import SwiftUI

struct ContentView: View {
    @State private var manager = CommuteManager()

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Image(systemName: "car.fill")
                    .foregroundStyle(.blue)
                Text("Commute Tracker")
                    .font(.title2.bold())
                Spacer()
            }

            HStack {
                Text("Home → Office")
                    .font(.headline)
                    .foregroundStyle(.secondary)
                Spacer()
            }

            ETACardView(
                title: "Driving",
                iconName: "car.fill",
                durationSeconds: manager.drivingRoute?.totalDurationSeconds,
                distanceMeters: manager.drivingRoute?.totalDistanceMeters,
                segments: manager.drivingRoute?.segments ?? [],
                arrivalWeather: manager.drivingWeather,
                isLoading: manager.isLoading
            )

            ETACardView(
                title: "BART + Drive",
                iconName: "tram.fill",
                durationSeconds: manager.multimodalRoute?.totalDurationSeconds,
                distanceMeters: manager.multimodalRoute?.totalDistanceMeters,
                segments: manager.multimodalRoute?.segments ?? [],
                arrivalWeather: manager.multimodalWeather,
                isLoading: manager.isLoading
            )

            if let error = manager.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Spacer()

            StatusBarView(
                lastRefreshDate: manager.lastRefreshDate,
                secondsUntilNextRefresh: manager.secondsUntilNextRefresh
            )
        }
        .padding(20)
        .frame(minWidth: 350, minHeight: 400)
        .task {
            manager.startAutoRefresh()
        }
    }
}
