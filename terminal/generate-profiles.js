// generate-profiles.js -- builds Terminal.app profiles from a theme file
//
//   osascript -l JavaScript terminal/generate-profiles.js themes/gruvbox.theme <folder>
//
// Writes "<name> Dark.terminal" and "<name> Light.terminal" (Gruvbox Dark,
// Gruvbox Light) into the folder, from the theme's [dark] and [light] colors.
// Uses only macOS's built-in JavaScript for Automation, so no dependencies.
// The `theme` command and install-profiles.sh run this for you.
//
// The font is copied from Terminal's built-in "Clear Dark" profile when it
// exists (the system monospace font), otherwise the system monospace font is
// used directly.

ObjC.import('AppKit');

// A theme file: "name  Gruvbox", then [dark] and [light] sections of "key  #RRGGBB"
function readTheme(path) {
  const text = $.NSString.stringWithContentsOfFileEncodingError(path, 4, null);
  if (text.isNil()) throw new Error(`could not read ${path}`);
  const theme = { dark: {}, light: {} };
  let section = null;
  for (const line of text.js.split('\n')) {
    let m = line.match(/^\[(dark|light)\]/);
    if (m) { section = m[1]; continue; }
    m = line.match(/^(\w+)\s+(.+?)\s*$/);
    if (!m || line.startsWith('#')) continue;
    if (section) theme[section][m[1]] = m[2]; else theme[m[1]] = m[2];
  }
  return theme;
}

// The Terminal colors for one side of a theme. ANSI bright black is the comment
// gray; the other bright colors are the same as the normal ones.
function profileColors(p) {
  const ansi = { Black: p.ansi_black, BrightBlack: p.comment, White: p.ansi_white, BrightWhite: p.ansi_bright_white };
  for (const [slot, key] of [['Red', 'red'], ['Green', 'green'], ['Yellow', 'yellow'],
                             ['Blue', 'blue'], ['Magenta', 'purple'], ['Cyan', 'cyan']]) {
    ansi[slot] = ansi['Bright' + slot] = p[key];
  }
  for (const [slot, hex] of Object.entries(ansi)) {
    if (!/^#[0-9A-Fa-f]{6}$/.test(hex || '')) throw new Error(`the theme has no color for ANSI ${slot}`);
  }
  return { background: p.bg, text: p.fg, bold: p.strong, cursor: p.fg, selection: p.sel, ansi };
}

const COLUMNS = 120;
const ROWS = 30;
const FONT_SIZE = 12;

function archive(obj) {
  return $.NSKeyedArchiver.archivedDataWithRootObjectRequiringSecureCodingError(obj, true, null);
}

function color(hex) {
  const n = parseInt(hex.slice(1), 16);
  return archive($.NSColor.colorWithSRGBRedGreenBlueAlpha(
    ((n >> 16) & 255) / 255, ((n >> 8) & 255) / 255, (n & 255) / 255, 1));
}

function fontData() {
  const defaults = $.NSUserDefaults.alloc.initWithSuiteName('com.apple.Terminal');
  const all = defaults.objectForKey('Window Settings');
  const base = all.isNil() ? $() : all.objectForKey('Clear Dark');
  if (!base.isNil() && !base.objectForKey('Font').isNil()) return base.objectForKey('Font');
  return archive($.NSFont.monospacedSystemFontOfSizeWeight(FONT_SIZE, 0));
}

function run(argv) {
  if (argv.length !== 2) throw new Error('usage: osascript -l JavaScript generate-profiles.js <theme file> <output folder>');
  const theme = readTheme(argv[0]);
  if (!theme.name) throw new Error(`${argv[0]} has no name line`);
  const outDir = argv[1];
  const font = fontData();
  const written = [];
  const PROFILES = {
    [`${theme.name} Dark`]: profileColors(theme.dark),
    [`${theme.name} Light`]: profileColors(theme.light),
  };

  for (const [name, p] of Object.entries(PROFILES)) {
    const d = $.NSMutableDictionary.dictionary;
    const set = (k, v) => d.setObjectForKey(v, k);

    set('name', $(name));
    set('type', $('Window Settings'));
    set('ProfileCurrentVersion', $(2.09));
    set('Font', font);
    set('FontAntialias', $(true));
    set('FontWidthSpacing', $(1));
    set('FontHeightSpacing', $(1));
    set('columnCount', $(COLUMNS));
    set('rowCount', $(ROWS));
    // Option+key sends Esc+key, so the shell's Alt bindings work
    set('useOptionAsMetaKey', $(true));

    // Opaque, so Terminal's background matches the solid background Vim paints
    set('BackgroundColor', color(p.background));
    set('BackgroundBlur', $(0));
    set('BackgroundSettingsForInactiveWindows', $(false));

    set('TextColor', color(p.text));
    set('TextBoldColor', color(p.bold));
    set('CursorColor', color(p.cursor));
    set('SelectionColor', color(p.selection));
    set('DynamicANSIForegroundColors', $(false));
    for (const [slot, hex] of Object.entries(p.ansi)) set(`ANSI${slot}Color`, color(hex));

    const path = `${outDir}/${name}.terminal`;
    if (!d.writeToFileAtomically(path, true)) throw new Error(`could not write ${path}`);
    written.push(path);
  }
  return written.join('\n');
}
