"""Levels 1–5 stay frozen: their data, scenes, layouts, decor scenes and ground material are byte-identical to 1461ff5.

The hashes below were computed once from `git show 1461ff5:<path>` (bytes as stored, LF). They must never be regenerated
in a later item: a mismatch means a level of 1.2.x was changed, which the 1.3.0 brief forbids.
"""
import hashlib
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
import common  # noqa: E402

FROZEN_SHA256 = {
    "data/levels/l1_beach_camp.json": "ec974b1252f33a2f35c777547caa7c8aafe616550ecd295c57b9cc0c866b32c5",
    "data/levels/l2_farm_meadow.json": "d3aa09e74cd30132f53fc06d8363b34aac52bf3e025f011c2eb4c83e13662285",
    "data/levels/l3_jungle.json": "90a33a08576b7167ac0cab45fd9ca51355c471b26554c1d74296d5551c099d54",
    "data/levels/l4_lagoon.json": "325a9547b789677663d7c84acdc35ef058d8794ed361a7cfcf6707d6c9ef0284",
    "data/levels/l5_volcano_cliffs.json": "1706fa9f24b292889f0a864f866aef95e5a773aa942143897200d4686f94cfbc",
    "scenes/levels/art/volcanic_ground_material.tres": "6f6e80beb3a058ca9d7da3f5a6db9a5014e122b1cc7f32643f36fc2576df6675",
    "scenes/levels/decor/l3_jungle_decor.tscn": "336ce93f3e253b9c7a64bba5aded2c9b1a779698f9bec846471c3ff2c767b75c",
    "scenes/levels/decor/l5_volcano_decor.tscn": "2343eb048a76a275372214370cee0fe62f4e2fd2fb0b1be238cac24e19785040",
    "scenes/levels/l1_beach_camp.tscn": "e102a43a6021643e404e95c21b859d914b97219c2c357627f7478b98b51f1d60",
    "scenes/levels/l2_farm_meadow.tscn": "7e39100441656500ee00b64b2cff6e3e0e3656eaed90d62cfe3bbe372b490750",
    "scenes/levels/l3_jungle.tscn": "a4fe95b791bec42c1228f7c5c61e54771f86b99031d34e471ebe99df8266e433",
    "scenes/levels/l4_lagoon.tscn": "0c3b084c5cb3a2a3e7c4761cf87b7e252fc7cb1f9d5e27d6ce96ed3bbc6b9e96",
    "scenes/levels/l5_volcano_cliffs.tscn": "90a04bee0eff7a5a535a050b6697265988fda083089deda986639a675b2b1cd7",
    "scenes/levels/layouts/l1_beach_camp.layout.txt": "e2d1ece812bba6bc935585a3c26f41d8c1b6ba8eea5157d8de50ec861768a91f",
    "scenes/levels/layouts/l2_farm_meadow.layout.txt": "4dbad035215fdd152514a5def827f7d8637ec987ed44f512537e2c8578da92d5",
    "scenes/levels/layouts/l3_jungle.layout.txt": "985efe9b9b92bf5cb7b4b16a3c7d75b08f6bfba7777633a3395a876b23cad0b7",
    "scenes/levels/layouts/l4_lagoon.layout.txt": "442dcbbe6965189f3c992cad07d40a1d2d7c249ac7505ca04a030558ba9ced9e",
    "scenes/levels/layouts/l5_volcano_cliffs.layout.txt": "4fca9e87c48a26f8eca7fcdad47c887971b28df8bc4ae5448b37e1742887f690",
}

# L6 frozen at 11c091e (BI-28 merged): computed once from `git show 11c091e:<path>`; later items must not change L6.
FROZEN_L6_SHA256 = {
    "data/levels/l6_mangrove_marsh.json": "29a6851dc68775df3ed4bdaaff8733fdec1858e45f9dec336661475da93e00d5",
    "scenes/levels/l6_mangrove_marsh.tscn": "93ad87f5c2174b6bd235822e55e3a709d417851177d6c07560e1c4bc667536ba",
    "scenes/levels/layouts/l6_mangrove_marsh.layout.txt": "e9dc4e6647bb7a9d6a2f0f00197e51c3bfa7d9049947d225d71840ab16ba90cf",
    "scenes/levels/decor/l6_mangrove_decor.tscn": "0ad7e138ce222ba4ad149ad522fa2290847708189937f68c9477d48926dc2326",
    "scenes/levels/art/mangrove_ground_material.tres": "bc8d9d7909632757b168325960bcb4d5743a0c1e9388e160cd9a34014c599be5",
}

