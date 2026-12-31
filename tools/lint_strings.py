#!/usr/bin/env python3
"""Checks Strings.swift against Localizable.xcstrings, and that no other file holds text for the user.

Run by ./test.sh. Exit 0 = clean, 1 = problems found, one line each.
"""

import json
import re
import subprocess
import sys

STRINGS = "Mia/Resources/Strings.swift"
CATALOG = "Mia/Resources/Localizable.xcstrings"
LANGUAGES = ["en", "ru"]
# Debug builds only: measurements and made-up data for screenshots.
DEBUG = {"Mia/App/DialogJournal.swift", "Mia/App/Lab.swift", "Mia/App/Sample.swift", "Mia/App/WakeTest.swift"}
# Words to recognize in speech or in files, and instructions for the models. They are not shown and not translated.
VOCABULARY = {
  "Mia/Alerts/AlertTools.swift", "Mia/Home/AppleDevice.swift", "Mia/Home/AppleHome.swift", "Mia/Home/AppleHomeTool.swift",
  "Mia/Home/HomeAssistant.swift", "Mia/Home/HomeCommand.swift", "Mia/Home/LocalChooser.swift", "Mia/Brain/ClaudeClient.swift", "Mia/Brain/Instructions.swift", "Mia/Brain/LocalRequest.swift", "Mia/Brain/LocalSorter.swift", "Mia/Brain/Manner.swift", "Mia/Ear/Trigger.swift",
  "Mia/Ear/TriggerTraining.swift", "Mia/Lists/TodoList.swift", "Mia/Lists/TodoTools.swift", "Mia/Pomodoro/PomodoroCommand.swift", "Mia/Talk/OpenRequest.swift", "Mia/Talk/Said.swift", "Mia/Talk/SpokenTime.swift", "Mia/Talk/Talk.swift",
  "Mia/Tools/Tool.swift",
}
VIEWS = (
  r"\b(?:Text|Button|Label|Toggle|TextField|SecureField|Picker|Section|Link|Menu|Pill|Soft\w+|AlarmButton|"
  r"accessibilityLabel|accessibilityHint|accessibilityValue|navigationTitle|alert|confirmationDialog)"
  r'\(\s*(?:(?:verbatim|text|title):\s*)?"((?:[^"\\]|\\.)*)"')


def main():
  problems = []
  catalog = json.load(open(CATALOG, encoding="utf-8"))["strings"]
  source = open(STRINGS, encoding="utf-8").read()
  code = {}

  for key, block, line in re.findall(
    r'(?:localized: |text\()"([\w.]+)",\s*defaultValue:\s*(?:"""\n(.*?)\n\s*"""|"((?:[^"\\]|\\.)*)")', source, re.S):
    text = re.sub(r"\\\n", "", re.sub(r"(?m)^ +", "", block)) if block else line
    text = re.sub(r"\\\(\w+\)", "%@", text).replace('\\"', '"')

    if key in code:
      problems.append(f"duplicate {key}")

    code[key] = text

  if len(code) != len(re.findall(r"defaultValue: *\n? *\"", source)):
    problems.append("unparsed: Strings.swift has texts this script could not read")

  for key in sorted(code.keys() - catalog.keys()):
    problems.append(f"missing in the catalog: {key}")

  for key in sorted(catalog.keys() - code.keys()):
    problems.append(f"not in Strings.swift: {key}")

  for key in sorted(code.keys() & catalog.keys()):
    texts = {
      name: value["stringUnit"]["value"] for name, value in catalog[key].get("localizations", {}).items()
      if value["stringUnit"]["state"] == "translated"}

    for language in LANGUAGES:
      if not texts.get(language):
        problems.append(f"not translated to {language}: {key}")
      elif texts[language].count("%@") != code[key].count("%@"):
        problems.append(f"another number of details in {language}: {key}")

    if texts.get("en") != code[key]:
      problems.append(f"default differs from the catalog: {key}")

  files = subprocess.run(
    ["git", "ls-files", "-co", "--exclude-standard", "Mia/*.swift", "Packages/*/Sources/*.swift"],
    capture_output=True, text=True, check=True).stdout.split("\n")

  for path in filter(None, files):
    if path in DEBUG or path == STRINGS:
      continue

    try:
      text = open(path, encoding="utf-8").read()
    except FileNotFoundError:
      continue

    # Previews are not part of the app.
    text = re.sub(r"(?ms)^ *#Preview.*?^  \}$", "", text)
    text = re.sub(r"(?m)^\s*//.*$", "", text)

    for found in re.finditer(VIEWS, text):
      if re.search(r"[A-Za-zА-Яа-я]", re.sub(r"\\\((?:[^()]|\([^()]*\))*\)", "", found[1])):
        problems.append(f"text in the code: {path}: {found[1]}")

    if path not in VOCABULARY:
      for found in re.finditer(r'"[^"\n]*[А-Яа-яЁё][^"\n]*"', text):
        problems.append(f"text in the code: {path}: {found[0]}")

  print("\n".join(problems) or f"Strings: {len(code)} texts in {len(LANGUAGES)} languages, no text in the code.")

  return 1 if problems else 0


sys.exit(main())
