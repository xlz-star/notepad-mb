// 移植自 https://github.com/ashutoshswamy/gpui-notepad 的 32d48947 版。
// Copyright (c) 2026 Ashutosh Swamy，MIT，见 ../LICENSE。
// 使用 UTF-16 编辑器、原子文件替换和独立的 JSON 会话，避免改写原版配置。

///|
pub let background : @scene.Rgba = @scene.rgb(0xFFFFFFU)

///|
#derive(Eq)
priv enum Menu {
  Recent
  Font
  Size
  Theme
  More
}

///|
#derive(Eq)
priv enum Bar {
  Hidden
  Find(Bool)
  Goto
}

///|
priv enum Prompt {
  CloseTab
  Quit
  Reload
  Overwrite(String, Stamp?, Bool)
  Path(Bool, Bool)
}

///|
priv struct Notepad {
  tabs : Array[Tab]
  mut active : Int32
  mut prefs : Preferences
  recent : Array[String]
  config : String
  mut config_stamp : Stamp?
  mut previous : Session?
  mut status : String
  mut menu : Menu?
  mut bar : Bar
  mut modal : Prompt?
  modal_focus : @ui.FocusHandle
  mut query : @editor.Editor
  replacement : @editor.Editor
  mut line : @editor.Editor
  mut location : @editor.Editor
  mut hits : Array[(Int32, Int32)]
  mut sensitive : Bool
  fonts : Map[String, String]
  loaded : Map[String, Bool]
  tab_scroll : @ui.ScrollHandle
  mut menu_scroll : @ui.ScrollHandle
  mut reveal_tab : Bool
}

///|
fn Notepad::current(self : Notepad) -> Tab {
  self.tabs[self.active]
}

///|
fn Notepad::load_font(self : Notepad, app : @ui.App, font : String) -> Unit {
  if !self.loaded.contains(font) && self.fonts.get(font) is Some(path) {
    let data = @fs.read_file(path) catch {
      _ => {
        self.status = "Could not load \{font}"
        return
      }
    }
    app.text_system().load_font(data)
    self.loaded[font] = true
  }
}

///|
fn Notepad::new(
  app : @ui.App,
  config : String,
  fonts : Map[String, String],
) -> Notepad {
  let mut version = None
  let (session, notice) = try {
    version = stamp(config)
    read_session(config, version)
  } catch {
    e => {
      version = None
      (default_session(), "Cannot read settings: \{e}")
    }
  }
  let mut status = notice
  let tabs = []
  let mut active = 0
  let mut recovered = 0
  for i, mark in session.tabs {
    let tab = mark.reopen(app) catch {
      e => {
        status = "Reopen failed: \{e}"
        continue
      }
    }
    if i == session.active {
      active = tabs.length()
    }
    if mark.draft is Some(_) {
      recovered += 1
    }
    tabs.push(tab)
  }
  if tabs.is_empty() {
    tabs.push(Tab::blank(app))
  }
  if recovered > 0 {
    status = "Recovered \{recovered} unsaved note(s)"
  }
  let state : Notepad = {
    tabs,
    active,
    prefs: { ..session.prefs, size: session.prefs.size.clamp(min=8, max=72), },
    recent: session.recent.copy(),
    config,
    config_stamp: version,
    previous: Some(session),
    status,
    menu: None,
    bar: Hidden,
    modal: None,
    modal_focus: app.focus_handle(),
    query: @editor.Editor::new(app, placeholder="Find"),
    replacement: @editor.Editor::new(app, placeholder="Replace with"),
    line: @editor.Editor::new(app, placeholder="Line number"),
    location: @editor.Editor::new(app, placeholder="File path"),
    hits: [],
    sensitive: false,
    fonts,
    loaded: {},
    tab_scroll: @ui.ScrollHandle::new(),
    menu_scroll: @ui.ScrollHandle::new(),
    reveal_tab: true,
  }
  state.load_font(app, state.prefs.font)
  state
}

///|
fn Notepad::select(self : Notepad, index : Int32, w : @ui.Window) -> Unit {
  self.active = index
  self.menu = None
  self.status = ""
  self.reveal_tab = true
  self.refresh_search()
  self.current().editor.activate(w)
}

