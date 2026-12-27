import Foundation
#if canImport(FoundationXML)
    import FoundationXML
#endif

// Validate the actual, checked-in Xcode project without an SDK or a generator.
typealias Properties = [String: Any]
let manager = FileManager.default
let project = "Dapple.xcodeproj"

func check(_ condition: Bool, _ message: String) {
    if !condition {
        FileHandle.standardError.write(Data(("Project check failed. " + message + "\n").utf8))
        exit(1)
    }
}

func plist(_ path: String) throws -> Properties {
    let data = try Data(contentsOf: URL(fileURLWithPath: path))
    return try PropertyListSerialization.propertyList(from: data, format: nil) as! Properties
}

let document = try plist(project + "/project.pbxproj")
let graph = document["objects"] as! [String: Properties]
let root = graph[document["rootObject"] as! String]!
var paths: [String: String] = [:]
func collect(_ id: String, _ path: String) {
    let object = graph[id]!
    guard object["sourceTree"] as? String != "BUILT_PRODUCTS_DIR" else { return }
    let name = object["path"] as? String ?? ""
    let current = [path, name].filter { !$0.isEmpty }.joined(separator: "/")
    check(!current.hasPrefix("/") && !current.contains(".."), "Non-local reference \(current)")
    if let children = object["children"] as? [String] {
        for child in children { collect(child, current) }
    } else {
        check(manager.fileExists(atPath: current), "Missing source \(current)")
        paths[id] = current
    }
}
collect(root["mainGroup"] as! String, "")

func sources(_ directories: [String]) -> Set<String> {
    var result = Set<String>()
    for directory in directories {
        for case let path as String in manager.enumerator(atPath: directory)! {
            if ["swift", "metal", "c"].contains((path as NSString).pathExtension) {
                result.insert(directory + "/" + path)
            }
        }
    }
    return result
}

let inventory = [
    "Dapple": sources(["App", "Sources"]),
    "DappleTests": sources(["Tests", "NativeTests"]),
    "DappleUITests": sources(["UITests"]),
]
let artwork = try manager.contentsOfDirectory(atPath: "App/Resources")
var resources: Set<String> = ["App/Assets.xcassets"]
for (kind, count) in [("jpg", 9), ("regions", 16), ("png", 14)] {
    let assets = artwork.filter { $0.hasSuffix("." + kind) }
    check(assets.count == count, "Expected \(count) \(kind) resources")
    for file in assets { resources.insert("App/Resources/" + file) }
}
let metadata = try Data(contentsOf: URL(fileURLWithPath: "Scripts/artwork.json"))
let pages = try JSONSerialization.jsonObject(with: metadata) as! [Properties]
let layered = Set(
    pages.compactMap { page -> String? in
        guard let paths = page["layers"] as? [String], !paths.isEmpty else { return nil }
        return page["id"] as? String
    })
