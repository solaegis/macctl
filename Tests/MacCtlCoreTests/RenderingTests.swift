import Testing
@testable import MacCtlCore

struct RenderingTests {
    let rows: [Record] = [
        ["name": "Wi-Fi", "order": 1, "enabled": true, "device": "en1"],
        ["name": "Ethernet", "order": 2, "enabled": true, "device": "en0"],
        ["name": "Tailscale", "order": .null, "enabled": false, "device": .null],
    ]

    @Test func formatSpecParsesProjection() throws {
        let spec = try FormatSpec.parse("table(name, device)")
        #expect(spec.kind == .table)
        #expect(spec.projection == ["name", "device"])
        #expect(try FormatSpec.parse("JSON").kind == .json)
        #expect(throws: MacCtlError.self) { try FormatSpec.parse("xml") }
        #expect(throws: MacCtlError.self) { try FormatSpec.parse("table(name") }
    }

    @Test func tableAlignsColumnsAndUppercasesHeaders() {
        let out = Renderer.renderList(rows, options: OutputOptions(format: FormatSpec(kind: .table)))
        #expect(out == """
        NAME       ORDER  ENABLED  DEVICE
        Wi-Fi      1      true     en1
        Ethernet   2      true     en0
        Tailscale         false

        """)
    }

    @Test func valueFormatIsTabSeparated() throws {
        let options = OutputOptions(format: try FormatSpec.parse("value(name,device)"))
        #expect(Renderer.renderList(rows, options: options) == "Wi-Fi\ten1\nEthernet\ten0\nTailscale\t\n")
    }

    @Test func jsonPreservesFieldOrder() {
        let record: Record = ["b": 1, "a": ["x", "y"], "c": .object(["k": .null])]
        let out = Renderer.renderDescribe(record, options: OutputOptions(format: FormatSpec(kind: .json)))
        #expect(out == """
        {
          "b": 1,
          "a": [
            "x",
            "y"
          ],
          "c": {
            "k": null
          }
        }

        """)
    }

    @Test func yamlQuotesAmbiguousScalars() {
        let record: Record = [
            "state": "on", "version": "27.2", "plain": "Wi-Fi", "colon": "a: b",
            "empty": "", "list": ["x"], "nested": .object(["k": 1]), "none": [],
        ]
        let out = YAMLRenderer.render(.object(record))
        #expect(out == """
        state: "on"
        version: "27.2"
        plain: Wi-Fi
        colon: "a: b"
        empty: ""
        list:
        - x
        nested:
          k: 1
        none: []

        """)
    }

    @Test func yamlListOfObjects() {
        let out = YAMLRenderer.render(.array([.object(["a": 1, "b": 2]), .object(["a": 3])]))
        #expect(out == "- a: 1\n  b: 2\n- a: 3\n")
    }

    @Test func limitAppliesAfterFilter() throws {
        let options = OutputOptions(
            format: try FormatSpec.parse("value(name)"),
            filter: try Filter("enabled=true"),
            limit: 1)
        #expect(Renderer.renderList(rows, options: options) == "Wi-Fi\n")
    }

    @Test func projectionResolvesDottedPaths() throws {
        let record: Record = ["network": .object(["ssid": "home", "signal_dbm": -40])]
        let options = OutputOptions(format: try FormatSpec.parse("value(network.ssid,network.signal_dbm)"))
        #expect(Renderer.renderDescribe(record, options: options) == "home\t-40\n")
    }
}

struct FilterTests {
    let record: Record = [
        "name": "Macintosh HD", "size_bytes": 500, "mounted": true,
        "nameservers": ["10.1.1.21", "10.1.1.22"], "nested": .object(["kind": "apfs-volume"]),
    ]

    @Test func operators() throws {
        #expect(try Filter("name:macintosh").matches(record))
        #expect(try Filter("name='Macintosh HD'").matches(record))
        #expect(try Filter("name!=Other").matches(record))
        #expect(try Filter("name~^Mac").matches(record))
        #expect(try Filter("size_bytes>=500 size_bytes<501").matches(record))
        #expect(try Filter("mounted=true AND nested.kind=apfs-volume").matches(record))
        #expect(try Filter("nameservers:10.1.1.22").matches(record))
        #expect(try Filter("name:*").matches(record))
        #expect(try !Filter("missing:*").matches(record))
        #expect(try !Filter("size_bytes>500").matches(record))
    }

    @Test func negation() throws {
        #expect(try Filter("NOT name:Other").matches(record))
        #expect(try Filter("-name:Other").matches(record))
        #expect(try !Filter("-mounted=true").matches(record))
    }

    @Test func rejectsBadExpressions() {
        #expect(throws: MacCtlError.self) { try Filter("") }
        #expect(throws: MacCtlError.self) { try Filter("name") }
        #expect(throws: MacCtlError.self) { try Filter("name='unterminated") }
        #expect(throws: MacCtlError.self) { try Filter("a=1 OR b=2") }
        #expect(throws: MacCtlError.self) { try Filter("name~[") }
    }
}
