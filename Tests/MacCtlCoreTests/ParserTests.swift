import Foundation
import Testing
@testable import MacCtlCore

/// Parser tests run against output captured from real tools (serial numbers,
/// UUIDs, and addresses replaced with placeholders).
struct SystemParserTests {
    @Test func swVers() {
        let record = SystemProvider.parseSwVers("ProductName:\t\tmacOS\nProductVersion:\t\t27.2.1\nBuildVersion:\t\t26B131\n")
        #expect(record.keys == ["product_name", "product_version", "build_version"])
        #expect(record["product_version"] == "27.2.1")
    }

    @Test func kernel() {
        let text = """
        kern.ostype: Darwin
        kern.osrelease: 27.2.0
        hw.ncpu: 24
        hw.memsize: 206158430208
        kern.boottime: { sec = 1795543711, usec = 864593 } Tue Nov 24 10:08:31 2026
        """
        let now = Date(timeIntervalSince1970: 1_795_543_711 + 3600)
        let record = SystemProvider.parseKernel(text, now: now)
        #expect(record["cpu_count"] == 24)
        #expect(record["memory_bytes"] == 206_158_430_208)
        #expect(record["uptime_seconds"] == 3600)
        #expect(record["boot_time"] == "2026-11-24T18:08:31Z")
    }

    @Test func hardwareOrdersKnownKeysFirst() throws {
        let object: [String: Any] = ["SPHardwareDataType": [[
            "_name": "hardware_overview", "zz_extra": "x", "chip_type": "Apple M2 Ultra",
            "machine_name": "Mac Studio", "platform_UUID": "UUID",
        ]]]
        let record = try SystemProvider.parseHardware(object)
        #expect(record.keys == ["machine_name", "chip_type", "platform_uuid", "zz_extra"])
    }

    @Test func batteryOnLaptop() {
        let text = """
        Now drawing from 'Battery Power'
         -InternalBattery-0 (id=4653155)\t87%; discharging; 5:12 remaining present: true
        """
        let record = SystemProvider.parseBattery(text)
        #expect(record["power_source"] == "Battery Power")
        #expect(record["battery_present"] == true)
        #expect(record["percent"] == 87)
        #expect(record["state"] == "discharging")
        #expect(record["time_remaining"] == "5:12")
    }

    @Test func batteryOnDesktop() {
        let record = SystemProvider.parseBattery("Now drawing from 'AC Power'\n")
        #expect(record["power_source"] == "AC Power")
        #expect(record["battery_present"] == false)
    }
}

struct PowerParserTests {
    @Test func settingsWithSpacesAndNotes() {
        let text = """
        System-wide power settings:
        Currently in use:
         standby              0
         Sleep On Power Button 1
         sleep                1 (sleep prevented by powerd, caffeinate)
         hibernatefile        /var/vm/sleepimage
         displaysleep         60
        """
        let record = PowerProvider.parseSettings(text)
        #expect(record["sleep_on_power_button"] == 1)
        #expect(record["sleep"] == 1)
        #expect(record["hibernatefile"] == "/var/vm/sleepimage")
        #expect(record.value(at: "notes.sleep") == "sleep prevented by powerd, caffeinate")
    }

    @Test func schedule() {
        let text = """
        Repeating power events:
          wakepoweron at 8:00AM weekdays only
        Scheduled power events:
         [0]  wake at 11/25/2026 19:01:04 by 'com.apple.alarm.one'
         [1]  wake at 11/25/2026 23:00:00 by 'com.apple.alarm.two' User visible: true
        """
        let records = PowerProvider.parseSchedule(text)
        #expect(records.count == 3)
        #expect(records[0]["kind"] == "repeating")
        #expect(records[0]["days"] == "weekdays only")
        #expect(records[1]["time"] == "2026-11-25T19:01:04")
        #expect(records[2]["user_visible"] == true)
        #expect(records[2]["owner"] == "com.apple.alarm.two")
    }

