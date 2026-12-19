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
        assertEquals("这张照片或视频已经添加过了", duplicateMediaNotice(1))
        assertEquals("有 2 项已经添加过，没有重复加入", duplicateMediaNotice(2))
    }
}
