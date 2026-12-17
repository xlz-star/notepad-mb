///|
priv enum Command {
  NewTab
  Open
  Save
  SaveAs
  RecentFile(String)
  Toggle(Menu)
  Bar(Bar)
  Step(Bool)
  MatchCase
  Replace
  ReplaceAll
  Go
  Auto
  Wrap
  Lines
  DateTime
  Face(String)
  Points(Int32)
  Palette(String)
  DarkMode
  Source
  Action(String)
  Select(Int32)
  Close(Int32)
  Exit
  Keep
  ReloadFile
  Confirm
  Discard
  Cancel
}

///|
fn local_time() -> String raise {
  let t = @time.unix(
    @env.now().reinterpret_as_int64() / 1000L,
    zone=@time.local_zone(),
  )
  let two = (n : Int32) => if n < 10 { "0\{n}" } else { n.to_string() }
  "\{t.year()}-\{two(t.month())}-\{two(t.day())} \{two(t.hour())}:\{two(t.minute())}"
}

///|
fn Notepad::confirm(self : Notepad, discard : Bool, w : @ui.Window) -> Unit {
  guard self.modal is Some(prompt) else { return }
  self.dismiss(w)
  match prompt {
    CloseTab =>
      if discard {
        self.remove(self.active, w)
      } else {
        self.save(true, w)
      }
    Quit =>
      if discard {
        ignore(self.checkpoint(discard=true))
        @env.exit(0)
      }
    Reload => self.reload(w)
    Overwrite(path, version, close) => self.write(path, version, close, w)
    Path(save, close) => {
      let file = self.location.document().text()
      if save {
        self.save_as(file, close, w)
      } else {
        self.open([file], w)
      }
    }
  }
}

///|
fn Notepad::set_prefs(
  self : Notepad,
  prefs : Preferences,
  w : @ui.Window,
) -> Unit {
  self.prefs = prefs
  self.current().editor.reveal_cursor(w)
  ignore(self.checkpoint())
}

///|
fn Notepad::run(self : Notepad, command : Command, w : @ui.Window) -> Unit {
  if self.modal is Some(_) && !(command is (Confirm | Discard | Cancel)) {
    return
  }
  let p = self.prefs
  let tab = self.current()
  let menu = self.menu
  self.menu = None
  match command {
    NewTab => {
      self.tabs.push(Tab::blank(w.app()))
      self.select(self.tabs.length() - 1, w)
    }
    Open => self.pick(false, false, w)
    Save => self.save(false, w)
    SaveAs => self.pick(true, false, w)
    RecentFile(path) => self.open([path], w)
    Toggle(value) =>
      if menu != Some(value) {
        self.menu = Some(value)
        self.menu_scroll = @ui.ScrollHandle::new()
      }
    Bar(bar) => self.show_bar(bar, w)
    Step(back) => self.step(back, w)
    MatchCase => {
      self.sensitive = !self.sensitive
      self.query_changed(w)
    }
    Replace => self.replace_one(w)
    ReplaceAll => self.replace_all(w)
    Go => self.goto(w)
    Auto => {
      self.status = if p.autosave { "Autosave off" } else { "Autosave on" }
      self.set_prefs({ ..p, autosave: !p.autosave, }, w)
    }
    Wrap => self.set_prefs({ ..p, wrap: !p.wrap, }, w)
    Lines => self.set_prefs({ ..p, numbers: !p.numbers, }, w)
    Face(font) => {
      self.load_font(w.app(), font)
      self.set_prefs({ ..p, font, }, w)
    }
    Points(size) => self.set_prefs({ ..p, size: size.clamp(min=8, max=72), }, w)
    Palette(theme) => self.set_prefs({ ..p, theme, }, w)
    DarkMode => {
      let theme = if self.palette(w).dark { "Light+" } else { "Dark+" }
      self.set_prefs({ ..p, theme, }, w)
    }
    Source => {
      let url = "https://github.com/ashutoshswamy/gpui-notepad"
      w.app().write_clipboard(url)
      self.status = "Original GPUI project link copied — " + url
    }
    DateTime =>
      try {
        tab.doc().insert(local_time())
        tab.editor.activate(w)
        self.refresh_search()
      } catch {
        e => self.status = "Clock error: \{e}"
      }
    Action(key) =>
      ignore(
        w.dispatch_key_down({
          keystroke: @ui.Keystroke::parse("ctrl-" + key),
          is_held: false,
        }),
      )
    Select(i) => self.select(i, w)
    Close(i) => self.close(i, w)
    Exit => if self.can_close(w) { @env.exit(0) }
    Keep =>
      if tab.path is Some(path) {
        try {
          tab.version = stamp(path)
          tab.conflict = false
          tab.saved = None
          self.status = "Kept local changes"
          ignore(self.checkpoint())
        } catch {
          e => self.status = "Cannot keep local version: \{e}"
        }
      }
    ReloadFile => if tab.dirty() { self.ask(Reload, w) } else { self.reload(w) }
    Confirm => self.confirm(false, w)
    Discard => self.confirm(true, w)
    Cancel => self.dismiss(w)
  }
  w.refresh()
}

///|
fn Notepad::key(self : Notepad, k : @ui.Keystroke, w : @ui.Window) -> Unit {
  let m = k.modifiers
  let primary = m.platform || m.control
  let command : Command = if self.modal is Some(prompt) {
    match k.key {
      "escape" => Cancel
      "enter" if prompt is (CloseTab | Path(_, _)) => Confirm
      _ => {
        w.stop_propagation()
        return
      }
    }
  } else {
    match k.key {
      "escape" =>
        if self.menu is Some(menu) {
          Toggle(menu)
        } else {
          Bar(Hidden)
        }
      "f5" => DateTime
      "tab" if m.control => {
        let count = self.tabs.length()
        Select((self.active + count + (if m.shift { -1 } else { 1 })) % count)
      }
      "tab" if self.bar is Find(true) &&
        (self.query.focused(w) || self.replacement.focused(w)) => {
        if self.query.focused(w) {
          self.replacement.activate(w)
        } else {
          self.query.activate(w)
        }
        w.stop_propagation()
        return
      }
      "enter" if self.bar is Goto => Go
      "enter" if self.bar is Find(true) && self.replacement.focused(w) =>
        Replace
      "enter" if self.bar is Find(_) => Step(m.shift)
      "f" if m.alt => Bar(Find(true))
      _ if !primary => return
      "n" => NewTab
      "o" => Open
      "w" => Close(self.active)
      "q" => Exit
      "s" => if m.shift { SaveAs } else { Save }
      "f" => Bar(Find(false))
      "h" => Bar(Find(true))
      "g" => Step(m.shift)
      "l" => if m.alt { Lines } else { Bar(Goto) }
      "z" if m.alt => Wrap
      "=" | "+" => Points(self.prefs.size + 2)
      "-" => Points(self.prefs.size - 2)
      _ => return
    }
  }
  w.stop_propagation()
  self.run(command, w)
}