    @Test func assertions() {
        let text = """
        Assertion status system-wide:
           PreventSystemSleep             1
        Listed by owning process:
           pid 364(powerd): [0x0001e13b00019414] 00:49:03 PreventUserIdleSystemSleep named: "Powerd - Prevent sleep while display is on"
           pid 14969(caffeinate): [0x0001e14f0001945c] 00:48:43 PreventSystemSleep named: "caffeinate command-line tool"
        \tDetails: caffeinate asserting forever
        \tLocalized=THE CAFFEINATE TOOL IS PREVENTING SLEEP.
        Kernel Assertions: 0x104=USB,MAGICWAKE
           id=629  level=255 0x4=USB creat= description=x owner=y
        """
        let records = PowerProvider.parseAssertions(text)
        #expect(records.count == 2)
        #expect(records[0]["process"] == "powerd")
        #expect(records[0]["details"] == [])
        #expect(records[1]["pid"] == 14969)
        #expect(records[1]["type"] == "PreventSystemSleep")
        #expect(records[1]["details"] == ["Details: caffeinate asserting forever", "Localized=THE CAFFEINATE TOOL IS PREVENTING SLEEP."])
    }
}

struct NetworkParserTests {
    @Test func serviceOrder() {
        let text = """
        An asterisk (*) denotes that a network service is disabled.
        (1) Wi-Fi
        (Hardware Port: Wi-Fi, Device: en1)

        (*) Old VPN
        (Hardware Port: L2TP, Device: )

        (2) Tailscale
        (Hardware Port: io.tailscale.ipn.macos, Device: )
        """
        let records = NetworkProvider.parseServiceOrder(text)
        #expect(records.count == 3)
        #expect(records[0]["device"] == "en1")
        #expect(records[1]["enabled"] == false)
        #expect(records[1]["order"] == .null)
        #expect(records[2]["device"] == .null)
    }

    @Test func serviceInfo() {
        let text = """
        Manual Configuration
        IP address: 192.0.2.10
        Subnet mask: 255.255.255.0
        Router: 192.0.2.1
        IPv6: Automatic
        IPv6 IP address: none
        IPv6 Router: none
        Wi-Fi ID: 00:00:5e:00:53:01
        """
        let record = NetworkProvider.parseServiceInfo(text, name: "Wi-Fi")
        #expect(record["ipv4_mode"] == "manual")
        #expect(record["ipv4_address"] == "192.0.2.10")
        #expect(record["ipv6_mode"] == "automatic")
        #expect(record["ipv6_address"] == .null)
        #expect(record["hardware_address"] == "00:00:5e:00:53:01")
    }

    @Test func addressList() {
        #expect(NetworkProvider.parseAddressList("192.0.2.53\n192.0.2.54\n") == ["192.0.2.53", "192.0.2.54"])
        #expect(NetworkProvider.parseAddressList("There aren't any DNS Servers set on Wi-Fi.\n") == [])
    }

    @Test func resolvers() {
        let text = """
        DNS configuration

        resolver #1
          search domain[0] : home.example
          nameserver[0] : 192.0.2.53
          nameserver[1] : 192.0.2.54
          flags    : Request A records
          reach    : 0x00020002 (Reachable,Directly Reachable Address)

        resolver #2
          domain   : local
          options  : mdns
          timeout  : 5
          reach    : 0x00000000 (Not Reachable)
          order    : 300000

        DNS configuration (for scoped queries)

        resolver #1
          nameserver[0] : 192.0.2.53
          if_index : 15 (en1)
          reach    : 0x00020002 (Reachable,Directly Reachable Address)
        """
        let records = NetworkProvider.parseResolvers(text)
        #expect(records.count == 3)
        #expect(records[0]["nameservers"] == ["192.0.2.53", "192.0.2.54"])
        #expect(records[0]["search_domains"] == ["home.example"])
        #expect(records[0]["reachable"] == true)
        #expect(records[1]["domain"] == "local")
        #expect(records[1]["reachable"] == false)
        #expect(records[1]["order"] == 300000)
        #expect(records[2]["scope"] == "scoped")
        #expect(records[2]["interface"] == "en1")
    }

