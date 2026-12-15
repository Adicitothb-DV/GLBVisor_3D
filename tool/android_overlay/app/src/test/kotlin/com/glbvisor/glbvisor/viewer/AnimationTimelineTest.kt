package com.glbvisor.glbvisor.viewer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class AnimationTimelineTest {
    @Test
    fun seekClampsToAnimationBounds() {
        val timeline = AnimationTimeline()
        timeline.selectDuration(4f)

        assertEquals(0f, timeline.seek(-1f), 0f)
        assertEquals(4f, timeline.seek(9f), 0f)
        assertEquals(4f, timeline.timeSeconds, 0f)
    }

    @Test
    fun speedScalesElapsedTimeAndRejectsUnsupportedRates() {
        val timeline = AnimationTimeline()
        timeline.selectDuration(10f)
        timeline.setSpeed(2f)
        assertTrue(timeline.play())

        timeline.advance(1.5f)

        assertEquals(3f, timeline.timeSeconds, 0f)
        assertEquals(2f, timeline.speed, 0f)
        assertFalse(runCatching { timeline.setSpeed(1.5f) }.isSuccess)
    }

    @Test
    fun loopingWrapsAndNonLoopingStopsAtTheLastFrame() {
        val timeline = AnimationTimeline()
        timeline.selectDuration(2f)
        timeline.setLoop(true)
        assertTrue(timeline.play())

        timeline.advance(2.5f)

        assertEquals(0.5f, timeline.timeSeconds, 0f)
        assertTrue(timeline.isPlaying)

        timeline.setLoop(false)
        timeline.advance(2f)

        assertEquals(2f, timeline.timeSeconds, 0f)
        assertFalse(timeline.isPlaying)
    }

    @Test
    fun playAtEndStartsOverAndZeroDurationDoesNotSchedulePlayback() {
        val timeline = AnimationTimeline()
        timeline.selectDuration(1f)
        timeline.play()
        timeline.advance(1f)

        assertTrue(timeline.play())
        assertEquals(0f, timeline.timeSeconds, 0f)

        timeline.selectDuration(0f)
        assertFalse(timeline.play())
        assertFalse(timeline.isPlaying)
    }
}
