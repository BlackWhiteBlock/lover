package com.lover.app.core.media

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class MediaPickIdentityTest {
    @Test
    fun `same photo matches by gallery source or content digest`() {
        val restored = MediaPickIdentity(source = "", digest = "abc")
        val pickedAgain = MediaPickIdentity(source = "content://photo/1", digest = "abc")
        val different = MediaPickIdentity(source = "content://photo/2", digest = "def")
        assertTrue(restored.matches(pickedAgain))
        assertTrue(pickedAgain.matches(MediaPickIdentity(source = "content://photo/1", digest = "changed")))
        assertFalse(restored.matches(different))
    }

    @Test
    fun `duplicate notice follows the added count`() {
        assertNull(duplicateMediaNotice(0))
        assertEquals("已过滤本次添加中重复的照片或视频（共1项）", duplicateMediaNotice(1))
        assertEquals("已过滤本次添加中重复的照片或视频（共2项）", duplicateMediaNotice(2))
    }
}