    @Test func reachability() {
        let record = NetworkProvider.parseReachability("Reachable,Directly Reachable Address\n", target: "192.0.2.1")
        #expect(record["reachable"] == true)
        #expect(record["flags"] == ["Reachable", "Directly Reachable Address"])
        #expect(NetworkProvider.parseReachability("Not Reachable\n", target: "x")["reachable"] == false)
    }

    @Test func wifi() throws {
        let object: [String: Any] = ["SPAirPortDataType": [[
            "spairport_airport_interfaces": [[
                "_name": "en1",
                "spairport_status_information": "spairport_status_connected",
                "spairport_wireless_card_type": "spairport_wireless_card_type_wifi (0x14E4, 0x4388)",
                "spairport_current_network_information": [
                    "_name": "Home",
                    "spairport_network_channel": "56 (5GHz, 160MHz)",
                    "spairport_security_mode": "spairport_security_mode_wpa2_personal",
                    "spairport_signal_noise": "-40 dBm / -90 dBm",
                    "spairport_network_rate": 2161,
                ],
                "spairport_airport_other_local_wireless_networks": [["_name": "Neighbour"]],
            ]],
        ]]]
        let record = try NetworkProvider.parseWifi(object)
        #expect(record["status"] == "connected")
        #expect(record.value(at: "network.ssid") == "Home")
        #expect(record.value(at: "network.security") == "wpa2_personal")
        #expect(record.value(at: "network.signal_dbm") == -40)
        #expect(record.value(at: "network.noise_dbm") == -90)
        #expect(try NetworkProvider.parseWifiNetworks(object).first?["ssid"] == "Neighbour")
    }
}

struct DiskParserTests {
    let list: [String: Any] = ["AllDisksAndPartitions": [
        [
            "DeviceIdentifier": "disk0", "Content": "GUID_partition_scheme", "Size": 4_000, "OSInternal": false,
            "Partitions": [["DeviceIdentifier": "disk0s1", "Content": "Apple_APFS_ISC", "Size": 500]],
        ],
        [
            "DeviceIdentifier": "disk3", "Content": "Apple_APFS_Container", "Size": 3_000, "OSInternal": false,
            "APFSVolumes": [
                ["DeviceIdentifier": "disk3s1", "VolumeName": "Data", "MountPoint": "/System/Volumes/Data",
                 "Size": 3_000, "CapacityInUse": 1_000, "OSInternal": false],
                ["DeviceIdentifier": "disk3s5", "VolumeName": "Recovery", "Size": 3_000, "CapacityInUse": 20],
            ],
        ],
    ]]

    @Test func volumeListFlattensDisks() throws {
        let records = try DiskProvider.parseVolumeList(list)
        #expect(records.map { $0["identifier"] } == ["disk0", "disk0s1", "disk3", "disk3s1", "disk3s5"])
        #expect(records[1]["kind"] == "partition")
        #expect(records[1]["parent"] == "disk0")
        #expect(records[3]["kind"] == "apfs-volume")
        #expect(records[3]["mounted"] == true)
        #expect(records[4]["mounted"] == false)
        #expect(records[3]["used_bytes"] == 1000)
    }

    @Test func volumeInfo() throws {
        let info: [String: Any] = [
            "DeviceIdentifier": "disk3s1", "VolumeName": "Data", "FilesystemName": "APFS",
            "TotalSize": 3000, "APFSContainerFree": 2000, "MountPoint": "/", "Encryption": true,
        ]
        let record = try DiskProvider.parseVolumeInfo(info)
        #expect(record["filesystem"] == "APFS")
        #expect(record["free_bytes"] == 2000)
        #expect(record["encrypted"] == true)
        #expect(record.value(at: "details.VolumeName") == "Data")
    }

    @Test func containers() throws {
        let object: [String: Any] = ["Containers": [[
            "ContainerReference": "disk3", "CapacityCeiling": 3000, "CapacityFree": 2000,
            "Volumes": [["DeviceIdentifier": "disk3s1", "Name": "Data", "Roles": ["Data"], "FileVault": true]],
        ]]]
        let records = try DiskProvider.parseContainers(object)
        #expect(records[0]["volume_count"] == 1)
        #expect(records[0].value(at: "volumes.0.roles") == ["Data"])
    }

