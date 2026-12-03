package com.ziweiliu.xiaojiudan.data

import kotlinx.serialization.encodeToString
import java.io.*
import java.nio.ByteBuffer
import java.nio.charset.CodingErrorAction
import java.util.UUID
import java.util.concurrent.CancellationException
import java.util.zip.CRC32
import java.util.zip.ZipEntry
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream

class PreparedImport internal constructor(internal val archive: BackupArchive, internal val directory: File,
    internal val photoFiles: Map<String, File>, val missingPhotos: Int) : AutoCloseable {
    val id: String = directory.name
    val counts: ImportCounts = ImportCounts.of(archive.toState(), photoFiles.size)
    val exportedAt: String get() = archive.exportedAt
    val app: String get() = archive.app
    private var closed = false
    private var leases = 0
    /** A departing preview may close its ownership while a confirmed merge still reads photos. */
    @Synchronized internal fun retain(): AutoCloseable {
        ensureBackup(!closed)
        leases++
        var released = false
        return AutoCloseable {
            synchronized(this) {
                if (!released) {
                    released = true
                    leases--
                    if (closed && leases == 0) directory.deleteRecursively()
                }
            }
        }
    }
    @Synchronized override fun close() {
        if (!closed) { closed = true; if (leases == 0) directory.deleteRecursively() }
    }
}

/** Never uses ZIP entry paths as filesystem destinations. Files belong to one disposable preparation. */
object BackupCodec {
    private val discard = object : OutputStream() {
        override fun write(value: Int) { }
        override fun write(bytes: ByteArray, offset: Int, length: Int) { }
    }
    fun prepare(input: InputStream, temporaryRoot: File, validatePhoto: (File) -> Unit, checkActive: () -> Unit = {}): PreparedImport {
        val directory = File(temporaryRoot, "restore-${UUID.randomUUID()}")
        ensureBackup(directory.mkdirs())
        try {
            checkActive()
            val source = File(directory, "input")
            source.outputStream().use { output -> input.use { copyBounded(it, output, BackupValidation.MAX_BYTES, checkActive = checkActive) } }
            val magic = source.inputStream().use { it.read() == 0x50 && it.read() == 0x4b }
            val photos = linkedMapOf<String, File>(); var missing = 0
            val archive: BackupArchive
            if (magic) {
                BoundedZip(source, checkActive).use { zip ->
                    val candidates = zip.entries.filter { !it.isDirectory && (it.name == "data.json" || it.name.endsWith("/data.json")) }
                    ensureBackup(candidates.size == 1)
                    val json = candidates.single(); val prefix = json.name.removeSuffix("data.json")
                    ensureBackup(prefix.isEmpty() || prefix.dropLast(1).split('/').size == 1)
                    val bytes = ByteArrayOutputStream()
                    zip.read(json, bytes, BackupValidation.MAX_JSON_BYTES)
                    archive = BackupValidation.decode(bytes.toByteArray())
                    checkActive()
                    val byName = zip.entries.associateBy { it.name }
                    archive.journal.forEach { row ->
                        checkActive()
                        row.photo?.let { path ->
                            val entry = byName[prefix + path] ?: throw BackupException(BackupFailure.MISSING_PHOTO)
                            val target = File(directory, "${row.id.uppercase()}.photo")
                            target.outputStream().use { zip.read(entry, it, BackupValidation.MAX_PHOTO_BYTES) }
                            validatePhoto(target)
                            checkActive()
                            photos[row.id.uppercase()] = target
                        }
                    }
                }
            } else {
                ensureBackup(source.length() <= BackupValidation.MAX_JSON_BYTES, BackupFailure.TOO_LARGE)
                archive = BackupValidation.decode(source.readBytes())
                checkActive()
                missing = archive.journal.count { it.photo != null }
            }
            source.delete()
            checkActive()
            return PreparedImport(archive, directory, photos, missing)
        } catch (error: Throwable) {
            directory.deleteRecursively()
            if (error is CancellationException) throw error
            if (error is BackupException) throw error
            if (error is Exception) throw BackupException(BackupFailure.INVALID, error)
            throw error
        } finally { runCatching { input.close() } }
    }

