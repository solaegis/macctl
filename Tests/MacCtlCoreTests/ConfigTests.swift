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

struct FocusShortcutStoreTests {
    @Test func setListUnsetRoundTrip() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("macctl-focus-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = FocusShortcutStore(directory: dir)
        let work = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
        let clear = "11111111-2222-3333-4444-555555555555"
        try store.set("com.apple.focus.work", uuid: work)
        try store.set(FocusShortcutStore.clearKey, uuid: clear)
        let records = try store.list()
        #expect(records.count == 2)
        #expect(records[0]["mode_identifier"] == "clear")
        #expect(try store.uuid(for: "com.apple.focus.work") == work)
        #expect(try store.uuid(for: "clear") == clear)
        try store.unset("com.apple.focus.work")
        #expect(throws: MacCtlError.self) { try store.uuid(for: "com.apple.focus.work") }
    }

    @Test func rejectsInvalidUUID() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("macctl-focus-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = FocusShortcutStore(directory: dir)
        #expect(throws: MacCtlError.self) {
            try store.set("com.apple.focus.work", uuid: "not-a-uuid")
        }
    }
}

struct FocusStackStoreTests {
    @Test func pushPopOrder() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("macctl-stack-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = FocusStackStore(directory: dir)
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        let t1 = Date(timeIntervalSince1970: 1_700_000_100)
        try store.push(modeIdentifier: nil, at: t0)
        try store.push(modeIdentifier: "com.apple.focus.work", at: t1)
        let listed = try store.list()
        #expect(listed.count == 2)
        #expect(listed[0]["mode_identifier"] == .null)
        #expect(listed[1]["mode_identifier"] == "com.apple.focus.work")
        #expect(try store.pop() == "com.apple.focus.work")
        #expect(try store.pop() == nil)
        #expect(throws: MacCtlError.notFound(kind: "focus stack entry", name: "top")) {
            try store.pop()
        }
    }
}
