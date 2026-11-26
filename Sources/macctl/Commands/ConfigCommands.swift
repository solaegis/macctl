import ArgumentParser
import Foundation
import MacCtlCore

struct ConfigGroup: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "config",
        abstract: "View and edit macctl properties and named configurations.",
        discussion: """
        Properties are addressed as SECTION/NAME; a bare NAME means core/NAME.
        Each property can also be set with MACCTL_SECTION_NAME (for example
        MACCTL_CORE_FORMAT=json), which wins over the configuration file.

        Properties:
        \(Properties.all.map { "  \($0.path): \($0.help)" }.joined(separator: "\n"))
        """,
        subcommands: [List.self, Get.self, Set.self, Unset.self, Configurations.self]
    )

    struct List: MacCtlCommand {
        static let configuration = CommandConfiguration(abstract: "List the properties set in the active configuration.")
        @Flag(help: "Include unset properties.")
        var all = false
        @OptionGroup var globals: GlobalOptions

        func execute(_ ctx: Context) throws {
            let stored = try ctx.store.properties(of: ctx.configurationName)
            var sections: [String: Record] = [:]
            var order: [String] = []
            for definition in Properties.all {
                let value = ctx.store.resolve(definition, configuration: ctx.configurationName)
                guard all || value != nil else { continue }
                if sections[definition.section] == nil { order.append(definition.section) }
                sections[definition.section, default: Record()][definition.name] = Value(value)
            }
            for key in stored.keys.sorted() where (try? Properties.lookup(key)) == nil {
                ctx.warning("ignoring unknown property \(key) in configuration \(ctx.configurationName)")
            }
            var record = Record()
            for section in order { record[section] = .object(sections[section]!) }
            try ctx.describe(record)
            ctx.info("\nYour active configuration is: [\(ctx.configurationName)]")
        }
    }

    struct Get: MacCtlCommand {
        static let configuration = CommandConfiguration(abstract: "Print the value of one property.")
        @Argument(help: "Property, for example core/format.")
        var property: String
        @OptionGroup var globals: GlobalOptions

        func execute(_ ctx: Context) throws {
            let definition = try Properties.lookup(property)
            guard let value = ctx.store.resolve(definition, configuration: ctx.configurationName) else {
                ctx.info("(unset)")
                return
            }
            print(value)
        }
    }

    struct Set: MacCtlCommand {
        static let configuration = CommandConfiguration(abstract: "Set a property in the active configuration.")
        @Argument(help: "Property, for example core/format.")
        var property: String
        @Argument(help: "New value.")
        var value: String
        @OptionGroup var globals: GlobalOptions

        func execute(_ ctx: Context) throws {
            let definition = try Properties.lookup(property)
            if definition.path == "core/format" { _ = try FormatSpec.parse(value) }
            try ctx.store.set(definition, value, in: ctx.configurationName)
            ctx.info("Updated property [\(definition.path)] in configuration [\(ctx.configurationName)].")
        }
    }

    struct Unset: MacCtlCommand {
        static let configuration = CommandConfiguration(abstract: "Remove a property from the active configuration.")
        @Argument(help: "Property, for example core/format.")
        var property: String
        @OptionGroup var globals: GlobalOptions

        func execute(_ ctx: Context) throws {
            let definition = try Properties.lookup(property)
            try ctx.store.unset(definition, in: ctx.configurationName)
            ctx.info("Unset property [\(definition.path)] in configuration [\(ctx.configurationName)].")
        }
    }

    struct Configurations: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "configurations",
            abstract: "Create, switch between, and delete named configurations.",
            subcommands: [List.self, Create.self, Activate.self, Describe.self, Delete.self]
        )

        struct List: MacCtlCommand {
            static let configuration = CommandConfiguration(abstract: "List named configurations.")
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws {
                let active = ctx.store.activeName()
                let records: [Record] = try ctx.store.list().map { name in
                    let props = try ctx.store.properties(of: name)
                    return [
                        "name": .string(name),
                        "is_active": .bool(name == active),
                        "format": Value(props["core/format"]),
                        "default_service": Value(props["network/default_service"]),
                    ]
                }
                try ctx.list(records)
            }
        }

        struct Create: MacCtlCommand {
            static let configuration = CommandConfiguration(abstract: "Create a configuration.")
            @Argument(help: "Lowercase letters, digits, and hyphens.")
            var name: String
            @Flag(inversion: .prefixedNo, help: "Activate the new configuration.")
            var activate = true
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws {
                try ctx.store.create(name)
                ctx.info("Created [\(name)].")
                if activate {
                    try ctx.store.activate(name)
                    ctx.info("Activated [\(name)].")
                }
            }
        }

        struct Activate: MacCtlCommand {
            static let configuration = CommandConfiguration(abstract: "Make a configuration the active one.")
            @Argument var name: String
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws {
                try ctx.store.activate(name)
                ctx.info("Activated [\(name)].")
            }
        }

        struct Describe: MacCtlCommand {
            static let configuration = CommandConfiguration(abstract: "Describe a configuration and its properties.")
            @Argument var name: String
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws {
                let props = try ctx.store.properties(of: name)
                var properties = Record()
                for key in props.keys.sorted() { properties[key] = .string(props[key]!) }
                try ctx.describe([
                    "name": .string(name),
                    "is_active": .bool(ctx.store.activeName() == name),
                    "properties": .object(properties),
                ])
            }
        }

        struct Delete: MacCtlCommand {
            static let configuration = CommandConfiguration(abstract: "Delete a configuration.")
            @Argument var name: String
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws {
                try ctx.store.delete(name)
                ctx.info("Deleted [\(name)].")
            }
        }
    }
}

struct InfoCommand: MacCtlCommand {
    static let configuration = CommandConfiguration(
        commandName: "info",
        abstract: "Describe this macctl installation, its configuration, and the tools it can reach.")
    @OptionGroup var globals: GlobalOptions

    static let tools = [
        "sw_vers", "system_profiler", "sysctl", "diskutil", "hdiutil", "pmset", "networksetup",
        "scutil", "launchctl", "spctl", "codesign", "fdesetup", "csrutil", "security", "shortcuts",
    ]

    func execute(_ ctx: Context) throws {
        var tools = Record()
        for tool in Self.tools { tools[tool] = Value(ProcessRunner.locate(tool)) }
        try ctx.describe([
            "version": .string(MacCtlVersion.current),
            "executable": .string(CommandLine.arguments.first ?? "macctl"),
            "config_directory": .string(ctx.store.directory.path),
            "active_configuration": .string(ctx.configurationName),
            "running_as_root": .bool(getuid() == 0),
            "tools": .object(tools),
        ])
    }
}
