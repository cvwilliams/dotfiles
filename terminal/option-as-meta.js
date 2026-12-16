// option-as-meta.js -- turn on "Use Option as Meta key" in Terminal profiles
//
//   osascript -l JavaScript option-as-meta.js [--check] <profile name>...
//
// With it on, Option+key reaches the shell as Esc then key, so zsh's Alt
// bindings work (Alt-C, Alt-., Alt-B/F ...). Terminal's AppleScript can't set
// it, so this edits the profile in Terminal's settings file. Terminal keeps its
// own copy while it runs and writes that back, so run this while Terminal is
// closed (option-as-meta.sh takes care of that). Profiles that aren't
// installed are skipped. Prints "ok <name>" for each one that has it, and
// "set <name>" (or "need <name>" with --check, which changes nothing) for the rest.

function run(argv) {
  const check = argv[0] === '--check';
  const names = check ? argv.slice(1) : argv;
  const defaults = $.NSUserDefaults.alloc.initWithSuiteName('com.apple.Terminal');
  const stored = defaults.objectForKey('Window Settings');
  if (stored.isNil()) return '';
  const all = stored.mutableCopy;
  // Terminal may store a name decomposed (Rosé as e + accent), so names are
  // compared after normalizing
  const storedNames = ObjC.deepUnwrap(all.allKeys);
  const out = [];
  let changed = false;
  for (const wanted of names) {
    const name = storedNames.find(k => k.normalize('NFC') === wanted.normalize('NFC'));
    if (name === undefined) continue;
    const profile = all.objectForKey(name);
    const on = profile.objectForKey('useOptionAsMetaKey');
    if (!on.isNil() && on.boolValue) { out.push(`ok ${name}`); continue; }
    if (check) { out.push(`need ${name}`); continue; }
    const p = profile.mutableCopy;
    p.setObjectForKey($(true), 'useOptionAsMetaKey');
    all.setObjectForKey(p, name);
    out.push(`set ${name}`);
    changed = true;
  }
  if (changed) {
    defaults.setObjectForKey(all, 'Window Settings');
    defaults.synchronize;
  }
  return out.join('\n');
}
