import Foundation
import zlib

/// A bounded reader for the ordinary ZIP files used by a Menulet backup. It never extracts archive paths to disk.
/// Central-directory sizes are checked before allocation; every file is checked against its local header and CRC.
public struct BackupZIP: Sendable {
    public enum Failure: Error { case invalid, unsupported, tooLarge }
    public static let maximumBytes = 256 * 1_024 * 1_024
    public struct Entry: Sendable {
        public let path: String
        public let size: Int
        fileprivate let compressedSize: Int
        fileprivate let method: UInt16
        fileprivate let crc: UInt32
        fileprivate let offset: Int
    }
    public let entries: [Entry]
    private let bytes: Data
    private let directoryOffset: Int

    public init(data source: Data) throws {
        let data = source.startIndex == 0 ? source : Data(source)
        guard data.count <= Self.maximumBytes else { throw Failure.tooLarge }
        guard data.count >= 22 else { throw Failure.invalid }
        var end: Int?
        for offset in stride(from: data.count - 22, through: max(0, data.count - 65_557), by: -1) {
            if data.u32(offset) == 0x06054b50, offset + 22 + Int(data.u16(offset + 20)) == data.count { end = offset; break }
        }
        guard let end, data.u16(end + 4) == 0, data.u16(end + 6) == 0,
              data.u16(end + 8) == data.u16(end + 10) else { throw Failure.invalid }
        let count = Int(data.u16(end + 10)), start = Int(data.u32(end + 16)), length = Int(data.u32(end + 12))
        guard count < 10_000, start <= end, length == end - start else { throw Failure.tooLarge }
        var cursor = start, total = 0, paths = Set<String>(), result: [Entry] = []
        for _ in 0..<count {
            guard cursor + 46 <= end, data.u32(cursor) == 0x02014b50 else { throw Failure.invalid }
            let flags = data.u16(cursor + 8), method = data.u16(cursor + 10)
            guard flags & 0x2041 == 0, method == 0 || method == 8, data.u16(cursor + 34) == 0 else { throw Failure.unsupported }
            let compressed = Int(data.u32(cursor + 20)), size = Int(data.u32(cursor + 24))
            let nameLength = Int(data.u16(cursor + 28)), extra = Int(data.u16(cursor + 30)), comment = Int(data.u16(cursor + 32))
            let next = cursor + 46 + nameLength + extra + comment
            guard next <= end, nameLength > 0, nameLength <= 1_024,
                  let path = String(data: data.subdata(in: cursor + 46..<cursor + 46 + nameLength), encoding: .utf8),
                  Self.safePath(path), paths.insert(path).inserted else { throw Failure.invalid }
            // Unix symlinks and other special files must never masquerade as backup images.
            let unixType = (data.u32(cursor + 38) >> 16) & 0xf000
            guard unixType == 0 || unixType == 0x8000 || unixType == 0x4000 else { throw Failure.unsupported }
            guard size <= Self.maximumBytes - total, compressed <= Self.maximumBytes else { throw Failure.tooLarge }
            total += size
            let offset = Int(data.u32(cursor + 42))
            guard offset + 30 <= start, data.u32(offset) == 0x04034b50,
                  data.u16(offset + 6) == flags, data.u16(offset + 8) == method else { throw Failure.invalid }
            let localLength = Int(data.u16(offset + 26)), localExtra = Int(data.u16(offset + 28))
            let payload = offset + 30 + localLength + localExtra
            guard localLength == nameLength, payload <= start, compressed <= start - payload,
                  data.subdata(in: offset + 30..<offset + 30 + localLength) == Data(path.utf8) else { throw Failure.invalid }
            if !path.hasSuffix("/") {
                result.append(.init(path: path, size: size, compressedSize: compressed, method: method,
                                    crc: data.u32(cursor + 16), offset: payload))
            } else if size != 0 { throw Failure.invalid }
            cursor = next
        }
        guard cursor == end else { throw Failure.invalid }
        bytes = data; entries = result; directoryOffset = start
    }

    public static func safePath(_ path: String) -> Bool {
        guard !path.isEmpty, !path.hasPrefix("/"), !path.contains("\\"), !path.contains(":"), !path.contains("\0") else { return false }
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        return parts.enumerated().allSatisfy { index, part in
            part != "." && part != ".." && (!part.isEmpty || index == parts.count - 1)
        }
    }

    public func read(_ entry: Entry, limit: Int) throws -> Data {
        guard entry.size <= limit else { throw Failure.tooLarge }
        guard entry.offset <= directoryOffset, entry.compressedSize <= directoryOffset - entry.offset else { throw Failure.invalid }
        try Task.checkCancellation()
        let compressed = bytes.subdata(in: entry.offset..<entry.offset + entry.compressedSize)
        let output: Data
        if entry.method == 0 {
            guard compressed.count == entry.size else { throw Failure.invalid }
            output = compressed
        } else {
            var decoded = Data(count: max(1, entry.size))
            var stream = z_stream()
            guard inflateInit2_(&stream, -MAX_WBITS, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else { throw Failure.invalid }
            defer { inflateEnd(&stream) }
            let status = compressed.withUnsafeBytes { input in
                decoded.withUnsafeMutableBytes { destination in
                    stream.next_in = UnsafeMutablePointer(mutating: input.bindMemory(to: Bytef.self).baseAddress)
                    stream.avail_in = uInt(compressed.count)
                    stream.next_out = destination.bindMemory(to: Bytef.self).baseAddress
                    stream.avail_out = uInt(destination.count)
                    return inflate(&stream, Z_FINISH)
                }
            }
            guard status == Z_STREAM_END, stream.total_out == entry.size, stream.total_in == compressed.count else { throw Failure.invalid }
            output = decoded.prefix(entry.size)
        }
        let checksum = output.withUnsafeBytes { crc32(0, $0.bindMemory(to: Bytef.self).baseAddress, uInt($0.count)) }
        guard UInt32(checksum) == entry.crc else { throw Failure.invalid }
        return output
    }
}

private extension Data {
    func u16(_ offset: Int) -> UInt16 { UInt16(self[offset]) | UInt16(self[offset + 1]) << 8 }
    func u32(_ offset: Int) -> UInt32 { UInt32(u16(offset)) | UInt32(u16(offset + 2)) << 16 }
}
