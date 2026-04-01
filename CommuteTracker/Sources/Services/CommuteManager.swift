import Foundation
import SwiftUI

@Observable
final class CommuteManager {
    static let refreshIntervalSeconds: Int = 300 // 5 minutes

    private(set) var drivingRoute: CommuteRoute?
    private(set) var multimodalRoute: CommuteRoute?
    private(set) var drivingWeather: ArrivalWeather?
    private(set) var multimodalWeather: ArrivalWeather?
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    private(set) var lastRefreshDate: Date?
    private(set) var secondsUntilNextRefresh: Int = refreshIntervalSeconds

    private let routesService = RoutesService()
    private let weatherService = WeatherService()
    private var refreshTask: Task<Void, Never>?
    private var countdownTask: Task<Void, Never>?
    var direction: CommuteDirection = .homeToOffice

    func startAutoRefresh() {
        refreshTask?.cancel()
        refreshTask = Task {
            await fetchAllRoutes()
            while !Task.isCancelled {
                startCountdown()
                try? await Task.sleep(for: .seconds(Self.refreshIntervalSeconds))
                guard !Task.isCancelled else { break }
                await fetchAllRoutes()
            }
        }
    }

    func stopAutoRefresh() {
        refreshTask?.cancel()
        countdownTask?.cancel()
    }

    private func startCountdown() {
        countdownTask?.cancel()
        secondsUntilNextRefresh = Self.refreshIntervalSeconds
        countdownTask = Task {
            while !Task.isCancelled && secondsUntilNextRefresh > 0 {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { break }
                await MainActor.run {
                    if self.secondsUntilNextRefresh > 0 {
                        self.secondsUntilNextRefresh -= 1
                    }
                }
            }
        }
    }

    func fetchAllRoutes() async {
        isLoading = true
        errorMessage = nil
        defer {
            isLoading = false
            lastRefreshDate = Date()
        }

        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.fetchDrivingRoute() }
            group.addTask { await self.fetchMultimodalRoute() }
        }

        await fetchArrivalWeather()
    }

    private func fetchArrivalWeather() async {
        let destination: Coordinate
        switch direction {
        case .homeToOffice: destination = Locations.office
        case .officeToHome: destination = Locations.home
        }

        do {
            let forecast = try await weatherService.fetchHourlyForecast(at: destination)
            let now = Date()

            if let driveDuration = drivingRoute?.totalDurationSeconds {
                let arrivalDate = now.addingTimeInterval(Double(driveDuration))
                let weather = weatherService.arrivalWeather(forecast: forecast, arrivalDate: arrivalDate)
                await MainActor.run { self.drivingWeather = weather }
            }

            if let multiDuration = multimodalRoute?.totalDurationSeconds {
                let arrivalDate = now.addingTimeInterval(Double(multiDuration))
                let weather = weatherService.arrivalWeather(forecast: forecast, arrivalDate: arrivalDate)
                await MainActor.run { self.multimodalWeather = weather }
            }
        } catch {
            // Weather is non-critical — silently fail
        }
    }

    private func fetchDrivingRoute() async {
        let driveOrigin: Coordinate
        let driveDestination: Coordinate
        let walkOrigin: Coordinate
        let walkDestination: Coordinate

        switch direction {
        case .homeToOffice:
            driveOrigin = Locations.home
            driveDestination = Locations.parking
            walkOrigin = Locations.parking
            walkDestination = Locations.office
        case .officeToHome:
            driveOrigin = Locations.parking
            driveDestination = Locations.home
            walkOrigin = Locations.office
            walkDestination = Locations.parking
        }

        do {
            async let driveResult = routesService.fetchDrivingRoute(from: driveOrigin, to: driveDestination)
            async let walkResult = routesService.fetchWalkingRoute(from: walkOrigin, to: walkDestination)

            let drive = try await driveResult
            let walk = try await walkResult

            let totalDuration = drive.totalDurationSeconds + walk.totalDurationSeconds
            let totalDistance = drive.totalDistanceMeters + walk.totalDistanceMeters

            let route = CommuteRoute(
                totalDurationSeconds: totalDuration,
                totalDistanceMeters: totalDistance,
                segments: [
                    RouteSegment(label: "Drive", durationSeconds: drive.totalDurationSeconds, distanceMeters: drive.totalDistanceMeters),
                    RouteSegment(label: "Walk", durationSeconds: walk.totalDurationSeconds, distanceMeters: walk.totalDistanceMeters)
                ]
            )
            await MainActor.run { self.drivingRoute = route }
        } catch {
            await MainActor.run { self.errorMessage = error.localizedDescription }
        }
    }

    func fetchMultimodalRoute() async {
        let driveLeg: (from: Coordinate, to: Coordinate)
        let transitLeg: (from: Coordinate, to: Coordinate)

        switch direction {
        case .homeToOffice:
            driveLeg = (from: Locations.home, to: Locations.walnutCreekBART)
            transitLeg = (from: Locations.walnutCreekBART, to: Locations.office)
        case .officeToHome:
            driveLeg = (from: Locations.walnutCreekBART, to: Locations.home)
            transitLeg = (from: Locations.office, to: Locations.walnutCreekBART)
        }

        do {
            async let driveResult = routesService.fetchDrivingRoute(from: driveLeg.from, to: driveLeg.to)
            async let transitResult = routesService.fetchTransitRoute(from: transitLeg.from, to: transitLeg.to)

            let drive = try await driveResult
            let transit = try await transitResult

            let driveSegment = RouteSegment(
                label: direction == .homeToOffice ? "Drive to BART" : "Drive from BART",
                durationSeconds: drive.totalDurationSeconds,
                distanceMeters: drive.totalDistanceMeters
            )

            var allSegments = [driveSegment]
            allSegments.append(contentsOf: transit.segments)

            let totalDuration = drive.totalDurationSeconds + transit.totalDurationSeconds
            let totalDistance = drive.totalDistanceMeters + transit.totalDistanceMeters

            let combined = CommuteRoute(
                totalDurationSeconds: totalDuration,
                totalDistanceMeters: totalDistance,
                segments: allSegments
            )

            await MainActor.run { self.multimodalRoute = combined }
        } catch {
            await MainActor.run { self.errorMessage = error.localizedDescription }
        }
    }
}
