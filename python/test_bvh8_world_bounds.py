"""Run after building the Metal or CUDA library: python3 python/test_bvh8_world_bounds.py."""

import unittest

import numpy as np

from fast_collision import CollisionDetector


class Bvh8WorldBoundsTest(unittest.TestCase):
    def test_partial_leaf_spanning_old_sentinel(self):
        # 3 disconnected triangles => 9 edges => 2 BVH8 leaves, with 7 empty slots
        # in the second leaf. The spanning edge [-110, 110] covers the old +-100
        # empty-slot sentinel and would read out of bounds without valid-slot masks.
        positions = np.array([
            (-110.0, 0.0, 0.0), (110.0, 0.0, 0.0), (0.0, 1.0, 0.0),
            (0.0, -1.0, 0.005), (0.0, 1.0, 0.005), (1.0, 1.0, 0.005),
            (50.0, 50.0, 50.0), (51.0, 50.0, 50.0), (50.0, 51.0, 50.0),
        ], dtype=np.float32)
        faces = np.array([(0, 1, 2), (3, 4, 5), (6, 7, 8)], dtype=np.uint32)

        detector = CollisionDetector(positions, faces, backend="bvh8", query_radius=0.01)
        try:
            vt, ee, _ = detector.detect(positions)
            edge_ids = {tuple(sorted(edge)): i for i, edge in enumerate(detector.edges.tolist())}
            span_e = edge_ids[(0, 1)]
            cross_e = edge_ids[(3, 4)]
            expected_pair = (min(span_e, cross_e), max(span_e, cross_e))

            self.assertTrue(np.all(vt[:, 0] < len(positions)))
            self.assertTrue(np.all(vt[:, 1] < len(faces)))
            self.assertTrue(np.all(ee[:, 0] < ee[:, 1]))
            self.assertTrue(np.all(ee[:, 1] < len(detector.edges)))

            vt_set = {(int(v), int(f)) for v, f in vt.tolist()}
            ee_set = {(int(a), int(b)) for a, b in ee.tolist()}
            self.assertIn((2, 1), vt_set)
            self.assertIn(expected_pair, ee_set)
            # Far triangle 2 (vertices 6, 7, 8) must never appear.
            self.assertTrue(all(f != 2 and v < 6 for v, f in vt_set))
        finally:
            detector.close()

    def test_world_coordinates_beyond_sentinel_and_fp16_max(self):
        # Coordinates are exact in FP32 even at +-70000 (1 ULP = 1/128 << 0.5).
        base_pos = np.array([
            (0.0, 0.0, 0.0), (4.0, 0.0, 0.0), (0.0, 4.0, 0.0),
            (0.0, 0.0, 0.5), (4.0, 0.0, 0.5), (0.0, 4.0, 0.5),
        ], dtype=np.float32)
        faces = np.array([(0, 1, 2), (3, 4, 5)], dtype=np.uint32)
        expected_vt = {(0, 1), (1, 1), (2, 1), (3, 0), (4, 0), (5, 0)}

        for offset in (0.0, 200.0, -200.0, 70000.0, -70000.0):
            with self.subTest(offset=offset):
                positions = base_pos + np.float32(offset)
                detector = CollisionDetector(positions, faces, backend="bvh8", query_radius=1.0)
                try:
                    vt, ee, _ = detector.detect(positions)
                    vt_set = {(int(v), int(f)) for v, f in vt.tolist()}
                    self.assertEqual(vt_set, expected_vt)
                    self.assertEqual(len(ee), 9)
                    self.assertTrue(np.all(ee[:, 0] < ee[:, 1]))
                finally:
                    detector.close()

    def test_large_query_radius_above_fp16_squared_max(self):
        # query_radius = 300 => r^2 = 90000 > 65504 (FP16 max).
        # Close pair separation 260 => d^2 = 67600 > 65504, still < r^2.
        positions = np.array([
            (0.0, 0.0, 0.0), (200.0, 0.0, 0.0), (0.0, 200.0, 0.0),
            (0.0, 0.0, 260.0), (200.0, 0.0, 260.0), (0.0, 200.0, 260.0),
            (0.0, 0.0, 700.0), (200.0, 0.0, 700.0), (0.0, 200.0, 700.0),
        ], dtype=np.float32)
        faces = np.array([(0, 1, 2), (3, 4, 5), (6, 7, 8)], dtype=np.uint32)
        expected_vt = {(0, 1), (1, 1), (2, 1), (3, 0), (4, 0), (5, 0)}

        detector = CollisionDetector(positions, faces, backend="bvh8", query_radius=300.0)
        try:
            vt, ee, _ = detector.detect(positions)
            vt_set = {(int(v), int(f)) for v, f in vt.tolist()}
            self.assertEqual(vt_set, expected_vt)
            self.assertEqual(len(ee), 9)
            self.assertTrue(np.all(ee[:, 0] < ee[:, 1]))
        finally:
            detector.close()


if __name__ == "__main__":
    unittest.main()