    /** Checks both expanded bytes and the exact ZIP footprint before a database mutation commits. */
    internal fun validateExport(state: AppState, photoFile: (JournalEntry) -> File?): ByteArray {
        val archive = BackupArchive.from(state)
        BackupValidation.validate(archive)
        val json = StorageJson.format.encodeToString(archive).toByteArray()
        ensureBackup(json.size <= BackupValidation.MAX_JSON_BYTES, BackupFailure.TOO_LARGE)
        val entries = state.journal.filter { it.photo != null }
        ensureBackup(entries.size + 1 < 10_000, BackupFailure.TOO_LARGE)
        var expanded = json.size.toLong()
        val counter = object : OutputStream() {
            var count = 0L
            override fun write(value: Int) { count++ }
            override fun write(bytes: ByteArray, offset: Int, length: Int) { count += length }
        }
        ZipOutputStream(counter).use { zip -> writeJSON(zip, json) }
        var archiveBytes = counter.count
        entries.forEach { row ->
            val source = photoFile(row) ?: throw BackupException(BackupFailure.MISSING_PHOTO)
            ensureBackup(source.isFile, BackupFailure.MISSING_PHOTO)
            val size = source.length()
            ensureBackup(size <= BackupValidation.MAX_PHOTO_BYTES, BackupFailure.TOO_LARGE)
            expanded += size
            // STORED photos have no data descriptor or extra fields: local header + central header.
            archiveBytes += size + 76 + 2 * row.photo!!.toByteArray().size
            ensureBackup(expanded <= BackupValidation.MAX_BYTES && archiveBytes <= BackupValidation.MAX_BYTES, BackupFailure.TOO_LARGE)
        }
        ensureBackup(archiveBytes <= BackupValidation.MAX_BYTES, BackupFailure.TOO_LARGE)
        return json
    }

    private fun writeJSON(zip: ZipOutputStream, json: ByteArray) {
        zip.putNextEntry(ZipEntry("data.json")); zip.write(json); zip.closeEntry()
    }

    fun write(state: AppState, output: OutputStream, photoFile: (JournalEntry) -> File?) {
        val json = validateExport(state, photoFile)
        ZipOutputStream(output).use { zip ->
            writeJSON(zip, json)
            state.journal.forEach { row ->
                row.photo?.let { path ->
                    val source = photoFile(row) ?: throw BackupException(BackupFailure.MISSING_PHOTO)
                    val checksum = CRC32()
                    source.inputStream().use { copyBounded(it, discard, BackupValidation.MAX_PHOTO_BYTES, checksum) }
                    zip.putNextEntry(ZipEntry(path).apply {
                        method = ZipEntry.STORED; size = source.length(); compressedSize = size; crc = checksum.value
                    })
                    source.inputStream().use { copyBounded(it, zip, BackupValidation.MAX_PHOTO_BYTES) }
                    zip.closeEntry()
                }
            }
        }
    }

    internal fun copyBounded(input: InputStream, output: OutputStream, limit: Long, checksum: CRC32? = null,
        checkActive: () -> Unit = {}): Long {
        val buffer = ByteArray(32 * 1024); var count = 0L
        while (true) {
            checkActive()
            if (Thread.currentThread().isInterrupted) throw InterruptedIOException()
            val read = input.read(buffer); if (read < 0) break; if (read == 0) continue
            ensureBackup(read <= limit - count, BackupFailure.TOO_LARGE)
            count += read; checksum?.update(buffer, 0, read); output.write(buffer, 0, read)
        }
        return count
    }
}

