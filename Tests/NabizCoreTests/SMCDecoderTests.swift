import XCTest
@testable import NabizCore

final class SMCDecoderTests: XCTestCase {
    func testStructLayoutMatchesKernelABI() {
        XCTAssertEqual(MemoryLayout<SMCKeyData>.stride, 80)
        XCTAssertEqual(MemoryLayout<SMCKeyData>.offset(of: \SMCKeyData.result), 40)
        XCTAssertEqual(MemoryLayout<SMCKeyData>.offset(of: \SMCKeyData.data32), 44)
        XCTAssertEqual(MemoryLayout<SMCKeyData>.offset(of: \SMCKeyData.bytes), 48)
    }
    func testSP78() {
        XCTAssertEqual(SMCDecoder.decode(type: "sp78", bytes: [0x2D, 0x80]), 45.5)
        XCTAssertEqual(SMCDecoder.decode(type: "sp78", bytes: [0xFF, 0x00]), -1.0)
    }
    func testFPE2() {
        XCTAssertEqual(SMCDecoder.decode(type: "fpe2", bytes: [0x1F, 0x40]), 2000)
    }
    func testFloatLittleEndian() {
        let bits = Float(12.5).bitPattern
        let b = [UInt8(bits & 0xff), UInt8(bits >> 8 & 0xff), UInt8(bits >> 16 & 0xff), UInt8(bits >> 24)]
        XCTAssertEqual(SMCDecoder.decode(type: "flt ", bytes: b), 12.5)
    }
    func testMalformedInputIsRejected() {
        XCTAssertNil(SMCDecoder.decode(type: "sp78", bytes: [0x01]))
        XCTAssertNil(SMCDecoder.decode(type: "flt ", bytes: [0, 0]))
        XCTAssertNil(SMCDecoder.decode(type: "zzzz", bytes: [0, 0, 0, 0]))
        XCTAssertNil(SMCDecoder.decode(type: "", bytes: []))
    }
    func testFourCCRejectsBadKeys() {
        XCTAssertNil(SMC.fourCC("TC0"))
        XCTAssertNil(SMC.fourCC("TC0PX"))
        XCTAssertNil(SMC.fourCC("TÇ0P"))
        XCTAssertEqual(SMC.fourCC("TC0P"), 0x5443_3050)
    }
}
