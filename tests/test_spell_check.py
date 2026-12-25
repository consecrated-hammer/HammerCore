#!/usr/bin/env python3
"""spell_check.py's comparison, against a small made-up game."""

from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import spell_check  # noqa: E402

TABLES = {
    "SpellName": "ID,Name_lang\n1,Fortitude\n2,Fortitude\n3,Group Fortitude\n4,Inner Fire\n5,Spirit\n6,Cleanse\n7,Shadowform\n8,Smite\n",
    "SkillLine": "ID,DisplayName_lang\n10,Priest\n",
    "SkillLineAbility": "Spell,ClassMask,SkillLine\n" + "".join(f"{i},16,10\n" for i in (1, 2, 3, 4, 5, 7, 8)) + "6,2,0\n",
    "ChrSpecialization": "ID,ClassID\n", "SpecializationSpells": "", "SkillLineXTraitTree": "TraitTreeID,SkillLineID\n",
    "TraitNode": "ID,TraitTreeID\n", "TraitNodeXTraitNodeEntry": "TraitNodeID,TraitNodeEntryID\n",
    "TraitNodeEntry": "ID,TraitDefinitionID\n", "TraitDefinition": "ID,SpellID,VisibleSpellID\n",
    "SpellDuration": "ID,Duration\n1,1800000\n2,6000\n",
    "SpellMisc": "SpellID,Attributes_0,DurationIndex\n" + "".join(f"{i},0,1\n" for i in (1, 2, 3, 4, 5, 7)) + "8,0,2\n",
    "SpellEffect": "SpellID,Effect,EffectAura,ImplicitTarget_0,EffectMiscValue_0\n"
                   + "".join(f"{i},6,29,21,0\n" for i in (1, 2, 3, 4, 5, 8)) + "6,38,0,21,1\n7,6,36,1,0\n",
}


def entry(who, ids, label="", ranks=False):
    return {"class": who, "ids": tuple(ids), "label": label, "where": "", "ranks": ranks}


class SpellCheckTests(unittest.TestCase):
    def setUp(self) -> None:
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        for name, text in TABLES.items():
            (Path(temp.name) / f"{name}.csv").write_text(text)
        self.game = spell_check.Game(Path(temp.name))

    def compare(self, *entries):
        found, elsewhere = spell_check.compare(list(entries), self.game, self.game.kinds(), {*self.game.names, 99},
                                               {"PRIEST", "PALADIN"}, True)
        return {(kind, spell) for kind, _, spell, _ in found}, elsewhere

    def test_a_good_list_is_quiet_but_for_what_it_leaves_out(self):
        found, _ = self.compare(entry("PRIEST", [1, 2], "Fortitude", True), entry("PRIEST", [4], "Inner Fire"),
                                entry("PALADIN", [6], "Cleanse"))
        # Not the form (7), the short buff (8) or a lone kind (the dispel).
        self.assertEqual(found, {("unlisted", 3), ("unlisted", 5)})

    def test_each_kind_of_mistake(self):
        self.assertIn(("gone", 1234), self.compare(entry("PRIEST", [1234], "Nothing"))[0])
        self.assertIn(("label", 4), self.compare(entry("PRIEST", [4], "Spirit"))[0])
        self.assertIn(("class", 6), self.compare(entry("PRIEST", [6], "Cleanse"))[0])
        self.assertIn(("rank", 2), self.compare(entry("PRIEST", [1], "Fortitude", True))[0])

    def test_a_spell_on_the_other_client_only_is_not_gone(self):
        found, elsewhere = self.compare(entry("PRIEST", [99], "Newer"))
        self.assertNotIn(("gone", 99), found)
        self.assertEqual(elsewhere[0][2], 99)


if __name__ == "__main__":
    unittest.main()
