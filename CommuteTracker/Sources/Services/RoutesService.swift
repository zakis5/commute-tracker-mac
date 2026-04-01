import Foundation

struct RoutesService {
    private let apiKey: String

    init() {
        guard let key = Bundle.main.infoDictionary?["GoogleMapsAPIKey"] as? String,
              key != "YOUR_API_KEY_HERE", !key.isEmpty else {
            fatalError("GOOGLE_MAPS_API_KEY not configured in Secrets.xcconfig")
        }
        self.apiKey = key
    }

    func fetchDrivingRoute(from origin: Coordinate, to destination: Coordinate) async throws -> CommuteRoute {
        let url = URL(string: "https://routes.googleapis.com/directions/v2:computeRoutes")!

        let body: [String: Any] = [
            "origin": [
                "location": [
                    "latLng": ["latitude": origin.latitude, "longitude": origin.longitude]
                ]
            ],
            "destination": [
                "location": [
                    "latLng": ["latitude": destination.latitude, "longitude": destination.longitude]
                ]
            ],
            "travelMode": "DRIVE",
            "routingPreference": "TRAFFIC_AWARE"
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "X-Goog-Api-Key")
        request.setValue(
            "routes.duration,routes.distanceMeters,routes.legs.duration,routes.legs.distanceMeters",
            forHTTPHeaderField: "X-Goog-FieldMask"
        )
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? -1
            let errorBody = String(data: data, encoding: .utf8) ?? "unknown"
            throw RoutesError.apiError(statusCode: statusCode, message: errorBody)
        }

