package com.lover.app.core.privacy

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class PrivacyConsentStoreTest {
    @Test
    fun `first launch needs the privacy prompt`() {
        assertTrue(PrivacyConsentStore.needsPrompt(acceptedVersion = 0, currentVersion = 1))
    }

    @Test
    fun `accepted current version skips the prompt`() {
        assertFalse(PrivacyConsentStore.needsPrompt(acceptedVersion = 1, currentVersion = 1))
    }

    @Test
    fun `newer policy version asks again`() {
        assertTrue(PrivacyConsentStore.needsPrompt(acceptedVersion = 1, currentVersion = 2))
    }
}
