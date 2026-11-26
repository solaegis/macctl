import ArgumentParser
import MacCtlCore

struct PowerGroup: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "power",
        abstract: "Inspect power settings, scheduled events, and sleep assertions (pmset).",
        subcommands: [Settings.self, Schedule.self, Assertion.self]
    )

    struct Settings: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "settings", abstract: "Sleep, display, disk, and wake settings.", subcommands: [Describe.self])

        struct Describe: MacCtlCommand {
            static let configuration = CommandConfiguration(
                abstract: "Describe the power settings currently in use.",
                discussion: "Times are minutes; 0 disables. Notes such as 'sleep prevented by caffeinate' appear under notes.")
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws { try ctx.describe(PowerProvider.settings(ctx.runner)) }
        }
    }

    struct Schedule: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "schedule", abstract: "Scheduled and repeating wake, sleep, and power events.", subcommands: [List.self])

        struct List: MacCtlCommand {
            static let configuration = CommandConfiguration(abstract: "List scheduled power events.")
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws { try ctx.list(PowerProvider.schedule(ctx.runner)) }
        }
    }

    struct Assertion: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "assertion", abstract: "Processes preventing sleep.", subcommands: [List.self])

        struct List: MacCtlCommand {
            static let configuration = CommandConfiguration(
                abstract: "List power assertions held by processes.",
                discussion: "Example: macctl power assertion list --filter='type~Sleep' --format='table(pid,process,type,name)'")
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws { try ctx.list(PowerProvider.assertions(ctx.runner)) }
        }
    }
}
