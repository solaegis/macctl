import Foundation
import Testing
@testable import MacCtlCore

struct ConfigTests {
    func makeStore(environment: [String: String] = [:]) throws -> ConfigStore {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("macctl-test-\(UUID().uuidString)")
        return ConfigStore(directory: dir, environment: environment)
    }

    @Test func defaultConfigurationIsImplicit() throws {
        let store = try makeStore()
        #expect(store.activeName() == "default")
        #expect(store.list() == ["default"])
        #expect(try store.properties(of: "default").isEmpty)
    }

    @Test func setGetUnsetRoundTrip() throws {
        let store = try makeStore()
        let format = try Properties.lookup("format")
        #expect(format.path == "core/format")
        try store.set(format, "json", in: "default")
        try store.set(try Properties.lookup("network/default_service"), "Wi-Fi", in: "default")
        #expect(store.resolve(format, configuration: "default") == "json")
        let text = try String(contentsOf: store.directory.appendingPathComponent("configurations/config_default"), encoding: .utf8)
        #expect(text == "[core]\nformat = json\n\n[network]\ndefault_service = Wi-Fi\n\n")
        try store.unset(format, in: "default")
        #expect(store.resolve(format, configuration: "default") == nil)
    }

    @Test func validatesValuesAndNames() throws {
        let store = try makeStore()
        #expect(throws: MacCtlError.self) { try store.set(try Properties.lookup("core/format"), "xml", in: "default") }
        #expect(throws: MacCtlError.self) { try Properties.lookup("core/nope") }
        #expect(throws: MacCtlError.self) { try store.create("Bad_Name") }
    }

    @Test func configurationsLifecycle() throws {
        let store = try makeStore()
        try store.create("work")
        try store.activate("work")
        #expect(store.activeName() == "work")
        #expect(store.list() == ["default", "work"])
        #expect(throws: MacCtlError.self) { try store.delete("work") }
        try store.activate("default")
        try store.delete("work")
        #expect(store.list() == ["default"])
        #expect(throws: MacCtlError.self) { try store.activate("missing") }
    }

    @Test func environmentOverrides() throws {
        let store = try makeStore(environment: ["MACCTL_CORE_FORMAT": "yaml", "MACCTL_ACTIVE_CONFIG": "ci"])
        try store.set(try Properties.lookup("format"), "json", in: "default")
        #expect(store.resolve(try Properties.lookup("format"), configuration: "default") == "yaml")
        #expect(store.activeName() == "ci")
        #expect(store.activeName(override: "flag") == "flag")
    }
}
