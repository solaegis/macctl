import ArgumentParser
import MacCtlCore

struct NetworkGroup: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "network",
        abstract: "Inspect network services, DNS resolvers, reachability, and Wi-Fi.",
        subcommands: [Service.self, DNS.self, Reachability.self, WiFi.self]
    )

    struct Service: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "service", abstract: "Network services such as Wi-Fi and Ethernet (networksetup).",
            subcommands: [List.self, Describe.self])

        struct List: MacCtlCommand {
            static let configuration = CommandConfiguration(abstract: "List network services in priority order.")
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws { try ctx.list(NetworkProvider.services(ctx.runner)) }
        }

        struct Describe: MacCtlCommand {
            static let configuration = CommandConfiguration(
                abstract: "Describe IPv4, IPv6, DNS, and search domains for one service.",
                discussion: "SERVICE defaults to the network/default_service property.")
            @Argument(help: "Service name exactly as 'macctl network service list' shows it.")
            var service: String?
            @OptionGroup var globals: GlobalOptions

            func execute(_ ctx: Context) throws {
                guard let name = service ?? ctx.property("network/default_service") else {
                    throw MacCtlError.invalidArgument(
                        "missing SERVICE; pass one or run 'macctl config set network/default_service Wi-Fi'")
                }
                try ctx.describe(NetworkProvider.service(ctx.runner, name: name))
            }
        }
    }

    struct DNS: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "dns", abstract: "DNS resolver configuration (scutil --dns).", subcommands: [List.self])

        struct List: MacCtlCommand {
            static let configuration = CommandConfiguration(
                abstract: "List DNS resolvers in resolution order.",
                discussion: "Example: macctl network dns list --filter='scope=default nameservers:*'")
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws { try ctx.list(NetworkProvider.resolvers(ctx.runner)) }
        }
    }

    struct Reachability: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "reachability", abstract: "Routing reachability of a host or address (scutil -r).",
            subcommands: [Describe.self])

        struct Describe: MacCtlCommand {
            static let configuration = CommandConfiguration(
                abstract: "Describe whether a destination is reachable without sending traffic to it.")
            @Argument(help: "Hostname or IP address.")
            var target: String
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws {
                try ctx.describe(NetworkProvider.reachability(ctx.runner, target: target))
            }
        }
    }

    struct WiFi: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "wifi", abstract: "Wi-Fi interface state and nearby networks (system_profiler).",
            subcommands: [Describe.self, List.self])

        struct Describe: MacCtlCommand {
            static let configuration = CommandConfiguration(
                abstract: "Describe the Wi-Fi interface and current network.",
                discussion: "macOS hides the SSID unless the calling app has Location Services access.")
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws { try ctx.describe(NetworkProvider.wifi(ctx.runner)) }
        }

        struct List: MacCtlCommand {
            static let configuration = CommandConfiguration(abstract: "List nearby Wi-Fi networks from the last system scan.")
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws { try ctx.list(NetworkProvider.wifiNetworks(ctx.runner)) }
        }
    }
}
