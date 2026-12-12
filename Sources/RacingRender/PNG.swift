import Foundation

/// Simple PNG writer (no dependencies): zlib stream with stored deflate blocks.
public enum PNG {
    public static func write(path: String, width: Int, height: Int, rgb: [UInt8]) {
        var raw = [UInt8]()
        raw.reserveCapacity((width * 3 + 1) * height)
        for y in 0..<height {
            raw.append(0)
            raw.append(contentsOf: rgb[(y * width * 3)..<((y + 1) * width * 3)])
        }

        var z = [UInt8]()
        z.append(0x78)
        z.append(0x01)
        var offset = 0
        while offset < raw.count {
            let chunk = min(65535, raw.count - offset)
            let final: UInt8 = (offset + chunk >= raw.count) ? 1 : 0
            z.append(final)
            z.append(UInt8(chunk & 0xFF))
            z.append(UInt8((chunk >> 8) & 0xFF))
            let nlen = ~chunk & 0xFFFF
            z.append(UInt8(nlen & 0xFF))
            z.append(UInt8((nlen >> 8) & 0xFF))
            z.append(contentsOf: raw[offset..<(offset + chunk)])
            offset += chunk
        }
        z.append(contentsOf: adler32(raw))

        var png = [UInt8]([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        var ihdr = [UInt8]()
        appendBE(&ihdr, UInt32(width))
        appendBE(&ihdr, UInt32(height))
        ihdr.append(contentsOf: [8, 2, 0, 0, 0])
        png.append(contentsOf: chunk("IHDR", ihdr))
        png.append(contentsOf: chunk("IDAT", z))
        png.append(contentsOf: chunk("IEND", []))
        _ = FileManager.default.createFile(atPath: path, contents: Data(png))
    }

    static func appendBE(_ out: inout [UInt8], _ v: UInt32) {
        out.append(UInt8((v >> 24) & 0xFF))
        out.append(UInt8((v >> 16) & 0xFF))
        out.append(UInt8((v >> 8) & 0xFF))
        out.append(UInt8(v & 0xFF))
    }

    static func chunk(_ tag: String, _ data: [UInt8]) -> [UInt8] {
        var out = [UInt8]()
        appendBE(&out, UInt32(data.count))
        let tagBytes = Array(tag.utf8)
        out.append(contentsOf: tagBytes)
        out.append(contentsOf: data)
        var crc: UInt32 = 0xFFFFFFFF
        for b in tagBytes + data {
            crc ^= UInt32(b)
            for _ in 0..<8 {
                crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xEDB88320 : crc >> 1
            }
        }
        appendBE(&out, crc ^ 0xFFFFFFFF)
        return out
    }

    static func adler32(_ data: [UInt8]) -> [UInt8] {
        var a: UInt32 = 1, b: UInt32 = 0
        for byte in data {
            a = (a + UInt32(byte)) % 65521
            b = (b + a) % 65521
        }
        return [UInt8((b >> 8) & 0xFF), UInt8(b & 0xFF), UInt8((a >> 8) & 0xFF), UInt8(a & 0xFF)]
    }
}
