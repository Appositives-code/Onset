import CoreLocation
import SwiftUI

/// The forecast for one place you choose. Off until turned on, and the place is typed in, so Onset never asks where you are.
final class Weather: ObservableObject {
    static let shared = Weather()
    struct Place: Codable, Equatable, Identifiable { var name: String, region: String, lat: Double, lon: Double; var id: String { "\(lat),\(lon)" } }
    struct Hour: Equatable, Identifiable { let at: Date, celsius: Double, code: Int, day: Bool; var id: Date { at } }
    struct Day: Equatable, Identifiable { let at: Date, code: Int, high: Double, low: Double; var id: Date { at } }
    struct Report: Equatable { var celsius: Double, code: Int, day: Bool, high: Double, low: Double, rise: Date, set: Date, hours: [Hour]
        /// What it feels like, how strong the sun is, the chance of rain in percent, and wind in kilometers an hour.
        var feels: Double?, uv: Double?, rain: Int?, wind: Double?, days: [Day] = [] }

    @Published private(set) var report: Report?
    @Published private(set) var problem: String?
    @Published private(set) var found: [Place] = []
    /// Follow where the Mac is, instead of a town typed in.
    @Published var here: Bool { didSet { guard here != oldValue, !posing else { return }; store.set(here, forKey: "weather.here"); if here { locate() } } }
    /// The fuller view: sun strength, rain, wind and the days ahead.
    @Published var detail: Bool { didSet { if !posing { store.set(detail, forKey: "weather.detail") } } }
    /// To within a street rather than a few miles.
    @Published var precise: Bool { didSet { guard precise != oldValue, !posing else { return }; store.set(precise, forKey: "weather.precise"); if here { locate() } } }
    @Published var place: Place? { didSet { guard place != oldValue, !posing else { return }; store.set(place.flatMap { try? JSONEncoder().encode($0) }, forKey: "weather.place"); report = nil; load() } }
    private let store = UserDefaults.standard
    private var timer: Timer?, asked = 0, posing = false