for file in artwork where file.hasSuffix(".regions") {
    let name = (file as NSString).deletingPathExtension
    check(artwork.contains(name + ".json") || layered.contains(name), "Missing source guide for \(name)")
    check(
        artwork.contains(name + ".jpg") != artwork.contains(name + ".png"),
        "Expected one print image for \(name)")
}
let targetIDs = root["targets"] as! [String]
check(targetIDs.count == inventory.count, "Expected one app, a unit target and a UI target")
func configurations(_ owner: Properties) -> [Properties] {
    let list = graph[owner["buildConfigurationList"] as! String]!
    return (list["buildConfigurations"] as! [String]).compactMap { graph[$0] }
}
let debug = configurations(root).first { $0["name"] as? String == "Debug" }
let flags = (debug?["buildSettings"] as? Properties)?["SWIFT_ACTIVE_COMPILATION_CONDITIONS"] as? String
check(flags?.split(separator: " ").contains("DEBUG") == true, "Debug must isolate UI test books")
var targetByName: [String: String] = [:]
for id in targetIDs {
    let target = graph[id]!
    let name = target["name"] as! String
    targetByName[name] = id
    let configs = configurations(target)
    check(
        Set(configs.compactMap { $0["name"] as? String }) == ["Debug", "Release"],
        "Missing configuration in \(name)")
    for config in configs {
        let options = config["buildSettings"] as! Properties
        if name == "DappleTests" {
            check(
                options["TEST_HOST"] as? String == "$(BUILT_PRODUCTS_DIR)/Dapple.app/Dapple", "Unexpected test host"
            )
            check(options["BUNDLE_LOADER"] as? String == "$(TEST_HOST)", "Unexpected test loader")
        } else if name == "DappleUITests" {
            check(options["TEST_TARGET_NAME"] as? String == "Dapple", "Unexpected UI test host")
        } else if config["name"] as? String == "Debug",
            let conditions = options["SWIFT_ACTIVE_COMPILATION_CONDITIONS"] as? String
        {
            let tokens = conditions.split(separator: " ")
            check(tokens.contains("DEBUG") || tokens.contains("$(inherited)"), "Target overrides Debug isolation")
        }
    }
    var code: [String] = [], bundled: [String] = []
    for phaseID in target["buildPhases"] as! [String] {
        let phase = graph[phaseID]!
        let files = (phase["files"] as! [String]).map { paths[graph[$0]!["fileRef"] as! String]! }
        switch phase["isa"] as! String {
        case "PBXSourcesBuildPhase": code = files
        case "PBXResourcesBuildPhase": bundled = files
        case "PBXFrameworksBuildPhase": check(files.isEmpty, "Unexpected library in \(name)")
        default: check(false, "Unexpected build phase in \(name)")
        }
    }
    let expected = inventory[name] ?? []
    check(
        !expected.isEmpty && Set(code) == expected && code.count == expected.count, "Source membership in \(name)")
    check(Set(bundled) == (name == "Dapple" ? resources : []), "Resource membership in \(name)")
    print("\(name) · \(code.count) source files · \(bundled.count) resource references")
}
for object in graph.values {
    if let options = object["buildSettings"] as? Properties {
        check(options["DEVELOPMENT_TEAM"] == nil, "A signing team was set")
        if let device = options["TARGETED_DEVICE_FAMILY"] as? String {
            check(device == "1,2", "Expected iPhone and iPad")
            check(options["SUPPORTED_PLATFORMS"] as? String == "iphoneos iphonesimulator", "Unexpected platform")
            let lookup = options["SWIFT_INCLUDE_PATHS"] as? [String] ?? []
            check(lookup.contains("$(SRCROOT)/Sources/CPigment/include"), "Missing native paint module")
        }
    }
}

let info = try plist("App/Info.plist")
check(info["CFBundleDisplayName"] as? String == "Gleam", "Expected Gleam as the Home Screen name")
for folder in ["AppIcon.appiconset", "GleamMark.imageset"] {
    let set = URL(fileURLWithPath: "App/Assets.xcassets").appendingPathComponent(folder)
    let data = try Data(contentsOf: set.appendingPathComponent("Contents.json"))
    let catalog = try JSONSerialization.jsonObject(with: data) as! Properties
    let files = (catalog["images"] as? [Properties] ?? []).compactMap { $0["filename"] as? String }
    check(
        files.count == 1 && files.allSatisfy { manager.fileExists(atPath: set.appendingPathComponent($0).path) },
        "Missing artwork in \(folder)")
}
check((info["UISupportedInterfaceOrientations~ipad"] as? [String])?.count == 4, "iPad rotation")
check((info["UISupportedInterfaceOrientations"] as? [String])?.count == 3, "iPhone rotation")
let scheme = try XMLDocument(contentsOf: URL(fileURLWithPath: project + "/xcshareddata/xcschemes/Dapple.xcscheme"))
let tests = try scheme.nodes(
    forXPath:
        "/Scheme/TestAction[@buildConfiguration='Debug']/Testables/TestableReference[@skipped='NO']/BuildableReference/@BlueprintIdentifier"
)
let expectedTests = Set(["DappleTests", "DappleUITests"].compactMap { targetByName[$0] })
check(
    expectedTests.count == 2 && tests.count == 2 && Set(tests.compactMap { $0.stringValue }) == expectedTests,
    "Both distinct suites must run in Debug")
let build = try scheme.nodes(
    forXPath:
        "/Scheme/BuildAction/BuildActionEntries/BuildActionEntry[@buildForTesting='YES']/BuildableReference/@BlueprintIdentifier"
)
check(Set(build.compactMap { $0.stringValue }) == Set(targetIDs), "App and both test suites must build for testing")
let runs = try scheme.nodes(
    forXPath: "/Scheme/LaunchAction/BuildableProductRunnable/BuildableReference[@BlueprintName='Dapple']")
check(runs.count == 1, "Dapple must be runnable")
let profile = try scheme.nodes(forXPath: "/Scheme/ProfileAction[@buildConfiguration='Release']")
check(profile.count == 1, "Profile should use Release")
for node in try scheme.nodes(forXPath: "//BuildableReference/@BlueprintIdentifier") {
    check(targetIDs.contains(node.stringValue ?? ""), "Unknown target in shared scheme")
}
print("Shared run, test and profile actions verified")
