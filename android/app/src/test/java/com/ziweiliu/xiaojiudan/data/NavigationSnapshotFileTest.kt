package com.ziweiliu.xiaojiudan.data

import kotlinx.coroutines.CancellationException
import org.junit.Assert.*
import org.junit.Test
import java.io.IOException
import java.nio.file.Files
import java.util.UUID
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

class NavigationSnapshotFileTest {
    @Test fun cancellationFailureAndStaleWritesLeaveTheCommittedPayloadIntact() {
        val directory = Files.createTempDirectory("navigation-snapshots-").toFile()
        try {
            val file = NavigationSnapshotFile(directory, UUID.randomUUID().toString())
            val original = "original history".toByteArray()
            file.write(original, 1)
            for (failure in listOf(IOException("disk failure"), CancellationException("cancelled"))) {
                var checks = 0
                try {
                    file.write(ByteArray(100_000), 2) { if (++checks == 3) throw failure }
                    fail("Expected write to fail")
                } catch (error: Exception) { assertSame(failure, error) }
                assertArrayEquals(original, file.read())
                assertFalse(directory.listFiles()!!.any { it.name.endsWith(".pending") })
            }
            file.request(4)
            assertFalse(file.write("outdated".toByteArray(), 3))
            assertTrue(file.write("newest".toByteArray(), 4))
            assertFalse(file.write("late".toByteArray(), 2))
            assertEquals("newest", file.read()!!.toString(Charsets.UTF_8))
            val started = CountDownLatch(1)
            val release = CountDownLatch(1)
            val workers = Executors.newFixedThreadPool(2)
            try {
                val obsolete = workers.submit<Boolean> {
                    var checks = 0
                    file.write(ByteArray(100_000), 5) {
                        if (++checks == 3) { started.countDown(); check(release.await(5, TimeUnit.SECONDS)) }
                    }
                }
                assertTrue(started.await(5, TimeUnit.SECONDS))
                // A new request can run while disk IO is blocked, and makes that write stale.
                workers.submit { file.request(6) }.get(1, TimeUnit.SECONDS)
                release.countDown()
                assertFalse(obsolete.get(5, TimeUnit.SECONDS))
                assertEquals("newest", file.read()!!.toString(Charsets.UTF_8))
                assertTrue(file.write("latest request".toByteArray(), 6))
            } finally { release.countDown(); workers.shutdownNow() }
        } finally { directory.deleteRecursively() }
    }

    @Test fun clearingRevokesWritersSoLateLifecycleFlushCannotResurrectHistory() {
        val directory = Files.createTempDirectory("navigation-snapshots-").toFile()
        try {
            val file = NavigationSnapshotFile(directory, UUID.randomUUID().toString())
            file.write("private history".toByteArray(), 1)
            NavigationSnapshotFile.clearAll(directory)
            assertTrue(file.invalidated)
            try { file.write("late private history".toByteArray(), 2); fail("Old writer must be revoked") }
            catch (_: IOException) { }
            assertFalse(directory.exists())
            val fresh = NavigationSnapshotFile(directory, UUID.randomUUID().toString())
            fresh.write("new session".toByteArray(), 0)
            assertEquals("new session", fresh.read()!!.toString(Charsets.UTF_8))
        } finally { directory.deleteRecursively() }
    }
}
