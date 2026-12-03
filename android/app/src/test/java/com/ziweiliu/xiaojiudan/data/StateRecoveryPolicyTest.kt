package com.ziweiliu.xiaojiudan.data

import org.junit.Assert.*
import org.junit.Test

class StateRecoveryPolicyTest {
    private val first = JournalEntry(title = "First", note = "Original note")
    private val second = JournalEntry(title = "Second")
    private val state = AppState(journal = listOf(first, second), favorites = listOf(FavoriteRecord("gin_tonic")))

    @Test fun settingsAndStrictDeletionCanRepairExistingState() {
        assertTrue(StateRecoveryPolicy.permits(state, state.copy(settings = state.settings.copy(language = "en"))))
        assertTrue(StateRecoveryPolicy.permits(state, state.copy(journal = listOf(first))))
        assertTrue(StateRecoveryPolicy.permits(state, state.copy(journal = emptyList(), favorites = emptyList())))
    }
    @Test fun deletingOneRecordDoesNotPermitGrowingOrReplacingAnother() {
        assertFalse(StateRecoveryPolicy.permits(state, state.copy(journal = listOf(first.copy(note = "More content".repeat(100))))))
        assertFalse(StateRecoveryPolicy.permits(state, state.copy(journal = listOf(first.copy(title = "Changed")))))
        assertFalse(StateRecoveryPolicy.permits(state, state.copy(favorites = listOf(FavoriteRecord("new")))))
        assertFalse(StateRecoveryPolicy.permits(state, state.copy(settings = state.settings.copy(language = "x".repeat(1_000)))))
    }
    @Test fun photoReferenceRemovalIsAllowedButReplacementIsNotARecoveryBypass() {
        val photographed = first.copy(photo = "photos/${first.id}.jpg")
        val original = state.copy(journal = listOf(photographed))
        assertTrue(StateRecoveryPolicy.permits(original, original.copy(journal = listOf(first))))
        assertFalse(StateRecoveryPolicy.permits(original, original.copy(journal = listOf(photographed.copy(photoRevision = java.util.UUID.randomUUID().toString())))))
    }
}
