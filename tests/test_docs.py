# SPDX-FileCopyrightText: 2026 Moshajar contributors
# SPDX-License-Identifier: GPL-2.0-or-later
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SPACE = ROOT / "aidlc/spaces/default"
INDEX = SPACE / "knowledge/README.md"


def links(document):
    """The files in this repository that a document links to."""
    for target in re.findall(r"\]\(([^)#\s]+)", document.read_text()):
        if "://" not in target:
            yield (document.parent / target).resolve()


class DocsTest(unittest.TestCase):
    def setUp(self):
        self.documents = [*SPACE.glob("memory/**/*.md"), *SPACE.glob("knowledge/**/*.md")]

    def test_links_lead_somewhere(self):
        broken = [f"{document.relative_to(ROOT)}: {target}" for document in
                  [ROOT / "README.md", ROOT / "CLAUDE.md", *self.documents]
                  for target in links(document) if not target.exists()]
        self.assertEqual(broken, [])

    def test_every_document_can_be_reached_from_the_index(self):
        seen, open_ = set(), [INDEX]
        while open_:
            document = open_.pop()
            if document not in seen:
                seen.add(document)
                open_ += [target for target in links(document) if target.suffix == ".md" and target.exists()]
        missing = [str(document.relative_to(ROOT)) for document in self.documents if document not in seen]
        self.assertEqual(missing, [])


if __name__ == "__main__":
    unittest.main()