        return try parseRoutesResponse(data)
    }

    func fetchWalkingRoute(from origin: Coordinate, to destination: Coordinate) async throws -> CommuteRoute {
        let url = URL(string: "https://routes.googleapis.com/directions/v2:computeRoutes")!

        let body: [String: Any] = [
            "origin": [
                "location": [
                    "latLng": ["latitude": origin.latitude, "longitude": origin.longitude]
                ]
            ],
            "destination": [
                "location": [
                    "latLng": ["latitude": destination.latitude, "longitude": destination.longitude]
                ]
            ],
            "travelMode": "WALK"
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "X-Goog-Api-Key")
        request.setValue(
            "routes.duration,routes.distanceMeters",
            forHTTPHeaderField: "X-Goog-FieldMask"
        )
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? -1
            let errorBody = String(data: data, encoding: .utf8) ?? "unknown"
            throw RoutesError.apiError(statusCode: statusCode, message: errorBody)
        }

        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let routes = json?["routes"] as? [[String: Any]],
              let route = routes.first else {
            throw RoutesError.noRouteFound
        }

        let durationSeconds = parseDuration(route["duration"] as? String ?? "0s")
        let distanceMeters = route["distanceMeters"] as? Int ?? 0

        return CommuteRoute(
            totalDurationSeconds: durationSeconds,
            totalDistanceMeters: distanceMeters,
            segments: [
                RouteSegment(label: "Walk", durationSeconds: durationSeconds, distanceMeters: distanceMeters)
            ]
        )
    }

    func fetchTransitRoute(from origin: Coordinate, to destination: Coordinate) async throws -> CommuteRoute {
        let url = URL(string: "https://routes.googleapis.com/directions/v2:computeRoutes")!

        let body: [String: Any] = [
            "origin": [
                "location": [
                    "latLng": ["latitude": origin.latitude, "longitude": origin.longitude]
                ]
            ],
            "destination": [
                "location": [
                    "latLng": ["latitude": destination.latitude, "longitude": destination.longitude]
                ]
            ],
            "travelMode": "TRANSIT",
            "transitPreferences": [
                "allowedTravelModes": ["TRAIN"]
            ]
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "X-Goog-Api-Key")
        request.setValue(
            "routes.duration,routes.distanceMeters,routes.legs.duration,routes.legs.distanceMeters,routes.legs.steps.transitDetails,routes.legs.steps.travelMode,routes.legs.steps.staticDuration",
            forHTTPHeaderField: "X-Goog-FieldMask"
        )
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? -1
            let errorBody = String(data: data, encoding: .utf8) ?? "unknown"
            throw RoutesError.apiError(statusCode: statusCode, message: errorBody)
        }

        return try parseTransitResponse(data)
    }

    private func parseTransitResponse(_ data: Data) throws -> CommuteRoute {
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let routes = json?["routes"] as? [[String: Any]],
              let route = routes.first else {
            throw RoutesError.noRouteFound
        }

        let totalDurationString = route["duration"] as? String ?? "0s"
        let totalDurationSeconds = parseDuration(totalDurationString)
        let totalDistanceMeters = route["distanceMeters"] as? Int ?? 0

        var segments: [RouteSegment] = []
        var totalWalkSeconds = 0

        if let legs = route["legs"] as? [[String: Any]],
           let leg = legs.first,
           let steps = leg["steps"] as? [[String: Any]] {
            for step in steps {
                let travelMode = step["travelMode"] as? String ?? "WALK"
                let stepDuration = parseDuration(step["staticDuration"] as? String ?? "0s")

                if travelMode == "TRANSIT" {
                    let label: String
                    if let transitDetails = step["transitDetails"] as? [String: Any],
                       let transitLine = transitDetails["transitLine"] as? [String: Any] {
                        let lineName = transitLine["nameShort"] as? String
                            ?? transitLine["name"] as? String
                            ?? "Transit"
                        let vehicle = transitLine["vehicle"] as? [String: Any]
                        let vehicleType = vehicle?["type"] as? String ?? ""
                        if vehicleType == "HEAVY_RAIL" || vehicleType == "SUBWAY" || vehicleType == "RAIL" {
                            label = "BART (\(lineName))"
                        } else {
                            label = lineName
                        }
                    } else {
                        label = "Transit"
                    }
                    segments.append(RouteSegment(label: label, durationSeconds: stepDuration, distanceMeters: 0))
                } else {
                    totalWalkSeconds += stepDuration
                }
            }
        }

        if totalWalkSeconds > 0 {
            segments.append(RouteSegment(label: "Walk", durationSeconds: totalWalkSeconds, distanceMeters: 0))
        }

        if segments.isEmpty {
            segments.append(RouteSegment(label: "Transit", durationSeconds: totalDurationSeconds, distanceMeters: totalDistanceMeters))
        }

        return CommuteRoute(
            totalDurationSeconds: totalDurationSeconds,
            totalDistanceMeters: totalDistanceMeters,
            segments: segments
        )
    }

    private func parseRoutesResponse(_ data: Data) throws -> CommuteRoute {
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let routes = json?["routes"] as? [[String: Any]],
              let route = routes.first else {
            throw RoutesError.noRouteFound
        }

        let durationString = route["duration"] as? String ?? "0s"
        let durationSeconds = parseDuration(durationString)
        let distanceMeters = route["distanceMeters"] as? Int ?? 0

        return CommuteRoute(
            totalDurationSeconds: durationSeconds,
            totalDistanceMeters: distanceMeters,
            segments: [
                RouteSegment(label: "Drive", durationSeconds: durationSeconds, distanceMeters: distanceMeters)
            ]
        )
    }

    /// Parses a duration string like "1234s" into seconds.
    private func parseDuration(_ duration: String) -> Int {
        let cleaned = duration.replacingOccurrences(of: "s", with: "")
        return Int(cleaned) ?? 0
    }
}

enum RoutesError: LocalizedError {
    case apiError(statusCode: Int, message: String)
    case noRouteFound

    var errorDescription: String? {
        switch self {
        case .apiError(let code, let message):
            return "Routes API error (\(code)): \(message)"
        case .noRouteFound:
            return "No route found in API response"
        }
    }
}
