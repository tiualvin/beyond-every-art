import Foundation

// Consume only simctl's local iOS Simulator inventory. Prefer a compact phone
// and an 11-inch tablet. Never select physical devices or provision a team.
struct Inventory: Decodable {
    struct Device: Decodable {
        let name: String
        let udid: String
        let isAvailable: Bool
        let deviceTypeIdentifier: String?
    }
    let devices: [String: [Device]]
}

struct Candidate {
    let kind: String
    let score: Int
    let version: String
    let device: Inventory.Device
}

let raw = FileHandle.standardInput.readDataToEndOfFile()
let list = try JSONDecoder().decode(Inventory.self, from: raw)
var options: [Candidate] = []
for (runtime, devices) in list.devices {
    guard let os = runtime.split(separator: ".").last, os.hasPrefix("iOS-"),
        let first = os.dropFirst(4).split(separator: "-").first, let major = Int(first), major >= 17
    else { continue }
    for item in devices where item.isAvailable && UUID(uuidString: item.udid) != nil {
        let model = (item.deviceTypeIdentifier ?? item.name).lowercased()
        let kind: String, score: Int
        if model.contains("iphone") {
            // Exercise the standalone bar and the older floating dock when
            // both generations of iPhone runtime are installed.
            kind = major >= 26 ? "phone" : "legacy-phone"
            if model.contains("16e") {
                score = -1
            } else if model.contains("se-") || model.contains("se (") {
                score = 0
            } else if model.contains("mini") {
                score = 1
            } else if model.contains("max") || model.contains("plus") {
                score = 3
            } else {
                score = 2
            }
        } else if model.contains("ipad") {
            kind = "pad"
            score = model.contains("11-inch") ? 0 : (model.contains("mini") ? 2 : 1)
        } else {
            continue
        }
        options.append(Candidate(kind: kind, score: score, version: String(os), device: item))
    }
}
for kind in ["phone", "pad", "legacy-phone"] {
    let best = options.filter { $0.kind == kind }.sorted {
        if $0.score != $1.score { return $0.score < $1.score }
        if $0.version != $1.version {
            return $0.version.compare($1.version, options: .numeric) == .orderedDescending
        }
        return $0.device.name < $1.device.name
    }.first
    if let best {
        let name = best.device.name.components(separatedBy: .newlines).joined(separator: " ")
        print([kind, best.device.udid, best.version, name].joined(separator: "\t"))
    }
}
