import Foundation
import IOKit

/// Read-only access to the Apple System Management Controller (SMC).
///
/// Security notes:
/// - Only the "get key info", "read key" and "get key by index" selectors are
///   ever sent. There is deliberately no write path: Nabiz never changes fan
///   speeds or any other SMC value, so it needs no root helper.
/// - All buffers are fixed-size and all lengths coming back from the kernel are
///   bounds-checked before use.
///
/// Struct layout and selector numbers follow the long-standing public reverse
/// engineering of the AppleSMC user client (smcFanControl, exelban/stats; MIT).
public final class SMC {
    public enum SMCError: Error, Equatable {
        case serviceNotFound
        case openFailed(kern_return_t)
        case callFailed(kern_return_t)
        case smcResult(UInt8)
        case invalidKey
    }

    private static let selectorHandleYPCEvent: UInt32 = 2
    private static let cmdReadKey: UInt8 = 5
    private static let cmdReadIndex: UInt8 = 8
    private static let cmdReadKeyInfo: UInt8 = 9

    private var connection: io_connect_t = 0
    private let lock = NSLock()
    private var infoCache: [UInt32: KeyInfo] = [:]

    public init() throws {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { throw SMCError.serviceNotFound }
        defer { IOObjectRelease(service) }
        let kr = IOServiceOpen(service, mach_task_self_, 0, &connection)
        guard kr == kIOReturnSuccess else { throw SMCError.openFailed(kr) }
    }

    deinit {
        if connection != 0 { IOServiceClose(connection) }
    }

    // MARK: - Public API

    public struct Value: Equatable {
        public let key: String
        public let type: String
        public let bytes: [UInt8]

        /// Decodes the raw bytes as a number when the SMC data type is known.
        public var doubleValue: Double? { SMCDecoder.decode(type: type, bytes: bytes) }
    }

    /// Reads a key such as "TC0P". Returns nil if the key does not exist.
    public func read(_ key: String) -> Value? {
        guard let code = SMC.fourCC(key) else { return nil }
        lock.lock(); defer { lock.unlock() }
        guard let info = keyInfo(code) else { return nil }
        var input = SMCKeyData()
        input.key = code
        input.keyInfo.dataSize = info.size
        input.data8 = SMC.cmdReadKey
        guard let output = call(&input), output.result == 0 else { return nil }
        let size = Int(min(info.size, 32))
        let bytes = withUnsafeBytes(of: output.bytes) { Array($0.prefix(size)) }
        return Value(key: key, type: SMC.string(info.type), bytes: bytes)
    }

    public func double(_ key: String) -> Double? { read(key)?.doubleValue }

    /// Total number of keys exposed by this machine's SMC.
    public func keyCount() -> Int {
        guard let v = read("#KEY"), v.bytes.count >= 4 else { return 0 }
        return Int(v.bytes[0]) << 24 | Int(v.bytes[1]) << 16 | Int(v.bytes[2]) << 8 | Int(v.bytes[3])
    }

    /// All key names; used for discovering which sensors this Mac has.
    public func allKeys() -> [String] {
        let count = min(keyCount(), 10_000) // sanity cap
        var keys: [String] = []
        keys.reserveCapacity(count)
        lock.lock(); defer { lock.unlock() }
        for i in 0..<count {
            var input = SMCKeyData()
            input.data8 = SMC.cmdReadIndex
            input.data32 = UInt32(i)
            if let out = call(&input), out.result == 0 {
                let name = SMC.string(out.key)
                if SMC.isPrintableKey(name) { keys.append(name) }
            }
        }
        return keys
    }

    // MARK: - Internals

    private struct KeyInfo { let size: UInt32; let type: UInt32 }

    private func keyInfo(_ code: UInt32) -> KeyInfo? {
        if let cached = infoCache[code] { return cached }
        var input = SMCKeyData()
        input.key = code
        input.data8 = SMC.cmdReadKeyInfo
        guard let out = call(&input), out.result == 0 else { return nil }
        guard out.keyInfo.dataSize > 0, out.keyInfo.dataSize <= 32 else { return nil }
        let info = KeyInfo(size: out.keyInfo.dataSize, type: out.keyInfo.dataType)
        infoCache[code] = info
        return info
    }

