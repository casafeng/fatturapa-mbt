"""Compare the checker with the official schema on thousands of damaged invoices.

Usage: python3 scripts/compare_schema.py CHECKER SCHEMA.xsd COUNT INVOICE.xml...

CHECKER is the compiled command-line tool. Each invoice is damaged at random
(fields removed, repeated, swapped, renamed or given another value). libxml2,
through lxml, says whether the official schema accepts the result, and the
checker must agree: a 00200 error if and only if the schema refuses it.
"""
import copy
import json
import random
import subprocess
import sys
import tempfile
from pathlib import Path

from lxml import etree

XS = "{http://www.w3.org/2001/XMLSchema}"
VALUES = [
    "", " ", "0", "1", "-1.00", "+1.00", "1.5", "1.50", "1.123456789", "100.00", "100.01",
    "12345678901.00", "123456789012.00", "9999", "10000", "01", "2026-02-29", "2028-02-29",
    "2026-13-01", "1969-12-31", "2026-01-01Z", "2026-01-01+02:00", "2026-01-01T10:00:00",
    "2026-01-01T24:00:00", "2026-01-01T10:00:00.5+01:00", "2026-01-01T25:00:00", "IT", "it",
    "ITA", "à", "€", "abc", "ABC", "TD01", "TD07", "N2.2", "N8", "SI", "NO", "a@b.it", "a b@c.it",
    "00100", "001000", "IT60X0542811101000000123456", "BCITITMM", "BCITIT0M", "x" * 61,
    "x" * 201, "x" * 1001, "ABCDEFGHIJKLMNOP", "MP05", "MP24", "RF20", "RF21", "RF03",
]


def damage(root, rng):
    nodes = [n for n in root.iter() if isinstance(n.tag, str) and n is not root]
    n = rng.choice(nodes)
    parent = n.getparent()
    kind = rng.randrange(6)
    if kind == 0:
        parent.remove(n)
    elif kind == 1:
        parent.insert(parent.index(n), copy.deepcopy(n))
    elif kind == 2:
        i, j = rng.randrange(len(parent)), rng.randrange(len(parent))
        moved = parent[i]
        parent.remove(moved)
        parent.insert(j, moved)
    elif kind == 3:
        n.tag = rng.choice(nodes).tag
    else:
        leaves = [m for m in nodes if len(m) == 0]
        rng.choice(leaves).text = rng.choice(VALUES)


def main():
    checker, schema_file, count, *invoices = sys.argv[1:]
    # The schema imports the digital-signature schema from the network. The
    # samples are not signed, so that part is left out.
    schema_tree = etree.parse(schema_file)
    for n in schema_tree.getroot().findall(XS + "import"):
        n.getparent().remove(n)
    for n in schema_tree.iter(XS + "element"):
        if n.get("ref") == "ds:Signature":
            n.getparent().remove(n)
            break
    schema = etree.XMLSchema(schema_tree)
    rng = random.Random(int(count))
    sources = [etree.parse(f).getroot() for f in invoices]
    with tempfile.TemporaryDirectory() as folder:
        accepted = {}
        for i in range(int(count)):
            root = copy.deepcopy(rng.choice(sources))
            for _ in range(rng.choice([0, 1, 1, 1, 2])):
                damage(root, rng)
            path = Path(folder, f"{i}.xml")
            path.write_bytes(etree.tostring(root, xml_declaration=True, encoding="UTF-8"))
            accepted[str(path)] = schema.validate(etree.parse(str(path))), str(schema.error_log)[:300]
        names = list(accepted)
        results = {}
        for i in range(0, len(names), 200):
            run = subprocess.run([checker, "--json", *names[i:i + 200]], capture_output=True, text=True)
            results.update(json.loads(run.stdout))
        wrong = 0
        for name, (ok, log) in accepted.items():
            found = [p["english"] for p in results[name] if p["code"] == "00200"]
            if ok == bool(found):
                wrong += 1
                if wrong <= 15:
                    print("schema:", "accepts" if ok else log, "\n  checker:", found or "accepts")
        good = sum(ok for ok, _ in accepted.values())
        print(f"{len(names)} invoices, {good} accepted by the schema, {wrong} disagreements")
        sys.exit(wrong > 0)


main()
