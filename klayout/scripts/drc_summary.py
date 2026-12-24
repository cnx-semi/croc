#!/usr/bin/env python3
# Copyright (c) 2026 ETH Zurich and University of Bologna.
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0
"""Count the violations in the KLayout report databases of one DRC run.

Reads every *.lyrdb in the run directory. Exit status 0 only if there is at
least one report and none holds a violation.

Usage: drc_summary.py <drc run directory>
"""
import collections
import glob
import os
import sys
import xml.etree.ElementTree as ET

reports = sorted(glob.glob(os.path.join(sys.argv[1], "*.lyrdb")))
if not reports:
    sys.exit(f"[ERROR][DRC] no .lyrdb report in {sys.argv[1]}")
rules = collections.Counter()
for path in reports:
    for _, item in ET.iterparse(path):
        if item.tag == "item":
            count = int(item.findtext("multiplicity") or 1)
            rules[(item.findtext("category") or "?").strip("'")] += count
            item.clear()
for rule, count in sorted(rules.items()):
    print(f"{rule}: {count}")
print(f"total: {sum(rules.values())} in {len(reports)} report(s)")
sys.exit(1 if rules else 0)
