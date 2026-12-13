import Foundation
import Testing
@testable import SteamBarCore

struct AppSettingsTests {
    @Test func emptyDefaultsGiveDefaults() {
        let settings = AppSettings.load(from: makeDefaults())
        #expect(settings.agentHost == "")
        #expect(settings.agentPort == 47830)
        #expect(settings.macAddress == "")
        #expect(settings.steamID == "")
        #expect(settings.macInput == 0x0F)
        #expect(settings.pcInput == 0x11)
        #expect(settings.keyboard == DeviceConfig.keyboardDefault)
        #expect(settings.mouse == DeviceConfig.mouseDefault)
    }

    @Test func artworkStyleDefaultsToHeader() {
        let defaults = makeDefaults()
        #expect(AppSettings.load(from: defaults).artworkStyle == .header)
        defaults.set("library", forKey: DefaultsKey.artworkStyle)
        #expect(AppSettings.load(from: defaults).artworkStyle == .library)
        defaults.set("unknown", forKey: DefaultsKey.artworkStyle)
        #expect(AppSettings.load(from: defaults).artworkStyle == .header)
    }

    @Test func readsStoredValues() {
        let defaults = makeDefaults()
        defaults.set("gaming-pc.local", forKey: DefaultsKey.agentHost)
        defaults.set(5000, forKey: DefaultsKey.agentPort)
        defaults.set(0x1B, forKey: DefaultsKey.pcInput)
        defaults.set(true, forKey: DefaultsKey.mouse.enabled)
        defaults.set(3, forKey: DefaultsKey.mouse.pcChannel)

        let settings = AppSettings.load(from: defaults)

        #expect(settings.agentHost == "gaming-pc.local")
        #expect(settings.agentPort == 5000)
        #expect(settings.pcInput == 0x1B)
        #expect(settings.mouse.enabled)
        #expect(settings.mouse.pcChannel == 3)
    }

    @Test func targetUsesSideAndSkipsDisabledDevices() {
        var settings = AppSettings.load(from: makeDefaults())
        settings.keyboard = DeviceConfig(enabled: true, productID: 0xB35B, macChannel: 1, pcChannel: 2)
        settings.mouse = DeviceConfig(enabled: false, productID: 0xB034, macChannel: 1, pcChannel: 2)

        #expect(settings.target(for: .pc) == DeskTarget(
            displayInput: 0x11, devices: [DeviceTarget(productID: 0xB35B, channel: 2)]))
        #expect(settings.target(for: .mac) == DeskTarget(
            displayInput: 0x0F, devices: [DeviceTarget(productID: 0xB35B, channel: 1)]))
    }
}

struct InputPresetTests {
    @Test func presetValues() {
        #expect(InputPreset.allCases.map(\.rawValue) == [0x0F, 0x10, 0x11, 0x12, 0x1B])
        #expect(InputPreset.hdmi1.title == "HDMI 1 (0x11)")
    }

    @Test func titlesAnyCode() {
        #expect(InputPreset.title(for: 0x12) == "HDMI 2 (0x12)")
        #expect(InputPreset.title(for: 0x05) == "Input 0x05")
    }

    @Test func formatsHex() {
        #expect(InputPreset.hex(0x0F) == "0x0F")
        #expect(InputPreset.hex(0x1234) == "0x1234")
    }

    @Test func parsesHex() {
        #expect(InputPreset.parseHex("0x0f") == 0x0F)
        #expect(InputPreset.parseHex(" 1B ") == 0x1B)
        #expect(InputPreset.parseHex("0XB35B") == 0xB35B)
        #expect(InputPreset.parseHex("") == nil)
        #expect(InputPreset.parseHex("zz") == nil)
        #expect(InputPreset.parseHex("0x10000") == nil)
    }
}

struct SecretsTests {
    @Test func tokenIs43CharBase64URL() {
        let token = AgentToken.generate()
        #expect(token.count == 43)
        #expect(token.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" })
        #expect(AgentToken.generate() != token)
    }

    @Test func keychainRoundTripAndDelete() throws {
        let keychain = Keychain(service: "com.owenprosser.SteamBar.tests.\(UUID().uuidString)")
        defer { try? keychain.set(nil, for: "token") }
        #expect(keychain.string(for: "token") == nil)

        try keychain.set("first", for: "token")
        #expect(keychain.string(for: "token") == "first")

        try keychain.set("second", for: "token")
        #expect(keychain.string(for: "token") == "second")

        try keychain.set(nil, for: "token")
        #expect(keychain.string(for: "token") == nil)

        try keychain.set("third", for: "token")
        try keychain.set("", for: "token")
        #expect(keychain.string(for: "token") == nil)
    }
}
