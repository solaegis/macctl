import ArgumentParser
import MacCtlCore

struct DiskGroup: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "disk",
        abstract: "Inspect disks, volumes, APFS containers, and disk images.",
        subcommands: [Volume.self, Container.self, Image.self]
    )

    struct Volume: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "volume", abstract: "Whole disks, partitions, and APFS volumes (diskutil).",
            subcommands: [List.self, Describe.self])

        struct List: MacCtlCommand {
            static let configuration = CommandConfiguration(
                abstract: "List disks, partitions, and APFS volumes.",
                discussion: "Each row has a kind of disk, partition, or apfs-volume. Example: --filter='kind=apfs-volume mounted=true'")
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws { try ctx.list(DiskProvider.volumes(ctx.runner)) }
        }

        struct Describe: MacCtlCommand {
            static let configuration = CommandConfiguration(abstract: "Describe one disk or volume.")
            @Argument(help: "Device identifier (disk3s1), device node (/dev/disk3s1), or mount point (/).")
            var identifier: String
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws {
                try ctx.describe(DiskProvider.volume(ctx.runner, identifier: identifier))
            }
        }
    }

    struct Container: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "container", abstract: "APFS containers (diskutil apfs).", subcommands: [List.self])

        struct List: MacCtlCommand {
            static let configuration = CommandConfiguration(abstract: "List APFS containers with capacity and volumes.")
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws { try ctx.list(DiskProvider.containers(ctx.runner)) }
        }
    }

    struct Image: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "image", abstract: "Attached disk images (hdiutil).", subcommands: [List.self])

        struct List: MacCtlCommand {
            static let configuration = CommandConfiguration(abstract: "List attached disk images.")
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws { try ctx.list(DiskProvider.images(ctx.runner)) }
        }
    }
}
