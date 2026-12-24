#!/usr/bin/env python3
"""Takes the names and notes of Options and the Help pages out of src/ui.cpp, where they sit inside
the functions that draw them on the small screen, so the Mac interface always shows what the
original says. New options and help lines arrive with the next build by themselves.
    ui_tables.py src/ui.cpp build/gen/ui_tables.inc"""
import re
import sys


def table(source, pattern, what):
    m = re.search(pattern, source, re.S)
    if not m:
        sys.exit(f"ui_tables: {what} is no longer where it was in src/ui.cpp. The Mac interface needs a look: mac/tools/ui_tables.py")
    return m


src = open(sys.argv[1]).read()
names = table(src, r"static const char\* names\[kOptions\] = (\{.*?\});", "the list of options")[1]
notes = table(src, r"static const char\* notes\[kOptions\] = (\{.*?\n    \});", "the notes on the options")[1]
pages = table(src, r"static const char\* pages\[(\d+)\]\[(\d+)\]\[2\] = (\{.*?\n    \});", "the help pages")
heads = table(src, r"static const char\* heads\[(\d+)\] = (\{.*?\});", "the titles of the help pages")
out = f"""// Made by mac/tools/ui_tables.py from src/ui.cpp. Don't edit.
const char* const kOptionNames[kOptions] = {names};
const char* const kOptionNotes[kOptions] = {notes};
constexpr int kHelpPages = {pages[1]}, kHelpLines = {pages[2]};
const char* const kHelp[kHelpPages][kHelpLines][2] = {pages[3]};
const char* const kHelpHeads[kHelpPages] = {heads[2]};
"""
try:
    if open(sys.argv[2]).read() == out:
        sys.exit(0)
except FileNotFoundError:
    pass
open(sys.argv[2], "w").write(out)