    @Test func images() throws {
        let object: [String: Any] = ["images": [[
            "image-path": "/tmp/x.dmg", "image-type": "UDIF read-only compressed (zlib)", "writeable": false,
            "system-entities": [["dev-entry": "/dev/disk9"], ["dev-entry": "/dev/disk9s1", "mount-point": "/Volumes/X"]],
        ]]]
        let records = try DiskProvider.parseImages(object)
        #expect(records[0]["device"] == "/dev/disk9")
        #expect(records[0]["mount_points"] == ["/Volumes/X"])
    }

    @Test func plistValueConversion() {
        #expect(Value.from(any: NSNumber(value: true)) == true)
        #expect(Value.from(any: NSNumber(value: 42)) == 42)
        #expect(Value.from(any: NSNumber(value: 1.5)) == 1.5)
    }
}

struct LaunchdParserTests {
    @Test func list() {
        let text = "PID\tStatus\tLabel\n-\t0\tcom.apple.SafariHistoryServiceAgent\n2728\t-9\tcom.apple.progressd\n"
        let records = LaunchdProvider.parseList(text)
        #expect(records.count == 2)
        #expect(records[0]["running"] == false)
        #expect(records[0]["pid"] == .null)
        #expect(records[1]["pid"] == 2728)
        #expect(records[1]["last_exit_status"] == -9)
    }

    @Test func print() {
        let text = """
        gui/501/com.apple.Finder = {
        \tactive count = 8
        \tpath = /System/Library/LaunchAgents/com.apple.Finder.plist
        \tstate = running

        \tenvironment = {
        \t\tOSLogRateLimit => 64
        \t\tXPC_SERVICE_NAME => com.apple.Finder
        \t}

        \tpid = 834
        \tproperties = partial | runatload
        }
        """
        let record = LaunchdProvider.parsePrint(text)
        #expect(record["active_count"] == 8)
        #expect(record["state"] == "running")
        #expect(record["pid"] == 834)
        #expect(record.value(at: "environment.OSLogRateLimit") == 64)
        #expect(record.value(at: "environment.XPC_SERVICE_NAME") == "com.apple.Finder")
    }

    @Test func describeMapsMissingServiceToNotFound() {
        let runner = StubRunner([
            "launchctl print gui/501/com.example.none": CommandResult(
                status: 113, stdout: "", stderr: "Could not find service \"com.example.none\" in domain for user gui: 501"),
        ])
        #expect(throws: MacCtlError.notFound(kind: "service", name: "gui/501/com.example.none")) {
            try LaunchdProvider.describe(runner, domain: .gui(uid: 501), label: "com.example.none")
        }
    }
}

struct FocusParserTests {
    func configurationsJSON() -> [String: Any] {
        [
            "data": [[
                "modeConfigurations": [
                    "com.apple.donotdisturb.mode.default": [
                        "triggers": ["triggers": [[
                            "class": "DNDModeConfigurationScheduleTrigger",
                            "timePeriodStartTimeHour": 23,
                            "timePeriodStartTimeMinute": 0,
                            "timePeriodEndTimeHour": 5,
                            "timePeriodEndTimeMinute": 0,
                            "timePeriodWeekdays": 127,
                            "enabledSetting": 2,
                        ]]],
                        "mode": [
                            "name": "Do Not Disturb",
                            "tintColorName": "systemIndigoColor",
                            "identifier": "00000000-0000-4000-8000-000000000001",
                            "semanticType": 0,
                            "symbolImageName": "moon.fill",
                            "modeIdentifier": "com.apple.donotdisturb.mode.default",
                        ],
                    ],
                    "com.apple.focus.work": [
                        "triggers": ["triggers": [] as [Any]],
                        "mode": [
                            "name": "Work",
                            "tintColorName": "systemTealColor",
                            "identifier": "00000000-0000-4000-8000-000000000002",
                            "semanticType": 2,
                            "symbolImageName": "person.fill",
                            "modeIdentifier": "com.apple.focus.work",
                        ],
                    ],
                    "com.apple.focus.personal-time": [
                        "triggers": ["triggers": [] as [Any]],
                        "mode": [
                            "name": "Personal",
                            "tintColorName": "systemPurpleColor",
                            "identifier": "00000000-0000-4000-8000-000000000003",
                            "semanticType": 1,
                            "symbolImageName": "person.crop.circle",
                            "modeIdentifier": "com.apple.focus.personal-time",
                        ],
                    ],
                ] as [String: Any],
            ]],
        ]
    }