///|
fn Notepad::reorder(
  self : Notepad,
  from : Int32,
  to : Int32,
  w : @ui.Window,
) -> Unit {
  if from == to || from >= self.tabs.length() || to >= self.tabs.length() {
    return
  }
  let active = self.active
  let tab = self.tabs.remove(from)
  self.tabs.insert(to, tab)
  self.select(
    if active == from {
      to
    } else if from < active && active <= to {
      active - 1
    } else if to <= active && active < from {
      active + 1
    } else {
      active
    },
    w,
  )
}

///|
fn Notepad::remember(self : Notepad, path : String) -> Unit {
  self.recent.retain(p => p != path)
  self.recent.insert(0, path)
  if self.recent.length() > 10 {
    ignore(self.recent.pop())
  }
}

///|
/// 同一文件的不同路径只打开一个文档。
fn Notepad::locate(self : Notepad, file : String) -> (String, Int32?) raise {
  let path = @native.resolve(file)
  let identity = if @fs.path_exists(path) { @fs.identity(path) } else { None }
  let same = (other : String) => {
    if path == other {
      return true
    }
    if identity is None {
      return false
    }
    let other_id = @fs.identity(other) catch { _ => return false }
    identity == other_id
  }
  guard !same(self.config) else {
    fail("This file holds Notepad recovery data")
  }
  (path, self.tabs.search_by(tab => tab.path is Some(other) && same(other)))
}

///|
fn Notepad::open(self : Notepad, paths : Array[String], w : @ui.Window) -> Unit {
  let mut issue = ""
  for file in paths {
    try {
      let (path, existing) = self.locate(file)
      if existing is Some(index) {
        self.select(index, w)
      } else {
        let tab = Tab::load(path, w.app())
        if self.tabs.length() == 1 &&
          self.current().path is None &&
          !self.current().dirty() {
          self.tabs[0] = tab
        } else {
          self.tabs.push(tab)
        }
        self.select(self.tabs.length() - 1, w)
      }
      self.remember(path)
    } catch {
      e => issue = "Open failed: \{e}"
    }
  }
  if !issue.is_empty() {
    self.status = issue
  }
  ignore(self.checkpoint())
  w.refresh()
}

///|
fn Notepad::ask(self : Notepad, modal : Prompt, w : @ui.Window) -> Unit {
  self.modal = Some(modal)
  self.menu = None
  if modal is Path(_, _) {
    self.location.activate(w)
  } else {
    self.modal_focus.focus(w)
  }
  w.refresh()
}

///|
fn Notepad::dismiss(self : Notepad, w : @ui.Window) -> Unit {
  self.modal = None
  self.current().editor.activate(w)
}

///|
fn Notepad::remove(self : Notepad, index : Int32, w : @ui.Window) -> Unit {
  ignore(self.tabs.remove(index))
  if self.tabs.is_empty() {
    self.tabs.push(Tab::blank(w.app()))
  }
  self.modal = None
  let next = if index < self.active {
    self.active - 1
  } else {
    self.active.min(self.tabs.length() - 1)
  }
  self.select(next, w)
  ignore(self.checkpoint())
}

///|
fn Notepad::close(self : Notepad, index : Int32, w : @ui.Window) -> Unit {
  if self.tabs[index].dirty() {
    self.select(index, w)
    self.ask(CloseTab, w)
  } else {
    self.remove(index, w)
  }
}

///|
fn Notepad::can_close(self : Notepad, w : @ui.Window) -> Bool {
  if self.modal is Some(_) {
    return false
  }
  ignore(self.poll_files(true))
  @ui.can_leave_documents(self.tabs, t => t.dirty(), (_, _) => {
    self.ask(Quit, w)
    Cancel
  })
}

