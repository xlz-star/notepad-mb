///|
fn desktop_menu(root : @ui.Entity[Notepad], w : @ui.Window) -> Unit {
  guard @native.platform() == 1 else { return }
  let run = (command : Command) => {
    () => root.update(w.app(), (np, _) => np.run(command, w))
  }
  let key = (name : String) => {
    () => {
      ignore(
        w.dispatch_key_down({
          keystroke: @ui.Keystroke::parse(name),
          is_held: false,
        }),
      )
    }
  }
  @native.menu("", "Quit Notepad", "q", run(Exit))
  @native.menu("File", "New Tab", "n", run(NewTab))
  @native.menu("File", "Open…", "o", run(Open))
  @native.menu(
    "File",
    "Recent Files…",
    "",
    run(Toggle(Recent)),
    separate=true,
  )
  @native.menu("File", "Save", "s", run(Save))
  @native.menu("File", "Save As…", "s", run(SaveAs), shift=true)
  @native.menu("File", "Autosave", "", run(Auto))
  @native.menu("File", "Close Tab", "w", key("ctrl-w"), separate=true)
  @native.menu("Edit", "Undo", "z", run(Action("z")))
  @native.menu("Edit", "Redo", "z", run(Action("y")), shift=true)
  @native.menu("Edit", "Cut", "x", run(Action("x")), separate=true)
  @native.menu("Edit", "Copy", "c", run(Action("c")))
  @native.menu("Edit", "Paste", "v", run(Action("v")))
  @native.menu("Edit", "Select All", "a", run(Action("a")))
  @native.menu("Edit", "Find…", "f", run(Bar(Find(false))), separate=true)
  @native.menu("Edit", "Replace…", "f", run(Bar(Find(true))), option=true)
  @native.menu("Edit", "Find Next", "g", run(Step(false)))
  @native.menu("Edit", "Find Previous", "g", run(Step(true)), shift=true)
  @native.menu("Edit", "Go to Line…", "l", run(Bar(Goto)))
  @native.menu("Edit", "Insert Date/Time", "f5", run(DateTime))
  @native.menu(
    "Edit",
    "Emoji & Symbols",
    " ",
    @native.character_palette,
    control=true,
  )
  @native.menu("View", "Word Wrap", "z", run(Wrap), option=true)
  @native.menu("View", "Line Numbers", "l", run(Lines), option=true)
  @native.menu("View", "Theme…", "", run(Toggle(Theme)))
  @native.menu("View", "Toggle Dark Theme", "", run(DarkMode))
  @native.menu("View", "Zoom In", "=", key("ctrl-="))
  @native.menu("View", "Zoom Out", "-", () => {
    root.update(w.app(), (np, _) => np.run(Points(np.prefs.size - 2), w))
  })
  @native.menu(
    "View",
    "Next Tab",
    "\t",
    key("ctrl-tab"),
    control=true,
    command=false,
    separate=true,
  )
  @native.menu(
    "View",
    "Previous Tab",
    "\t",
    key("ctrl-shift-tab"),
    control=true,
    command=false,
    shift=true,
  )
  @native.menu("Help", "Copy original GPUI project link", "", run(Source))
}
