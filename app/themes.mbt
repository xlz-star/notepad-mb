///|
/// 对应 gpui-notepad 的十二套工作区配色。
priv struct Palette {
  dark : Bool
  paper : @scene.Rgba
  ink : @scene.Rgba
  muted : @scene.Rgba
  bar : @scene.Rgba
  tab : @scene.Rgba
  input : @scene.Rgba
  rule : @scene.Rgba
  accent : @scene.Rgba
  selection : @scene.Rgba
  status : @scene.Rgba
  label : @scene.Rgba
}

///|
fn colors(
  dark : Bool,
  bg : UInt32,
  fg : UInt32,
  muted : UInt32,
  bar : UInt32,
  tab : UInt32,
  input : UInt32,
  rule : UInt32,
  accent : UInt32,
  selection : UInt32,
  status : UInt32,
  label : UInt32,
) -> Palette {
  {
    dark,
    paper: @scene.rgb(bg),
    ink: @scene.rgb(fg),
    muted: @scene.rgb(muted),
    bar: @scene.rgb(bar),
    tab: @scene.rgb(tab),
    input: @scene.rgb(input),
    rule: @scene.rgb(rule),
    accent: @scene.rgb(accent),
    selection: @scene.rgb(selection),
    status: @scene.rgb(status),
    label: @scene.rgb(label),
  }
}

///|
let palettes : Map[String, Palette] = {
  "Dark+": colors(
    true, 0x1e1e1e, 0xd4d4d4, 0xa0a0a0, 0x252526, 0x2d2d2d, 0x3c3c3c, 0x454545, 0x279ae8,
    0x264f78, 0x007acc, 0xffffff,
  ),
  "Light+": colors(
    false, 0xffffff, 0x1f1f1f, 0x6e7681, 0xf3f3f3, 0xeaeaea, 0xf0f0f0, 0xd4d4d4,
    0x005fb8, 0xadd6ff, 0x007acc, 0xffffff,
  ),
  "One Dark Pro": colors(
    true, 0x282c34, 0xabb2bf, 0x828997, 0x21252b, 0x252930, 0x313741, 0x414753, 0x6199ff,
    0x3e4451, 0x21252b, 0xc0c6d1,
  ),
  "Dracula": colors(
    true, 0x282a36, 0xf8f8f2, 0x949fc1, 0x21222c, 0x191a21, 0x343746, 0x44475a, 0xbd93f9,
    0x44475a, 0x191a21, 0xf8f8f2,
  ),
  "Monokai": colors(
    true, 0x272822, 0xf8f8f2, 0xa3a39d, 0x1e1f1c, 0x34352f, 0x414339, 0x49483e, 0xa6e22e,
    0x49483e, 0x656250, 0xffffff,
  ),
  "Solarized Dark": colors(
    true, 0x002b36, 0x93a1a1, 0x839496, 0x00212b, 0x003746, 0x073642, 0x0a4a5a, 0x2aa198,
    0x274642, 0x00212b, 0xb0c3c3,
  ),
  "Solarized Light": colors(
    false, 0xfdf6e3, 0x586e75, 0x6d8283, 0xeee8d5, 0xe5dfcb, 0xece6d2, 0xd3cbb7,
    0x2679aa, 0xd6cfb7, 0xeee8d5, 0x586e75,
  ),
  "GitHub Dark": colors(
    true, 0x0d1117, 0xc9d1d9, 0x8b949e, 0x010409, 0x161b22, 0x21262d, 0x30363d, 0x58a6ff,
    0x204578, 0x161b22, 0xb1bac4,
  ),
  "GitHub Light": colors(
    false, 0xffffff, 0x24292f, 0x656d76, 0xf6f8fa, 0xeaeef2, 0xf3f4f6, 0xd0d7de,
    0x0969da, 0xcce3ff, 0xf6f8fa, 0x57606a,
  ),
  "Nord": colors(
    true, 0x2e3440, 0xd8dee9, 0x98a6bb, 0x3b4252, 0x343b49, 0x434c5e, 0x4c566a, 0x88c0d0,
    0x434c5e, 0x3b4252, 0xd8dee9,
  ),
  "Tokyo Night": colors(
    true, 0x1a1b26, 0xa9b1d6, 0x818aba, 0x16161e, 0x202231, 0x292e42, 0x3b4261, 0x7aa2f7,
    0x373f61, 0x16161e, 0xa9b1d6,
  ),
  "Catppuccin Mocha": colors(
    true, 0x1e1e2e, 0xcdd6f4, 0x9399b2, 0x181825, 0x242436, 0x313244, 0x45475a, 0xcba6f7,
    0x45475a, 0x11111b, 0xcdd6f4,
  ),
}

///|
fn Notepad::palette(self : Notepad, window : @ui.Window) -> Palette {
  match palettes.get(self.prefs.theme) {
    Some(p) => p
    None =>
      palettes[if window.appearance() is Dark { "Dark+" } else { "Light+" }]
  }
}

///|
fn Palette::style(
  self : Palette,
  prefs : Preferences,
  field~ : Bool = false,
) -> @editor.Style {
  {
    font: if field {
      ""
    } else {
      prefs.font
    },
    size: if field {
      13
    } else {
      Float::from_int(prefs.size)
    },
    numbers: prefs.numbers,
    wrap: prefs.wrap,
    ink: self.ink,
    muted: self.muted,
    accent: self.accent,
    selection: self.selection,
    highlight: { ..self.ink, a: 0.042, },
  }
}
