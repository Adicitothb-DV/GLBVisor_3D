package com.glbvisor.glbvisor.viewer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PieceModelTest {
    @Test
    fun buildsRenderableAncestorsWithUniqueFallbackAndDuplicateNames() {
        val model = PieceModel.build(
            loadId = 12L,
            inputs = listOf(
                PieceInput(1, 0, "Assembly", false, null),
                PieceInput(2, 1, "Bolt", true, null),
                PieceInput(3, 1, "Bolt", true, null),
                PieceInput(4, 1, "Group", false, null),
                PieceInput(5, 4, null, true, null),
                PieceInput(6, 0, "Unused", false, null),
            ),
        )

        assertEquals(3, model.geometricPieceCount)
        assertEquals(
            listOf("Assembly", "Bolt", "Bolt (2)", "Group", "Pieza 1"),
            model.allPieces().map(Piece::name),
        )
        val parent = model.allPieces().first { it.name == "Group" }
        val child = model.allPieces().last()
        assertEquals(parent.id, child.parentId)
        assertEquals(2, child.depth)
        assertEquals("12:5", child.id)
        assertNull(model.pieceIdForEntity(6))
    }

    @Test
    fun visibilityPropagatesToAllGeometricDescendants() {
        val model = model()
        val assembly = model.allPieces().first { it.name == "Assembly" }
        val group = model.allPieces().first { it.name == "Group" }

        assertTrue(model.setVisible(group.id, false))
        assertFalse(model.isVisible(group.id))
        assertFalse(model.visibilityByEntity().getValue(5))
        assertTrue(model.visibilityByEntity().getValue(2))

        assertTrue(model.setVisible(assembly.id, false))
        assertEquals(0, model.visibleGeometryCount)
        assertTrue(model.setVisible(assembly.id, true))
        assertEquals(3, model.visibleGeometryCount)
    }

    @Test
    fun isolationRestoresExactVisibilitySnapshot() {
        val model = model()
        val left = model.allPieces().first { it.name == "Bolt" }
        val right = model.allPieces().first { it.name == "Bolt (2)" }
        val group = model.allPieces().first { it.name == "Group" }

        model.setVisible(left.id, false)
        val before = model.visibilityByEntity()
        assertTrue(model.isolate(right.id))
        assertTrue(model.isIsolated)
        assertTrue(model.visibilityByEntity().getValue(3))
        assertFalse(model.visibilityByEntity().getValue(2))

        assertTrue(model.isolate(group.id))
        assertTrue(model.isVisible(group.id))
        assertTrue(model.clearIsolation())
        assertEquals(before, model.visibilityByEntity())
        assertFalse(model.isIsolated)
    }

    @Test
    fun focusRetainsOriginalPoseAcrossReselectionAndBoundsReportMeasurements() {
        val camera = PieceCameraState()
        val original = CameraController.Pose(1f, 2f, 3f, 30f, 15f, 6f)
        val reselectedAt = CameraController.Pose(8f, 9f, 10f, 90f, 0f, 2f)

        assertEquals(original, camera.focusFrom(original))
        assertEquals(original, camera.focusFrom(reselectedAt))
        assertTrue(camera.isFocused)
        assertEquals(original, camera.takeRestorePose())
        assertFalse(camera.isFocused)
        assertNull(camera.takeRestorePose())

        val model = PieceModel.build(
            loadId = 1L,
            inputs = listOf(
                PieceInput(
                    7,
                    0,
                    "Measured",
                    true,
                    AxisAlignedBounds(
                        BoundsPoint(-1f, -2f, -3f),
                        BoundsPoint(1f, 2f, 3f),
                    ),
                ),
            ),
        )
        val bounds = model.boundsFor("1:7")
        assertNotNull(bounds)
        assertEquals(2f, bounds!!.width, 0f)
        assertEquals(4f, bounds.height, 0f)
        assertEquals(6f, bounds.depth, 0f)
    }

    private fun model() = PieceModel.build(
        loadId = 1L,
        inputs = listOf(
            PieceInput(1, 0, "Assembly", false, null),
            PieceInput(2, 1, "Bolt", true, null),
            PieceInput(3, 1, "Bolt", true, null),
            PieceInput(4, 1, "Group", false, null),
            PieceInput(5, 4, null, true, null),
        ),
    )
}
