import Foundation
import Testing
@testable import SteamBarCore

struct AgentConfigFileTests {
    private func parse(_ json: String) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
    }

    @Test func writesSettingsInAgentFormat() throws {
        let defaults = makeDefaults()
        defaults.set(0x11, forKey: DefaultsKey.macInput)
        defaults.set(0x0F, forKey: DefaultsKey.pcInput)
        defaults.set(0xB369, forKey: DefaultsKey.keyboard.productID)
        defaults.set(3, forKey: DefaultsKey.keyboard.pcChannel)
        let config = try parse(AgentConfigFile.json(settings: .load(from: defaults), token: " abc-123\n"))

        #expect(config["token"] as? String == "abc-123")
        #expect(config["port"] as? Int == 47830)
        #expect(config["macInput"] as? String == "0x11")
        #expect(config["pcInput"] as? String == "0x0F")
        let devices = try #require(config["devices"] as? [[String: Any]])
        #expect(devices.count == 2)
        #expect(devices[0]["name"] as? String == "MX Keys Mini")
        #expect(devices[0]["productId"] as? String == "0xB369")
        #expect(devices[0]["macChannel"] as? Int == 1)
        #expect(devices[0]["pcChannel"] as? Int == 3)
        #expect(devices[0]["enabled"] as? Bool == true)
        #expect(devices[1]["name"] as? String == "MX Master 3S")
        #expect(devices[1]["enabled"] as? Bool == false)
    }

    @Test func unknownProductsGetGenericNames() throws {
        let defaults = makeDefaults()
        defaults.set(0x1234, forKey: DefaultsKey.keyboard.productID)
        let config = try parse(AgentConfigFile.json(settings: .load(from: defaults), token: ""))
        let devices = try #require(config["devices"] as? [[String: Any]])
        #expect(devices[0]["name"] as? String == "Keyboard")
        #expect(devices[0]["productId"] as? String == "0x1234")
    }

    @Test func escapesTheToken() throws {
        let config = try parse(AgentConfigFile.json(settings: .load(from: makeDefaults()), token: #"a"b\c"#))
        #expect(config["token"] as? String == #"a"b\c"#)
    }
}