///|
fn Notepad::pick(
  self : Notepad,
  save : Bool,
  close : Bool,
  w : @ui.Window,
) -> Unit {
  let name = self.current().path.unwrap_or("note.txt")
  match
    w
    .app()
    .choose_files(
      if save {
        SaveFile(name)
      } else {
        OpenFiles
      },
      title=if save { "Save As" } else { "Open" },
    ) {
    Selected(paths) =>
      if save {
        self.save_as(paths[0], close, w)
      } else {
        self.open(paths, w)
      }
    Cancelled => ()
    Unavailable => {
      let text = if save { name } else { "" }
      self.location = @editor.Editor::new(
        w.app(),
        text~,
        placeholder="File path",
      )
      self.location.document().select(0, text.length())
      self.ask(Path(save, close), w)
    }
  }
}

///|
fn Notepad::write(
  self : Notepad,
  path : String,
  version : Stamp?,
  close : Bool,
  w : @ui.Window,
) -> Unit {
  let t = self.current()
  try {
    t.save(path, version)
    self.remember(path)
    self.status = "Saved"
    if close {
      self.remove(self.active, w)
    } else {
      ignore(self.checkpoint())
    }
  } catch {
    e => {
      t.conflict = t.changed()
      self.status = "Save failed: \{e}"
    }
  }
  w.refresh()
}

///|
fn Notepad::save_as(
  self : Notepad,
  file : String,
  close : Bool,
  w : @ui.Window,
) -> Unit {
  try {
    let (path, existing) = self.locate(file)
    if existing is Some(i) && i != self.active {
      self.status = "Already open in another tab"
      return
    }
    let version = stamp(path)
    if version is Some(_) {
      self.ask(Overwrite(path, version, close), w)
    } else {
      self.write(path, version, close, w)
    }
  } catch {
    e => self.status = "Save failed: \{e}"
  }
}

///|
fn Notepad::save(self : Notepad, close : Bool, w : @ui.Window) -> Unit {
  let tab = self.current()
  if tab.path is Some(path) {
    if tab.conflict || tab.changed() {
      tab.conflict = true
      self.status = "Resolve the disk change or use Save As"
    } else {
      self.write(path, tab.version, close, w)
    }
  } else {
    self.pick(true, close, w)
  }
}

///|
fn Notepad::reload(self : Notepad, w : @ui.Window) -> Unit {
  if self.current().path is Some(path) {
    let next = Tab::load(path, w.app()) catch {
      e => {
        self.status = "Reload failed: \{e}"
        return
      }
    }
    next.doc().move_to(self.current().doc().cursor())
    self.tabs[self.active] = next
    self.select(self.active, w)
    ignore(self.checkpoint())
  }
}

///|
fn tick(cx : @ui.Context[Notepad], count : Int32) -> Unit {
  ignore(
    cx.after(1000, (np, cx) => {
      if np.poll_files(count == 5) {
        cx.notify()
      }
      tick(cx, count % 5 + 1)
    }),
  )
}

///|
fn install(
  w : @ui.Window,
  app : @ui.App,
  config : String,
  fonts : Map[String, String],
) -> @ui.Entity[Notepad] {
  let root = app.new_entity(cx => {
    let np = Notepad::new(app, config, fonts)
    tick(cx, 1)
    np
  })
  w.set_root(root)
  w.on_closed(() => app.release(root))
  root.read(app).current().editor.activate(w)
  w.on_close_requested(() => root.update(app, (np, _) => np.can_close(w)))
  ignore(
    w.observe_active((active, _, app) => {
      root.update(app, (np, cx) => if np.poll_files(!active) { cx.notify() })
    }),
  )
  ignore(w.observe_appearance((_, window, _) => window.refresh()))
  root
}

///|
pub fn mount(window : @ui.Window, app : @ui.App) -> Unit {
  let home = @env.get_env_var("HOME").unwrap_or(
    @env.get_env_var("USERPROFILE").unwrap_or("."),
  )
  let state = install(
    window,
    app,
    home + "/.config/moonbow-notepad/session.json",
    @native.fonts(),
  )
  desktop_menu(state, window)
  let paths = @env.args()
    .iter()
    .drop(1)
    .filter(p => !p.has_prefix("-") && @fs.path_exists(p))
    .collect()
  if !paths.is_empty() {
    state.update(app, (np, _) => np.open(paths, window))
  }
}
