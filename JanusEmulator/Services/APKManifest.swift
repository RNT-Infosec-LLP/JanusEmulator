import Foundation

/// Reads the package name from an APK's binary AndroidManifest.xml without the Android build-tools.
enum APKManifest {
    enum ParseError: Error { case noManifest, malformed }

    static func packageName(of apk: URL) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            try packageName(fromBinaryXML: try readEntry(apk: apk))
        }.value
    }

    /// `unzip -p` output must stay binary, so read it through a FileHandle rather than as a String.
    private static func readEntry(apk: URL) throws -> Data {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/unzip")
        process.arguments = ["-p", apk.path, "AndroidManifest.xml"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0, !data.isEmpty else { throw ParseError.noManifest }
        return data
    }

    // MARK: Android binary XML (AXML)

    private static let chunkStringPool: UInt16 = 0x0001
    private static let chunkStartElement: UInt16 = 0x0102
    private static let utf8Flag: UInt32 = 1 << 8

    static func packageName(fromBinaryXML data: Data) throws -> String {
        let b = [UInt8](data)
        func u16(_ o: Int) throws -> Int {
            guard o + 2 <= b.count else { throw ParseError.malformed }
            return Int(b[o]) | Int(b[o + 1]) << 8
        }
        func u32(_ o: Int) throws -> Int {
            guard o + 4 <= b.count else { throw ParseError.malformed }
            return Int(b[o]) | Int(b[o + 1]) << 8 | Int(b[o + 2]) << 16 | Int(b[o + 3]) << 24
        }

        guard try u16(0) == 0x0003 else { throw ParseError.malformed }
        var strings: [String] = []
        var offset = try u16(2) // XML header size

        while offset + 8 <= b.count {
            let type = try u16(offset)
            let headerSize = try u16(offset + 2)
            let size = try u32(offset + 4)
            guard size >= 8 else { throw ParseError.malformed }

            if type == Int(chunkStringPool) {
                strings = try readStringPool(b, at: offset, u16: u16, u32: u32)
            } else if type == Int(chunkStartElement) {
                let body = offset + headerSize
                let name = try u32(body + 4)
                if name < strings.count, strings[name] == "manifest" {
                    let attrStart = try u16(body + 8)
                    let attrSize = try u16(body + 10)
                    let attrCount = try u16(body + 12)
                    for i in 0..<attrCount {
                        let a = body + attrStart + i * attrSize
                        let attrName = try u32(a + 4)
                        let raw = try u32(a + 8)
                        if attrName < strings.count, strings[attrName] == "package", raw < strings.count {
                            return strings[raw]
                        }
                    }
                    throw ParseError.malformed
                }
            }
            offset += size
        }
        throw ParseError.malformed
    }

    private static func readStringPool(_ b: [UInt8], at chunk: Int,
                                       u16: (Int) throws -> Int, u32: (Int) throws -> Int) throws -> [String] {
        let headerSize = try u16(chunk + 2)
        let count = try u32(chunk + 8)
        let flags = try u32(chunk + 16)
        let stringsStart = try u32(chunk + 20)
        let isUTF8 = flags & Int(utf8Flag) != 0
        var result: [String] = []
        result.reserveCapacity(count)

        for i in 0..<count {
            var p = chunk + stringsStart + (try u32(chunk + headerSize + i * 4))
            if isUTF8 {
                // UTF-16 length (1–2 bytes), then UTF-8 byte length (1–2 bytes), then bytes.
                p += b[p] & 0x80 != 0 ? 2 : 1
                guard p < b.count else { throw ParseError.malformed }
                var len = Int(b[p])
                if len & 0x80 != 0 { len = (len & 0x7F) << 8 | Int(b[p + 1]); p += 2 } else { p += 1 }
                guard p + len <= b.count else { throw ParseError.malformed }
                result.append(String(decoding: b[p..<(p + len)], as: UTF8.self))
            } else {
                var len = try u16(p)
                if len & 0x8000 != 0 { len = (len & 0x7FFF) << 16 | (try u16(p + 2)); p += 4 } else { p += 2 }
                guard p + len * 2 <= b.count else { throw ParseError.malformed }
                var units: [UInt16] = []
                units.reserveCapacity(len)
                for j in 0..<len { units.append(UInt16(b[p + j * 2]) | UInt16(b[p + j * 2 + 1]) << 8) }
                result.append(String(decoding: units, as: UTF16.self))
            }
        }
        return result
    }
}
