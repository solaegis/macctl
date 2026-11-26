import Foundation

/// `macctl disk ...`: diskutil and hdiutil, always via `-plist`.
public enum DiskProvider {
    // MARK: volumes

    public static func volumes(_ runner: CommandRunner) throws -> [Record] {
        try parseVolumeList(runner.plist("diskutil", ["list", "-plist"]))
    }

    public static func parseVolumeList(_ object: Any) throws -> [Record] {
        guard let root = object as? [String: Any], let disks = root["AllDisksAndPartitions"] as? [[String: Any]] else {
            throw MacCtlError.parse(tool: "diskutil", detail: "missing AllDisksAndPartitions")
        }
        var records: [Record] = []
        for disk in disks {
            let parent = disk.string("DeviceIdentifier")
            records.append(volumeRecord(disk, kind: "disk", parent: nil))
            for partition in disk.dicts("Partitions") {
                records.append(volumeRecord(partition, kind: "partition", parent: parent))
            }
            for volume in disk.dicts("APFSVolumes") {
                records.append(volumeRecord(volume, kind: "apfs-volume", parent: parent))
            }
        }
        return records
    }

    static func volumeRecord(_ d: [String: Any], kind: String, parent: String?) -> Record {
        let mount = d.string("MountPoint")
        return [
            "identifier": Value(d.string("DeviceIdentifier")),
            "name": Value(d.string("VolumeName")),
            "kind": .string(kind),
            "parent": Value(parent),
            "content": Value(d.string("Content")),
            "size_bytes": Value(d.int("Size")),
            "used_bytes": Value(d.int("CapacityInUse")),
            "mount_point": Value(mount),
            "mounted": .bool(mount != nil),
            "os_internal": Value(d.bool("OSInternal")),
        ]
    }

    public static func volume(_ runner: CommandRunner, identifier: String) throws -> Record {
        let result = try runner.run("diskutil", ["info", "-plist", identifier])
        if result.status != 0 {
            let message = result.stdoutText + result.stderrText
            if message.contains("Could not find") || message.contains("does not appear to be a valid") {
                throw MacCtlError.notFound(kind: "volume", name: identifier)
            }
            throw MacCtlError.toolFailed(tool: "diskutil", status: result.status, message: message)
        }
        guard let object = try? PropertyListSerialization.propertyList(from: result.stdout, format: nil) else {
            throw MacCtlError.parse(tool: "diskutil", detail: "invalid property list")
        }
        return try parseVolumeInfo(object)
    }

    public static func parseVolumeInfo(_ object: Any) throws -> Record {
        guard let d = object as? [String: Any] else {
            throw MacCtlError.parse(tool: "diskutil", detail: "expected a dictionary")
        }
        let mount = d.string("MountPoint").flatMap { $0.isEmpty ? nil : $0 }
        return [
            "identifier": Value(d.string("DeviceIdentifier")),
            "name": Value(d.string("VolumeName")),
            "node": Value(d.string("DeviceNode")),
            "filesystem": Value(d.string("FilesystemName") ?? d.string("FilesystemType")),
            "content": Value(d.string("Content")),
            "size_bytes": Value(d.int("TotalSize") ?? d.int("Size")),
            "free_bytes": Value(d.int("APFSContainerFree") ?? d.int("FreeSpace")),
            "used_bytes": Value(d.int("CapacityInUse")),
            "mount_point": Value(mount),
            "mounted": .bool(mount != nil),
            "writable": Value(d.bool("WritableVolume")),
            "internal": Value(d.bool("Internal")),
            "solid_state": Value(d.bool("SolidState")),
            "encrypted": Value(d.bool("Encryption")),
            "filevault": Value(d.bool("FileVault")),
            "container": Value(d.string("APFSContainerReference")),
            "parent_disk": Value(d.string("ParentWholeDisk")),
            "uuid": Value(d.string("VolumeUUID")),
            "smart_status": Value(d.string("SMARTStatus")),
            "details": Value.from(any: d),
        ]
    }

    // MARK: containers

    public static func containers(_ runner: CommandRunner) throws -> [Record] {
        try parseContainers(runner.plist("diskutil", ["apfs", "list", "-plist"]))
    }

    public static func parseContainers(_ object: Any) throws -> [Record] {
        guard let root = object as? [String: Any], let containers = root["Containers"] as? [[String: Any]] else {
            throw MacCtlError.parse(tool: "diskutil", detail: "missing Containers")
        }
        return containers.map { c in
            let volumes = c.dicts("Volumes")
            return [
                "identifier": Value(c.string("ContainerReference")),
                "uuid": Value(c.string("APFSContainerUUID")),
                "physical_store": Value(c.string("DesignatedPhysicalStore")),
                "capacity_bytes": Value(c.int("CapacityCeiling")),
                "free_bytes": Value(c.int("CapacityFree")),
                "volume_count": .int(Int64(volumes.count)),
                "volumes": .array(volumes.map { v in
                    .object([
                        "identifier": Value(v.string("DeviceIdentifier")),
                        "name": Value(v.string("Name")),
                        "roles": .array((v["Roles"] as? [String] ?? []).map(Value.string)),
                        "used_bytes": Value(v.int("CapacityInUse")),
                        "encrypted": Value(v.bool("Encryption")),
                        "filevault": Value(v.bool("FileVault")),
                        "locked": Value(v.bool("Locked")),
                    ])
                }),
            ]
        }
    }

    // MARK: images

    public static func images(_ runner: CommandRunner) throws -> [Record] {
        try parseImages(runner.plist("hdiutil", ["info", "-plist"]))
    }

    public static func parseImages(_ object: Any) throws -> [Record] {
        guard let root = object as? [String: Any] else {
            throw MacCtlError.parse(tool: "hdiutil", detail: "expected a dictionary")
        }
        return root.dicts("images").map { image in
            let entities = image.dicts("system-entities")
            let devices = entities.compactMap { $0.string("dev-entry") }
            let mounts = entities.compactMap { $0.string("mount-point") }
            return [
                "path": Value(image.string("image-path")),
                "type": Value(image.string("image-type")),
                "writable": Value(image.bool("writeable")),
                "device": Value(devices.first),
                "devices": .array(devices.map(Value.string)),
                "mount_points": .array(mounts.map(Value.string)),
            ]
        }
    }
}