    func inactiveAssertionsJSON() -> [String: Any] {
        [
            "data": [[
                "storeInvalidationRecords": [] as [Any],
            ]],
        ]
    }

    func activeAssertionsJSON() -> [String: Any] {
        [
            "data": [[
                "storeAssertionRecords": [
                    [
                        "assertionStartDateTimestamp": 100.0,
                        "assertionDetails": [
                            "assertionDetailsModeIdentifier": "com.apple.focus.work",
                            "assertionDetailsReason": "user-action",
                        ],
                    ],
                    [
                        "assertionStartDateTimestamp": 200.0,
                        "assertionDetails": [
                            "assertionDetailsModeIdentifier": "com.apple.donotdisturb.mode.default",
                            "assertionDetailsReason": "user-action",
                        ],
                    ],
                ],
            ]],
        ]
    }

    @Test func listModesMarksActiveAndSchedule() throws {
        let records = try FocusProvider.parseModes(
            configurations: configurationsJSON(), assertions: activeAssertionsJSON())
        #expect(records.count == 3)
        #expect(records[0]["mode_identifier"] == "com.apple.donotdisturb.mode.default")
        #expect(records[0]["active"] == true)
        #expect(records[0]["name"] == "Do Not Disturb")
        #expect(records[0].value(at: "schedule.start") == "23:00")
        #expect(records[0].value(at: "schedule.end") == "05:00")
        #expect(records[0].value(at: "schedule.enabled") == true)
        #expect(records[1]["mode_identifier"] == "com.apple.focus.personal-time")
        #expect(records[1]["active"] == false)
        #expect(records[2]["mode_identifier"] == "com.apple.focus.work")
        #expect(records[2]["active"] == false)
    }

    @Test func statusInactive() throws {
        let record = try FocusProvider.parseStatus(
            configurations: configurationsJSON(), assertions: inactiveAssertionsJSON())
        #expect(record["active"] == false)
        #expect(record["mode_identifier"] == .null)
    }

    @Test func statusActiveUsesLatestAssertion() throws {
        let record = try FocusProvider.parseStatus(
            configurations: configurationsJSON(), assertions: activeAssertionsJSON())
        #expect(record["active"] == true)
        #expect(record["mode_identifier"] == "com.apple.donotdisturb.mode.default")
        #expect(record["name"] == "Do Not Disturb")
    }

    @Test func resolveByNameAndIdentifier() throws {
        let byId = try FocusProvider.parseMode(
            "com.apple.focus.work",
            configurations: configurationsJSON(),
            assertions: inactiveAssertionsJSON())
        #expect(byId["name"] == "Work")
        let byName = try FocusProvider.parseMode(
            "Personal",
            configurations: configurationsJSON(),
            assertions: inactiveAssertionsJSON())
        #expect(byName["mode_identifier"] == "com.apple.focus.personal-time")
        #expect(throws: MacCtlError.notFound(kind: "focus mode", name: "missing")) {
            try FocusProvider.parseMode(
                "missing",
                configurations: configurationsJSON(),
                assertions: inactiveAssertionsJSON())
        }
    }
}

struct SecurityParserTests {
    @Test func gatekeeper() {
        #expect(SecurityProvider.parseGatekeeper("assessments enabled\n")["enabled"] == true)
        #expect(SecurityProvider.parseGatekeeper("assessments disabled\n")["enabled"] == false)
    }