    private init() { detail = store.bool(forKey: "weather.detail"); here = store.bool(forKey: "weather.here"); precise = store.bool(forKey: "weather.precise"); place = store.data(forKey: "weather.place").flatMap { try? JSONDecoder().decode(Place.self, from: $0) } }
    func start() { guard timer == nil else { return }; timer = Timer.scheduledTimer(withTimeInterval: 1200, repeats: true) { [weak self] _ in self?.load() }; timer?.tolerance = 120; if here { locate() }; load() }
    /// Names the spot with Apple's own maps, and keeps only a rounded position unless told otherwise.
    func locate() {
        guard !posing, timer != nil else { return }
        Locator.shared.find(precise: precise) { [weak self] l in
            guard let self, self.here else { return }; let k = self.precise ? 1000.0 : 10.0, lat = (l.coordinate.latitude * k).rounded() / k, lon = (l.coordinate.longitude * k).rounded() / k
            CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: lat, longitude: lon)) { m, _ in DispatchQueue.main.async { guard self.here else { return }; self.place = Place(name: m?.first?.locality ?? "Here", region: m?.first?.administrativeArea ?? "", lat: lat, lon: lon) } }
        }
    }
    func stop() { timer?.invalidate(); timer = nil; report = nil; found = []; problem = nil }

    /// Shows made-up weather for pictures, without saving the town.
    func preview(_ p: Place?, _ r: Report?, detail d: Bool = false) { posing = true; detail = d; place = p; report = r; posing = false }
    static func temp(_ c: Double) -> String { Prefs.shared.temp(c, digits: 0) }

    func search(_ text: String) {
        asked += 1; let mine = asked, t = text.trimmingCharacters(in: .whitespaces)
        guard t.count > 1, var c = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search") else { found = []; return }
        c.queryItems = [.init(name: "name", value: t), .init(name: "count", value: "5")]
        fetch(c.url) { [weak self] o in
            guard let self, mine == self.asked else { return }
            self.found = Self.places(o)
        }
    }
    func load() {
        guard timer != nil, let p = place, var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast") else { return }
        c.queryItems = [.init(name: "latitude", value: String(format: "%.2f", p.lat)), .init(name: "longitude", value: String(format: "%.2f", p.lon)), .init(name: "current", value: "temperature_2m,weather_code,is_day,apparent_temperature,wind_speed_10m,uv_index"),
                        .init(name: "hourly", value: "temperature_2m,weather_code,is_day"), .init(name: "daily", value: "temperature_2m_max,temperature_2m_min,sunrise,sunset,weather_code,precipitation_probability_max"),
                        .init(name: "timeformat", value: "unixtime"), .init(name: "timezone", value: "auto"), .init(name: "forecast_days", value: "6")]
        fetch(c.url) { [weak self] o in
            guard let self, self.place == p else { return }
            if let r = Self.read(o, now: Date()) { self.problem = nil; withAnimation(Theme.spring) { self.report = r } }
            else if self.report == nil { self.problem = "The forecast isn't available right now." }
        }
    }
    private func fetch(_ u: URL?, _ done: @escaping ([String: Any]) -> Void) {
        guard let u else { return }
        var r = URLRequest(url: u, timeoutInterval: 12); r.setValue("Onset (Mac app)", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: r) { d, _, _ in
            let o = d.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
            DispatchQueue.main.async { done(o) }
        }.resume()
    }

    // MARK: Reading the answers

    static func places(_ o: [String: Any]) -> [Place] {
        (o["results"] as? [[String: Any]] ?? []).compactMap { r in
            guard let n = r["name"] as? String, let a = r["latitude"] as? Double, let b = r["longitude"] as? Double else { return nil }
            return Place(name: n, region: [r["admin1"] as? String, r["country"] as? String].compactMap { $0 }.joined(separator: ", "), lat: a, lon: b)
        }
    }
    static func read(_ o: [String: Any], now: Date) -> Report? {
        func dates(_ v: Any?) -> [Date] { (v as? [NSNumber] ?? []).map { Date(timeIntervalSince1970: $0.doubleValue) } }
        func numbers(_ v: Any?) -> [Double] { (v as? [NSNumber] ?? []).map(\.doubleValue) }
        guard let c = o["current"] as? [String: Any], let t = (c["temperature_2m"] as? NSNumber)?.doubleValue, let h = o["hourly"] as? [String: Any], let d = o["daily"] as? [String: Any],
              let hi = numbers(d["temperature_2m_max"]).first, let lo = numbers(d["temperature_2m_min"]).first, let up = dates(d["sunrise"]).first, let down = dates(d["sunset"]).first else { return nil }
        let at = dates(h["time"]), temps = numbers(h["temperature_2m"]), codes = numbers(h["weather_code"]), light = numbers(h["is_day"]), n = [at.count, temps.count, codes.count, light.count].min() ?? 0
        let hours = (0..<n).map { Hour(at: at[$0], celsius: temps[$0], code: Int(codes[$0]), day: light[$0] == 1) }.filter { $0.at > now }.prefix(8)
        func more(_ k: String) -> Double? { (c[k] as? NSNumber)?.doubleValue }
        let on = dates(d["time"]), his = numbers(d["temperature_2m_max"]), los = numbers(d["temperature_2m_min"]), kinds = numbers(d["weather_code"]), days = (0..<([on.count, his.count, los.count, kinds.count].min() ?? 0)).map { Day(at: on[$0], code: Int(kinds[$0]), high: his[$0], low: los[$0]) }
        return Report(celsius: t, code: (c["weather_code"] as? NSNumber)?.intValue ?? 0, day: (c["is_day"] as? NSNumber)?.intValue != 0, high: hi, low: lo, rise: up, set: down, hours: Array(hours),
                      feels: more("apparent_temperature"), uv: more("uv_index"), rain: numbers(d["precipitation_probability_max"]).first.map { Int($0) }, wind: more("wind_speed_10m"), days: days)
    }
    /// How strong the sun is, in the World Health Organization's words.
    static func sun(_ uv: Double) -> String { switch uv.rounded() { case ..<3: return "UV low"; case ..<6: return "UV moderate"; case ..<8: return "UV high"; case ..<11: return "UV very high"; default: return "UV extreme" } }
    static func speed(_ kmh: Double, _ system: Locale.MeasurementSystem = Locale.current.measurementSystem) -> String { system == .metric ? "\(Int(kmh.rounded())) km/h" : "\(Int((kmh / 1.609).rounded())) mph" }
    /// World Meteorological Organization weather codes.
    static func words(_ code: Int) -> String {
        switch code { case 0: return "Clear"; case 1, 2: return "Some cloud"; case 3: return "Overcast"; case 45, 48: return "Fog"; case 51...57: return "Drizzle"; case 61...67, 80...82: return "Rain"; case 71...77, 85, 86: return "Snow"; case 95...99: return "Storms"; default: return "Mixed" }
    }
    static func symbol(_ code: Int, day: Bool) -> String {
        switch code {
        case 0: return day ? "sun.max.fill" : "moon.stars.fill"; case 1, 2: return day ? "cloud.sun.fill" : "cloud.moon.fill"; case 3: return "cloud.fill"; case 45, 48: return "cloud.fog.fill"
        case 51...57: return "cloud.drizzle.fill"; case 61...67, 80...82: return "cloud.rain.fill"; case 71...77, 85, 86: return "cloud.snow.fill"; case 95...99: return "cloud.bolt.rain.fill"; default: return "cloud.fill" }
    }
    /// How far the sun is along its path, from 0 at sunrise to 1 at sunset. Nothing at night.
    static func along(_ r: Report, _ now: Date) -> Double? {
        let whole = r.set.timeIntervalSince(r.rise); guard whole > 0 else { return nil }
        let k = now.timeIntervalSince(r.rise) / whole; return (0...1).contains(k) ? k : nil
    }
}

