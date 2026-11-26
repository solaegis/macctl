import ArgumentParser
import MacCtlCore

struct SystemGroup: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "system",
        abstract: "Inspect the operating system, hardware, kernel, and battery.",
        subcommands: [OS.self, Hardware.self, Kernel.self, Battery.self]
    )

    struct OS: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "os", abstract: "The installed macOS release (sw_vers).", subcommands: [Describe.self])

        struct Describe: MacCtlCommand {
            static let configuration = CommandConfiguration(abstract: "Describe the macOS product name, version, and build.")
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws { try ctx.describe(SystemProvider.os(ctx.runner)) }
        }
    }

    struct Hardware: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "hardware", abstract: "Model, chip, memory, and serial (system_profiler).", subcommands: [Describe.self])

        struct Describe: MacCtlCommand {
            static let configuration = CommandConfiguration(abstract: "Describe the hardware overview.")
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws { try ctx.describe(SystemProvider.hardware(ctx.runner)) }
        }
    }

    struct Kernel: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "kernel", abstract: "Kernel state and tunables (sysctl).", subcommands: [Describe.self, List.self])

        struct Describe: MacCtlCommand {
            static let configuration = CommandConfiguration(abstract: "Describe the kernel release, CPU, memory, and boot time.")
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws { try ctx.describe(SystemProvider.kernel(ctx.runner)) }
        }

        struct List: MacCtlCommand {
            static let configuration = CommandConfiguration(
                abstract: "List every sysctl value.",
                discussion: "Example: macctl system kernel list --filter='name~^hw\\.'")
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws { try ctx.list(SystemProvider.sysctlList(ctx.runner)) }
        }
    }

    struct Battery: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "battery", abstract: "Power source and battery charge (pmset -g batt).", subcommands: [Describe.self])

        struct Describe: MacCtlCommand {
            static let configuration = CommandConfiguration(abstract: "Describe the power source and battery state.")
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws { try ctx.describe(SystemProvider.battery(ctx.runner)) }
        }
    }
}