    @Test func assessment() {
        let text = """
        /Applications/X.app: rejected
        source=Unnotarized Developer ID
        origin=Developer ID Application: Example (TEAM123456)
        """
        let record = SecurityProvider.parseAssessment(text, path: "/Applications/X.app", status: 3)
        #expect(record["accepted"] == false)
        #expect(record["result"] == "rejected")
        #expect(record["source"] == "Unnotarized Developer ID")
        #expect(record["origin"] == "Developer ID Application: Example (TEAM123456)")
    }

    @Test func signature() {
        let text = """
        Executable=/Applications/X.app/Contents/MacOS/X
        Identifier=com.example.x
        Format=app bundle with Mach-O thin (arm64)
        CodeDirectory v=20500 size=1234 flags=0x10000(runtime) hashes=27+7 location=embedded
        Signature size=9000
        Authority=Developer ID Application: Example (TEAM123456)
        Authority=Developer ID Certification Authority
        Authority=Apple Root CA
        Timestamp=Nov 1, 2026 at 10:00:00 AM
        TeamIdentifier=TEAM123456
        Runtime Version=15.0.0
        """
        let record = SecurityProvider.parseSignature(text, path: "/Applications/X.app", status: 0)
        #expect(record["signed"] == true)
        #expect(record["identifier"] == "com.example.x")
        #expect(record["team_identifier"] == "TEAM123456")
        #expect(record["hardened_runtime"] == true)
        #expect(record["ad_hoc"] == false)
        #expect(record["authorities"] == [
            "Developer ID Application: Example (TEAM123456)", "Developer ID Certification Authority", "Apple Root CA",
        ])
    }

    @Test func adHocSignature() {
        let text = """
        Identifier=a.out
        CodeDirectory v=20400 size=500 flags=0x20002(adhoc,linker-signed) hashes=10+0 location=embedded
        Signature=adhoc
        TeamIdentifier=not set
        """
        let record = SecurityProvider.parseSignature(text, path: "/tmp/a.out", status: 0)
        #expect(record["ad_hoc"] == true)
        #expect(record["team_identifier"] == .null)
    }

    @Test func unsigned() {
        let record = SecurityProvider.parseSignature("/tmp/x: code object is not signed at all\n", path: "/tmp/x", status: 1)
        #expect(record["signed"] == false)
    }

    @Test func fileVault() {
        #expect(SecurityProvider.parseFileVault("FileVault is On.\n")["state"] == "on")
        #expect(SecurityProvider.parseFileVault("FileVault is Off.\n")["enabled"] == false)
        let progress = SecurityProvider.parseFileVault("FileVault is On.\nEncryption in progress: Percent completed = 42\n")
        #expect(progress["state"] == "encrypting")
        #expect(progress["percent_complete"] == 42)
    }

    @Test func sip() {
        #expect(SecurityProvider.parseSIP("System Integrity Protection status: enabled.\n")["enabled"] == true)
        let custom = SecurityProvider.parseSIP("""
        System Integrity Protection status: unknown (Custom Configuration).

        Configuration:
        \tApple Internal: disabled
        \tKext Signing: enabled
        """)
        #expect(custom["enabled"] == false)
        #expect(custom["custom_configuration"] == true)
        #expect(custom.value(at: "protections.kext_signing") == true)
    }

    @Test func identities() {
        let text = """
          1) 0123456789ABCDEF0123456789ABCDEF01234567 "Apple Development: Example (ABCDE12345)"
          2) 89ABCDEF0123456789ABCDEF0123456789ABCDEF "Old Cert" (CSSMERR_TP_CERT_EXPIRED)
             2 valid identities found
        """
        let records = SecurityProvider.parseIdentities(text)
        #expect(records.count == 2)
        #expect(records[0]["name"] == "Apple Development: Example (ABCDE12345)")
        #expect(records[0]["valid"] == true)
        #expect(records[1]["valid"] == false)
        #expect(records[1]["problem"] == "CSSMERR_TP_CERT_EXPIRED")
    }
}
