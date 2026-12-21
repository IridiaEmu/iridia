import os
import polib
import re
import sys

# This tool writes the contents of the "po" files to the required ".strings" format
# for iOS.
#
# UpdateDolphinStrings.py <po files directory> <localizables directory>

# Iridia: matches a single `"key" = "value";` .strings line, tolerating escaped quotes in either field.
STRINGS_LINE_RE = re.compile(r'^"((?:[^"\\]|\\.)*)" = "((?:[^"\\]|\\.)*)";\s*$')

loaded_pos = {}

def convert_string(str):
  # Strip (&X) for Japanese
  str = re.sub(r"\(&(\S)\)", "", str)
  
  # Remove & in &X
  str = re.sub(r"&(\S)", r"\g<1>", str)
  
  # Strip trailing : and ： (full-width)
  if str.endswith(':') or str.endswith('：'):
    str = str[:-1]
  
  return str

for root, dirs, files in os.walk(sys.argv[1]):
  for po_path in files:
    # Skip the template file
    if po_path.endswith('.pot'):
      continue
      
    language = os.path.splitext(os.path.basename(po_path))[0]
    
    # Manual overrides
    language = {"pt_BR": "pt-BR", "zh_CN": "zh-Hans", "zh_TW": "zh-Hant"}.get(language, language)
    
    po = polib.pofile(os.path.join(sys.argv[1], po_path))
    
    po_entries = {}
    
    # Load the po and its strings into a dictionary
    for entry in po:
      msgid = convert_string(entry.msgid)
      # None: untranslated or fuzzy, keep the translation Core.strings already has
      msgstr = convert_string(entry.msgstr) if entry.msgstr and 'fuzzy' not in entry.flags else None
      
      po_entries[msgid] = msgstr
      
    loaded_pos[language] = po_entries

for language, entries in loaded_pos.items():
    strings_path = os.path.join(sys.argv[2], language + '.lproj', 'Core.strings')
    
    # Skip unsupported languages
    if not os.path.exists(strings_path):
      continue
    
    print('Processing ' + language + ' for ' + strings_path)
    
    # Iridia: MERGE, don't overwrite. The .po catalog is the source of truth, but Core.strings also
    # carries DolphiniOS-specific UI strings absent from every .po (library grid, controller-force,
    # etc.); a plain overwrite stripped them on every build. Preserve any existing entry whose key the
    # .po does not provide (the .po still wins on overlap). The genstrings audit later folds these in.
    # Keys the Iridia UI uses with its own meaning (the shelf's Play button, help headers, tier names)
    APP_WORDING = {"Play", "GameCube", "Help", "Mid", "High", "Adding games", "Saving", "Reset", "Delete",
                   "Change Disc", "Change Discs Automatically"}
    po_keys_escaped = set(msgid.replace(r'"', r'\"') for msgid in entries)
    preserved = []
    existing = {}
    if os.path.exists(strings_path):
      with open(strings_path, 'r') as existing_file:
        for line in existing_file:
          match = STRINGS_LINE_RE.match(line.rstrip('\n'))
          if match:
            existing[match.group(1)] = match.group(2)
          if match and match.group(1) not in po_keys_escaped:
            preserved.append(line.rstrip('\n'))

    with open(strings_path, 'w') as strings_file:
      for msgid, msgstr in entries.items():
        key = msgid.replace(r'"', r'\"')
        # A .po "translation" that only repeats the English never replaces a real one.
        copied_english = msgstr == msgid and existing.get(key, key) != key
        if msgstr is None or copied_english or (key in APP_WORDING and key in existing):
          value = existing.get(key, msgid.replace(r'\"', r'\\"').replace(r'"', r'\"'))
        else:
          value = msgstr.replace(r'\"', r'\\"').replace(r'"', r'\"')
        strings_file.write('"' + key + '" = "' + value + '";\n')
      for line in preserved:
        strings_file.write(line + '\n')
