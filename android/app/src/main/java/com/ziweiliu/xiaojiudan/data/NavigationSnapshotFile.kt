package com.ziweiliu.xiaojiudan.data

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import java.io.File
import java.io.FileOutputStream
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.util.UUID
import java.util.concurrent.atomic.AtomicLong

/** Small Bundle tokens refer to bounded private files; older asynchronous writes cannot win. */
internal class NavigationSnapshotFile(directory: File, token: String) {
    private val directory = directory.canonicalFile
    private val shared = shared(this.directory)
    private val generation = shared.changes.value
    private val file: File
    private val requested = AtomicLong(-1L)
    private val committed = AtomicLong(-1L)
    @Volatile private var closed = false

    init {
        require(UUID.fromString(token).toString().equals(token, true))
        file = File(this.directory, "$token.json")
    }

    val changes: StateFlow<Long> get() = shared.changes
    val invalidated: Boolean get() = shared.changes.value != generation

    // Called from the UI: reserving a newer version must never wait for an ongoing disk write.
    fun request(version: Long) { requested.updateAndGet { maxOf(it, version) } }
    fun needsWrite(version: Long): Boolean = !closed && !invalidated && version > committed.get()

    fun read(): ByteArray? = synchronized(shared) {
        checkCurrent()
        if (!file.exists()) return@synchronized null
        if (!file.isFile || file.length() > MAX_FILE_BYTES) throw IOException("Navigation snapshot is too large or unreadable")
        file.inputStream().use { stream ->
            val output = ByteArrayOutputStream()
            val buffer = ByteArray(32 * 1024)
            while (true) {
                val count = stream.read(buffer)
                if (count < 0) break
                if (output.size().toLong() + count > MAX_FILE_BYTES) throw IOException("Navigation snapshot is too large")
                output.write(buffer, 0, count)
            }
            committed.updateAndGet { maxOf(it, 0L) }
            output.toByteArray()
        }
    }

    fun write(bytes: ByteArray, version: Long, checkCancellation: () -> Unit = {}): Boolean = synchronized(shared) {
        checkCurrent()
        if (version < requested.get() || version <= committed.get()) return@synchronized false
        if (bytes.size > MAX_FILE_BYTES) throw IOException("Navigation snapshot is too large")
        checkCancellation()
        if (!directory.isDirectory && !directory.mkdirs()) throw IOException("Cannot create navigation snapshot directory")
        val partial = File(directory, "${file.name}.pending")
        val entries = directory.listFiles() ?: throw IOException("Cannot inspect navigation snapshot directory")
        val occupied = entries.filterNot { it == partial }.sumOf { it.length() + ENTRY_OVERHEAD }
        if (occupied + bytes.size + ENTRY_OVERHEAD > MAX_DIRECTORY_BYTES) throw IOException("Navigation snapshot storage is full")
        try {
            FileOutputStream(partial).use { output ->
                var offset = 0
                while (offset < bytes.size) {
                    checkCancellation()
                    val length = minOf(32 * 1024, bytes.size - offset)
                    output.write(bytes, offset, length)
                    offset += length
                }
                output.fd.sync()
            }
            checkCancellation()
            if (version < requested.get()) return@synchronized false
            Files.move(partial.toPath(), file.toPath(), StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING)
            committed.set(version)
            requested.updateAndGet { maxOf(it, version) }
            true
        } finally { partial.delete() }
    }

    /** A damaged read is never deleted by abandoning navigation. Explicit clear-data owns deletion. */
    fun close(deleteReadableFile: Boolean = false) = synchronized(shared) {
        closed = true
        if (deleteReadableFile && !invalidated) file.delete()
    }

    private fun checkCurrent() {
        if (closed || invalidated) throw IOException("Navigation snapshot writer is no longer active")
    }

    companion object {
        // A valid archive is at most 16 MiB JSON. Five independent full snapshots fit here.
        const val MAX_FILE_BYTES = 96 * 1024 * 1024
        private const val MAX_DIRECTORY_BYTES = 384L * 1024 * 1024
        private const val ENTRY_OVERHEAD = 4096L
        private class DirectoryState { val changes = MutableStateFlow(0L) }
        private val directories = mutableMapOf<String, DirectoryState>()
        @Synchronized private fun shared(directory: File) = directories.getOrPut(directory.path) { DirectoryState() }

        fun clearAll(directory: File) {
            val canonical = directory.canonicalFile
            val shared = shared(canonical)
            synchronized(shared) {
                // Revoke old writers before deleting; a late lifecycle flush cannot recreate data.
                shared.changes.value++
                if (canonical.exists() && !canonical.deleteRecursively()) throw IOException("Cannot clear navigation snapshots")
            }
        }
    }
}