/// Sunrise to sunset, with the sun where it is now.
struct SunPath: View {
    let report: Weather.Report
    var body: some View {
        VStack(spacing: 3) {
            TimelineView(.everyMinute) { t in SunArc(along: Weather.along(report, t.date)) }
            HStack { Text(report.rise, style: .time); Spacer(); Text(report.set, style: .time) }.font(.system(size: 10)).foregroundStyle(Theme.dim).monospacedDigit()
        }.accessibilityElement(children: .ignore).accessibilityLabel("Sunrise \(report.rise.formatted(date: .omitted, time: .shortened)), sunset \(report.set.formatted(date: .omitted, time: .shortened))")
    }
}


/// Finds a town by name, for the Features page.
struct WeatherOptions: View {
    @ObservedObject var w = Weather.shared
    @State private var text = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $w.detail) { label("Detailed view", "UV, rain, wind and the days ahead instead of the sun's path. Click the forecast in the island to switch.") }.toggleStyle(Trailing())
            Toggle(isOn: Binding(get: { w.here }, set: { v in w.here = v; if v, Permit.location.state != .on { Permit.location.ask() } })) { label("Use where this Mac is", "macOS asks first. Only a rough position is used.") }.toggleStyle(Trailing())
            if w.here { Toggle(isOn: $w.precise) { label("Precise position", "Better in the hills or by the sea. Off, it is rounded to about ten kilometers.") }.toggleStyle(Trailing()) }
            HStack { Text(w.place.map { "Showing \($0.name)" } ?? "No town chosen").font(.system(size: 13)); Spacer(); TextField("Find a town", text: $text).textFieldStyle(.roundedBorder).frame(width: 200).onSubmit { w.search(text) }; Button("Search") { w.here = false; w.search(text) }.controlSize(.small) }
            ForEach(w.found) { p in Button { w.here = false; w.place = p; w.search(""); text = "" } label: { HStack { Text(p.name); Text(p.region).foregroundStyle(.secondary); Spacer() }.font(.system(size: 12.5)).contentShape(Rectangle()) }.buttonStyle(.plain) }
            Text("Forecasts come from Open-Meteo, which is sent the town's rough position and nothing about you.").font(.system(size: 11.5)).foregroundStyle(.secondary)
        }
    }
}
