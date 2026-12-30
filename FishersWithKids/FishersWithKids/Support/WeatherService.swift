import FWKKit
import Foundation

/// Today's weather and the days ahead.
struct Forecast: Equatable {
    struct Daily: Equatable {
        let high: Int
        let rainChance: Int
    }

    let current: Weather
    /// Keyed by "2026-06-13".
    let days: [String: Daily]

    /// "High 84°, 20% chance of rain", or nil past the end of the forecast.
    func line(for day: Day) -> String? {
        days[day.description].map { "High \($0.high)°, \($0.rainChance)% chance of rain" }
    }
}

/// Open-Meteo, the same service the website uses: no key and no account. The
/// spot is rounded to one decimal place, about the size of a town.
enum WeatherService {
    private struct Reply: Decodable {
        struct Current: Decodable {
            let temperature_2m: Double
            let precipitation: Double
        }
        struct Daily: Decodable {
            let time: [String]
            let temperature_2m_max: [Double?]
            let precipitation_probability_max: [Int?]
        }
        let current: Current
        let daily: Daily
    }

    static func forecast(near point: GeoPoint) async -> Forecast? {
        let text = String(format: "https://api.open-meteo.com/v1/forecast?latitude=%.1f&longitude=%.1f", point.lat, point.lon)
            + "&current=temperature_2m,precipitation&daily=temperature_2m_max,precipitation_probability_max"
            + "&temperature_unit=fahrenheit&timezone=America%2FIndiana%2FIndianapolis&forecast_days=16"
        guard let url = URL(string: text),
              let (data, _) = try? await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 10)),
              let reply = try? JSONDecoder().decode(Reply.self, from: data) else { return nil }
        var days: [String: Forecast.Daily] = [:]
        for (index, day) in reply.daily.time.enumerated()
        where index < reply.daily.temperature_2m_max.count && index < reply.daily.precipitation_probability_max.count {
            guard let high = reply.daily.temperature_2m_max[index] else { continue }
            days[day] = Forecast.Daily(high: Int(high.rounded()), rainChance: reply.daily.precipitation_probability_max[index] ?? 0)
        }
        return Forecast(current: Weather(temperature: reply.current.temperature_2m, wet: reply.current.precipitation > 0), days: days)
    }
}
