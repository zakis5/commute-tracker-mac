import Foundation

struct CommuteRoute {
    let totalDurationSeconds: Int
    let totalDistanceMeters: Int
    let segments: [RouteSegment]
}

struct RouteSegment {
    let label: String
    let durationSeconds: Int
    let distanceMeters: Int
}

struct Coordinate {
    let latitude: Double
    let longitude: Double
}

enum CommuteDirection: String {
    case homeToOffice
    case officeToHome
}

enum CommuteMode: String {
    case drive
    case bartMultimodal
}

enum Locations {
    static let home = Coordinate(latitude: 37.8216, longitude: -121.9999)
    static let office = Coordinate(latitude: 37.7897, longitude: -122.3972)
    static let parking = Coordinate(latitude: 37.7908, longitude: -122.3950) // 110 Main St, SF
    static let walnutCreekBART = Coordinate(latitude: 37.9056, longitude: -122.0672)
}