# L7 frozen at 9a29e74 (BI-29 merged): computed once from `git show 9a29e74:<path>`; later items must not change L7.
FROZEN_L7_SHA256 = {
    "data/levels/l7_shipwreck_cove.json": "30e23c4fe15d75107534de2c4619045de406ab1f3cce3610a4295bc7ed6bfa50",
    "scenes/levels/l7_shipwreck_cove.tscn": "dff70af487973c093e0b2f0a76a41f09097bb3c6857973fda5776464142e3506",
    "scenes/levels/layouts/l7_shipwreck_cove.layout.txt": "91b5dd102f33630fd5ac030604958302f304a09d818d41b9644fbeaaace9a82c",
    "scenes/levels/decor/l7_shipwreck_decor.tscn": "08bd9bb2e16c59a492488a7adbcea74a7a1c0439b771f2cacba7024e9590d6c3",
    "scenes/levels/art/wet_sand_ground_material.tres": "1cbad74fae31978f2a510c8c6e8491b9782d9ec2326ec8820328b869ea1bd442",
}

# L8 frozen at 2637593 (BI-30 merged): computed once from `git show 2637593:<path>`; later items must not change L8.
FROZEN_L8_SHA256 = {
    "data/levels/l8_bamboo_hot_springs.json": "63911073dbe60058fe82d6a38058e132971a218d4fe29bfdfe0ee956f821b5e9",
    "scenes/levels/l8_bamboo_hot_springs.tscn": "1c2b563ccc440a5ba37c000fefbed73e5eac593589cf280964f278f01515811a",
    "scenes/levels/layouts/l8_bamboo_hot_springs.layout.txt": "7cb59f5bf7ae902b6c28792e9e8217616000b4ef8a2c1751e7e48e6e03ad26ba",
    "scenes/levels/decor/l8_bamboo_decor.tscn": "13c78d5d94645ede6cce113d32ab89a933a84894f5dd9324dab216187625bc4f",
    "scenes/levels/art/stone_moss_ground_material.tres": "3a0de25110e4a9f2c3af37e3b00f0f950979b7cedbea9b24a64c338ebe7e9a29",
}


class FrozenLevelsTest(unittest.TestCase):
    def test_frozen_files_unchanged(self):
        for rel, expected in FROZEN_SHA256.items():
            with self.subTest(path=rel):
                path = common.REPO / rel
                self.assertTrue(path.is_file(), "%s is missing" % rel)
                actual = hashlib.sha256(path.read_bytes()).hexdigest()
                self.assertEqual(actual, expected, "%s differs from 1461ff5" % rel)

    def test_l6_unchanged_since_11c091e(self):
        for rel, expected in FROZEN_L6_SHA256.items():
            with self.subTest(path=rel):
                path = common.REPO / rel
                self.assertTrue(path.is_file(), "%s is missing" % rel)
                actual = hashlib.sha256(path.read_bytes()).hexdigest()
                self.assertEqual(actual, expected, "%s differs from 11c091e" % rel)

    def test_l7_unchanged_since_9a29e74(self):
        for rel, expected in FROZEN_L7_SHA256.items():
            with self.subTest(path=rel):
                path = common.REPO / rel
                self.assertTrue(path.is_file(), "%s is missing" % rel)
                actual = hashlib.sha256(path.read_bytes()).hexdigest()
                self.assertEqual(actual, expected, "%s differs from 9a29e74" % rel)

    def test_l8_unchanged_since_2637593(self):
        for rel, expected in FROZEN_L8_SHA256.items():
            with self.subTest(path=rel):
                path = common.REPO / rel
                self.assertTrue(path.is_file(), "%s is missing" % rel)
                actual = hashlib.sha256(path.read_bytes()).hexdigest()
                self.assertEqual(actual, expected, "%s differs from 2637593" % rel)

    def test_covers_all_five_levels(self):
        for n in range(1, 6):
            hits = [rel for rel in FROZEN_SHA256 if rel.startswith("data/levels/l%d_" % n)]
            self.assertEqual(len(hits), 1, "level %d data file not frozen" % n)


if __name__ == "__main__":
    unittest.main()