/** Central/local header, entry size, path, flags, Unix type and CRC validation, matching the iOS reader. */
internal class BoundedZip(source: File, private val checkActive: () -> Unit = {}) : AutoCloseable {
    val entries: List<ZipEntry>
    private val zip: ZipFile
    init {
        validateHeaders(source)
        zip = ZipFile(source)
        entries = zip.entries().asSequence().toList()
    }
    fun read(entry: ZipEntry, output: OutputStream, limit: Long) {
        ensureBackup(entry.size in 0..limit, BackupFailure.TOO_LARGE)
        val crc = CRC32()
        val size = zip.getInputStream(entry).use { BackupCodec.copyBounded(it, output, minOf(limit, entry.size), crc, checkActive) }
        ensureBackup(size == entry.size && crc.value == entry.crc)
    }
    override fun close() = zip.close()

    private fun validateHeaders(source: File) {
        RandomAccessFile(source, "r").use { file ->
            val length = file.length(); ensureBackup(length in 22..BackupValidation.MAX_BYTES, BackupFailure.TOO_LARGE)
            val tailStart = maxOf(0L, length - 65_557); val tail = ByteArray((length - tailStart).toInt())
            file.seek(tailStart); file.readFully(tail)
            val endIndex = (tail.size - 22 downTo 0).firstOrNull { tail.u32(it) == 0x06054b50L && it + 22 + tail.u16(it + 20) == tail.size }
                ?: throw BackupException(BackupFailure.INVALID)
            val end = tailStart + endIndex
            ensureBackup(tail.u16(endIndex + 4) == 0 && tail.u16(endIndex + 6) == 0 && tail.u16(endIndex + 8) == tail.u16(endIndex + 10))
            val count = tail.u16(endIndex + 10); val start = tail.u32(endIndex + 16); val size = tail.u32(endIndex + 12)
            ensureBackup(count < 10_000, BackupFailure.TOO_LARGE)
            ensureBackup(start <= end && size == end - start)
            var cursor = start; var total = 0L; val paths = mutableSetOf<String>()
            repeat(count) {
                checkActive()
                ensureBackup(cursor + 46 <= end); file.seek(cursor); val header = ByteArray(46); file.readFully(header)
                ensureBackup(header.u32(0) == 0x02014b50L)
                val flags = header.u16(8); val method = header.u16(10)
                ensureBackup(flags and 0x2041 == 0 && method in setOf(0, 8) && header.u16(34) == 0, BackupFailure.UNSUPPORTED)
                val compressed = header.u32(20); val expanded = header.u32(24); val nameSize = header.u16(28)
                val next = cursor + 46 + nameSize + header.u16(30) + header.u16(32)
                ensureBackup(next <= end && nameSize in 1..1024)
                val nameBytes = ByteArray(nameSize); file.readFully(nameBytes)
                val name = Charsets.UTF_8.newDecoder().onMalformedInput(CodingErrorAction.REPORT).decode(ByteBuffer.wrap(nameBytes)).toString()
                ensureBackup(BackupValidation.safePath(name) && paths.add(name))
                val type = (header.u32(38) ushr 16) and 0xf000
                ensureBackup(type in setOf(0L, 0x8000L, 0x4000L), BackupFailure.UNSUPPORTED)
                ensureBackup(expanded <= BackupValidation.MAX_BYTES - total && compressed <= BackupValidation.MAX_BYTES, BackupFailure.TOO_LARGE); total += expanded
                val localOffset = header.u32(42); ensureBackup(localOffset + 30 <= start)
                file.seek(localOffset); val local = ByteArray(30); file.readFully(local)
                ensureBackup(local.u32(0) == 0x04034b50L && local.u16(6) == flags && local.u16(8) == method)
                val payload = localOffset + 30 + local.u16(26) + local.u16(28)
                ensureBackup(local.u16(26) == nameSize && payload <= start && compressed <= start - payload)
                val localName = ByteArray(nameSize); file.readFully(localName); ensureBackup(localName.contentEquals(nameBytes))
                ensureBackup(!name.endsWith('/') || expanded == 0L)
                cursor = next
            }
            ensureBackup(cursor == end)
        }
    }
    private fun ByteArray.u16(offset: Int) = (this[offset].toInt() and 255) or ((this[offset + 1].toInt() and 255) shl 8)
    private fun ByteArray.u32(offset: Int) = u16(offset).toLong() or (u16(offset + 2).toLong() shl 16)
}