    private func call(_ input: inout SMCKeyData) -> SMCKeyData? {
        var output = SMCKeyData()
        let inSize = MemoryLayout<SMCKeyData>.stride
        var outSize = MemoryLayout<SMCKeyData>.stride
        let kr = IOConnectCallStructMethod(connection, SMC.selectorHandleYPCEvent,
                                           &input, inSize, &output, &outSize)
        guard kr == kIOReturnSuccess, outSize == MemoryLayout<SMCKeyData>.stride else { return nil }
        return output
    }

    static func fourCC(_ s: String) -> UInt32? {
        let scalars = Array(s.utf8)
        guard scalars.count == 4, isPrintableKey(s) else { return nil }
        return scalars.reduce(0) { $0 << 8 | UInt32($1) }
    }

    static func string(_ code: UInt32) -> String {
        let bytes = [UInt8(code >> 24 & 0xff), UInt8(code >> 16 & 0xff), UInt8(code >> 8 & 0xff), UInt8(code & 0xff)]
        return String(decoding: bytes, as: UTF8.self)
    }

    static func isPrintableKey(_ s: String) -> Bool {
        let u = Array(s.utf8)
        return u.count == 4 && u.allSatisfy { $0 >= 0x20 && $0 < 0x7f }
    }
}

// MARK: - Kernel ABI structs (must be exactly 80 bytes)

struct SMCKeyData {
    typealias Bytes = (UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                       UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                       UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                       UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8)
    struct Vers { var major: UInt8 = 0; var minor: UInt8 = 0; var build: UInt8 = 0; var reserved: UInt8 = 0; var release: UInt16 = 0 }
    struct PLimitData { var version: UInt16 = 0; var length: UInt16 = 0; var cpuPLimit: UInt32 = 0; var gpuPLimit: UInt32 = 0; var memPLimit: UInt32 = 0 }
    struct KeyInfoData { var dataSize: UInt32 = 0; var dataType: UInt32 = 0; var dataAttributes: UInt8 = 0 }

    var key: UInt32 = 0
    var vers = Vers()
    var pLimitData = PLimitData()
    var keyInfo = KeyInfoData()
    // Swift packs the next field right after KeyInfoData's 9-byte size, while C
    // pads it to 12. This field restores the C layout.
    var padding: UInt16 = 0
    var result: UInt8 = 0
    var status: UInt8 = 0
    var data8: UInt8 = 0
    var data32: UInt32 = 0
    var bytes: Bytes = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
}

// MARK: - Value decoding

public enum SMCDecoder {
    /// Decodes SMC values. Returns nil for unknown types or malformed lengths.
    public static func decode(type: String, bytes b: [UInt8]) -> Double? {
        switch type {
        case "ui8 " where b.count >= 1: return Double(b[0])
        case "ui16" where b.count >= 2: return Double(UInt16(b[0]) << 8 | UInt16(b[1]))
        case "ui32" where b.count >= 4:
            return Double(UInt32(b[0]) << 24 | UInt32(b[1]) << 16 | UInt32(b[2]) << 8 | UInt32(b[3]))
        case "si8 " where b.count >= 1: return Double(Int8(bitPattern: b[0]))
        case "si16" where b.count >= 2: return Double(Int16(bitPattern: UInt16(b[0]) << 8 | UInt16(b[1])))
        case "flt " where b.count >= 4:
            let bits = UInt32(b[0]) | UInt32(b[1]) << 8 | UInt32(b[2]) << 16 | UInt32(b[3]) << 24
            let f = Double(Float(bitPattern: bits))
            return f.isFinite ? f : nil
        default:
            break
        }
        // Fixed point: "fpXY" (unsigned) and "spXY" (signed), where Y (hex) is
        // the number of fractional bits, e.g. fpe2 = 14.2, sp78 = 7.8.
        guard b.count >= 2, type.count == 4 else { return nil }
        let chars = Array(type)
        guard (chars[0] == "f" || chars[0] == "s"), chars[1] == "p",
              let frac = Int(String(chars[3]), radix: 16) else { return nil }
        let raw = UInt16(b[0]) << 8 | UInt16(b[1])
        let divisor = Double(1 << frac)
        return chars[0] == "s" ? Double(Int16(bitPattern: raw)) / divisor : Double(raw) / divisor
    }
}
