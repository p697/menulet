import Foundation
import Testing
import zlib
@testable import Engine

@Suite struct BackupZIPTests {
    @Test func readsTheSystemZIPWriterUsedByExports() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "Menulet-ZIP-Test-" + UUID().uuidString)
        let folder = root.appending(path: "Menulet-2026-10-12")
        try FileManager.default.createDirectory(at: folder.appending(path: "photos"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let content = Data("{\"schemaVersion\":1}".utf8)
        try content.write(to: folder.appending(path: "data.json"))
        var coordination: NSError?, archive: BackupZIP?
        var reading: Error?
        NSFileCoordinator().coordinate(readingItemAt: folder, options: .forUploading, error: &coordination) { url in
            do { archive = try BackupZIP(data: Data(contentsOf: url)) } catch { reading = error }
        }
        if let error = coordination ?? reading { throw error }
        let zip = try #require(archive)
        let entry = try #require(zip.entries.first { $0.path.hasSuffix("data.json") })
        #expect(try zip.read(entry, limit: 1_024) == content)
    }

    @Test func readsStoredAndDeflatedFiles() throws {
        for compressed in [false, true] {
            let bytes = try zip(path: "Menulet-2026-10-12/data.json", content: Data("{\"schemaVersion\":1}".utf8), compressed: compressed)
            let archive = try BackupZIP(data: bytes)
            let entry = try #require(archive.entries.first)
            #expect(try archive.read(entry, limit: 1_024) == Data("{\"schemaVersion\":1}".utf8))
            let sliced = (Data([0]) + bytes).dropFirst()
            let sliceArchive = try BackupZIP(data: sliced)
            #expect(try sliceArchive.read(#require(sliceArchive.entries.first), limit: 1_024) == Data("{\"schemaVersion\":1}".utf8))
        }
    }

    @Test(arguments: ["../data.json", "/data.json", "root/../data.json", "root//data.json", "root\\data.json", "C:/data.json", "root/./data.json"])
    func rejectsUnsafePaths(_ path: String) throws {
        #expect(throws: BackupZIP.Failure.self) { try BackupZIP(data: zip(path: path, content: Data())) }
    }

    @Test func rejectsCorruptionBeforeHandingOverData() throws {
        var bytes = try zip(path: "data.json", content: Data("original".utf8))
        bytes[30 + "data.json".utf8.count] ^= 1
        let archive = try BackupZIP(data: bytes)
        #expect(throws: BackupZIP.Failure.self) { try archive.read(#require(archive.entries.first), limit: 1_024) }
    }

    @Test func checksSizeBeforeAllocating() throws {
        let archive = try BackupZIP(data: zip(path: "data.json", content: Data(repeating: 65, count: 2_000), compressed: true))
        #expect(throws: BackupZIP.Failure.self) { try archive.read(#require(archive.entries.first), limit: 100) }
        var bytes = try zip(path: "data.json", content: Data())
        let central = 30 + "data.json".utf8.count
        bytes.replaceSubrange(central + 24..<central + 28, with: little(UInt32(BackupZIP.maximumBytes + 1)))
        #expect(throws: BackupZIP.Failure.self) { try BackupZIP(data: bytes) }
    }

    @Test func rejectsSymlinksEncryptionAndTruncation() throws {
        let original = try zip(path: "data.json", content: Data())
        let central = 30 + "data.json".utf8.count
        var link = original
        link.replaceSubrange(central + 38..<central + 42, with: little(UInt32(0xa000 << 16)))
        #expect(throws: BackupZIP.Failure.self) { try BackupZIP(data: link) }
        var encrypted = original
        encrypted[central + 8] = 1
        #expect(throws: BackupZIP.Failure.self) { try BackupZIP(data: encrypted) }
        for count in [0, 10, 22, original.count - 1] {
            #expect(throws: BackupZIP.Failure.self) { try BackupZIP(data: original.prefix(count)) }
        }
    }

    @Test func rejectsMismatchedLocalFileName() throws {
        var bytes = try zip(path: "data.json", content: Data())
        bytes[30] = 120
        #expect(throws: BackupZIP.Failure.self) { try BackupZIP(data: bytes) }
    }

    private func little<T: FixedWidthInteger>(_ value: T) -> Data {
        withUnsafeBytes(of: value.littleEndian) { Data($0) }
    }

    /// Small deterministic fixtures, including raw DEFLATE as specified by ZIP.
    private func zip(path: String, content: Data, compressed: Bool = false) throws -> Data {
        let payload: Data
        if compressed {
            var stream = z_stream(), output = Data(count: content.count + 128)
            #expect(deflateInit2_(&stream, Z_DEFAULT_COMPRESSION, Z_DEFLATED, -MAX_WBITS, 8, Z_DEFAULT_STRATEGY,
                                 ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK)
            defer { deflateEnd(&stream) }
            let status = content.withUnsafeBytes { input in
                output.withUnsafeMutableBytes { destination in
                    stream.next_in = UnsafeMutablePointer(mutating: input.bindMemory(to: Bytef.self).baseAddress)
                    stream.avail_in = uInt(input.count)
                    stream.next_out = destination.bindMemory(to: Bytef.self).baseAddress
                    stream.avail_out = uInt(destination.count)
                    return deflate(&stream, Z_FINISH)
                }
            }
            #expect(status == Z_STREAM_END)
            payload = output.prefix(Int(stream.total_out))
        } else { payload = content }
        let crc = content.withUnsafeBytes { UInt32(crc32(0, $0.bindMemory(to: Bytef.self).baseAddress, uInt($0.count))) }
        let name = Data(path.utf8), method: UInt16 = compressed ? 8 : 0
        var local = Data()
        local += little(UInt32(0x04034b50)); local += little(UInt16(20)); local += little(UInt16(0)); local += little(method)
        local += little(UInt32(0)); local += little(crc); local += little(UInt32(payload.count)); local += little(UInt32(content.count))
        local += little(UInt16(name.count)); local += little(UInt16(0)); local += name; local += payload
        var directory = Data()
        directory += little(UInt32(0x02014b50)); directory += little(UInt16(20)); directory += little(UInt16(20))
        directory += little(UInt16(0)); directory += little(method); directory += little(UInt32(0)); directory += little(crc)
        directory += little(UInt32(payload.count)); directory += little(UInt32(content.count)); directory += little(UInt16(name.count))
        directory += little(UInt16(0)); directory += little(UInt16(0)); directory += little(UInt16(0)); directory += little(UInt16(0))
        directory += little(UInt32(0)); directory += little(UInt32(0)); directory += name
        var end = Data()
        end += little(UInt32(0x06054b50)); end += little(UInt16(0)); end += little(UInt16(0)); end += little(UInt16(1)); end += little(UInt16(1))
        end += little(UInt32(directory.count)); end += little(UInt32(local.count)); end += little(UInt16(0))
        return local + directory + end
    }
}
