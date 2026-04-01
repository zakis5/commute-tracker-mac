import Foundation

struct ArrivalWeather {
    let temperatureF: Int
    let iconName: String
    let description: String
}

struct WeatherService {
    func fetchHourlyForecast(at coordinate: Coordinate) async throws -> [Date: (tempF: Double, weatherCode: Int)] {
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(coordinate.latitude)),
            URLQueryItem(name: "longitude", value: String(coordinate.longitude)),
            URLQueryItem(name: "hourly", value: "temperature_2m,weather_code"),
            URLQueryItem(name: "temperature_unit", value: "fahrenheit"),
            URLQueryItem(name: "timezone", value: "America/Los_Angeles"),
            URLQueryItem(name: "forecast_days", value: "1"),
        ]

        let (data, response) = try await URLSession.shared.data(from: components.url!)

        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw WeatherError.apiFailed
        }

        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let hourly = json?["hourly"] as? [String: Any],
              let times = hourly["time"] as? [String],
              let temps = hourly["temperature_2m"] as? [Double],
              let codes = hourly["weather_code"] as? [Int] else {
            throw WeatherError.parseFailed
        }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
        formatter.timeZone = TimeZone(identifier: "America/Los_Angeles")

        var forecast: [Date: (tempF: Double, weatherCode: Int)] = [:]
        for i in 0..<min(times.count, temps.count, codes.count) {
            if let date = formatter.date(from: times[i]) {
                forecast[date] = (tempF: temps[i], weatherCode: codes[i])
            }
        }

        return forecast
    }

    func arrivalWeather(forecast: [Date: (tempF: Double, weatherCode: Int)], arrivalDate: Date) -> ArrivalWeather? {
        guard !forecast.isEmpty else { return nil }

        let closest = forecast.min(by: { abs($0.key.timeIntervalSince(arrivalDate)) < abs($1.key.timeIntervalSince(arrivalDate)) })
        guard let entry = closest else { return nil }

        let icon = sfSymbol(for: entry.value.weatherCode)
        let desc = weatherDescription(for: entry.value.weatherCode)

        return ArrivalWeather(
            temperatureF: Int(entry.value.tempF.rounded()),
            iconName: icon,
            description: desc
        )
    }

    private func sfSymbol(for code: Int) -> String {
        switch code {
        case 0:
            return "sun.max.fill"
        case 1:
            return "cloud.sun.fill"
        case 2...3:
            return "cloud.fill"
        case 45...48:
            return "cloud.fog.fill"
        case 51...55:
            return "cloud.drizzle.fill"
        case 56...67:
            return "cloud.rain.fill"
        case 71...77:
            return "cloud.snow.fill"
        case 80...82:
            return "cloud.heavyrain.fill"
        case 95...99:
            return "cloud.bolt.rain.fill"
        default:
            return "cloud.fill"
        }
    }

    private func weatherDescription(for code: Int) -> String {
        switch code {
        case 0: return "Clear"
        case 1: return "Mostly clear"
        case 2: return "Partly cloudy"
        case 3: return "Cloudy"
        case 45...48: return "Foggy"
        case 51...55: return "Drizzle"
        case 56...67: return "Rain"
        case 71...77: return "Snow"
        case 80...82: return "Showers"
        case 95...99: return "Thunderstorm"
        default: return "Cloudy"
        }
    }
}

enum WeatherError: LocalizedError {
    case apiFailed
    case parseFailed

    var errorDescription: String? {
        switch self {
        case .apiFailed: return "Weather API request failed"
        case .parseFailed: return "Failed to parse weather data"
        }
    }
}
