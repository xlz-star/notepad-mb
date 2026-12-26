///|
fn shortcuts(c : Palette, width : Float) -> @ui.Div {
  let mod = if @native.platform() == 1 { "⌘" } else { "Ctrl+" }
  let hints = @ui.div().w((width - 30).min(212).max(0)).flex_col().gap(5)
  for
    item in [
      ("New tab", "N"),
      ("Open file", "O"),
      ("Find", "F"),
      ("Go to line", "L"),
    ] {
    ignore(
      hints.child(
        @ui.div()
        .flex_row()
        .justify_between()
        .child(item.0)
        .child(@ui.div().text_color(c.ink).child(mod + item.1)),
      ),
    )
  }
  @ui.div()
  .absolute()
  .left(0)
  .top(0)
  .size_full()
  .flex_col()
  .items_center()
  .justify_center()
  .text_color(c.muted)
  .text_size(13)
  .gap(16)
  .child(
    @ui.div()
    .text_color(c.ink)
    .text_size(22)
    .font_weight(500)
    .child("Start typing"),
  )
  .child(hints)
  .child("or drop a file here to open it")
}

///|
fn Notepad::dialog(
  self : Notepad,
  c : Palette,
  prompt : Prompt,
  w : @ui.Window,
  width : Float,
) -> @ui.Div {
  let tab = self.current()
  let (title, details) = match prompt {
    CloseTab =>
      (
        "Save changes to “\{tab.name()}”?",
        "Your unsaved changes will be lost if you don’t save them.",
      )
    Quit => {
      let count = self.tabs.iter().filter(t => t.dirty()).count()
      let title = if count == 1 {
        "1 unsaved note"
      } else {
        "\{count} unsaved notes"
      }
      (
        title, "Cancel to save your notes first, or discard the changes and quit.",
      )
    }
    Reload =>
      (
        "Reload “\{tab.name()}”?",
        "This will discard your unsaved changes and read the file from disk.",
      )
    Overwrite(path, _, _) => ("Replace the existing file?", path)
    Path(save, _) =>
      (if save { "Save As" } else { "Open file" }, "Enter the file path")
  }
  let dialog = @ui.div()
    .flex_col()
    .gap(13)
    .rounded(12)
    .shadow_lg()
    .p(18)
    .w((width - 20).max(0).min(398))
    .bg(c.paper)
    .border(1)
    .border_color(c.rule)
    .child(@ui.div().text_size(16).font_weight(600).child(title))
    .child(
      @ui.div().text_size(13).line_height(19).text_color(c.muted).child(details),
    )
  if prompt is Path(_, _) {
    ignore(
      dialog.child(
        @ui.div().h(28).flex_row().child(self.field(self.location, c, w)),
      ),
    )
  }
  let buttons = @ui.div()
    .flex_row()
    .flex_wrap()
    .justify_end()
    .gap(6)
    .child(self.button(c, "cancel", "Cancel", Cancel))
  if prompt is CloseTab {
    ignore(buttons.child(self.button(c, "discard", "Don’t Save", Discard)))
  }
  let label = match prompt {
    Quit => "Discard and quit"
    CloseTab | Path(true, _) => "Save"
    Path(false, _) => "Open"
    Overwrite(_, _, _) => "Replace"
    Reload => "Reload"
  }
  ignore(
    buttons.child(
      self.button(
        c,
        "confirm",
        label,
        if prompt is Quit {
          Discard
        } else {
          Confirm
        },
        active=true,
      ),
    ),
  )
  @ui.div()
  .absolute()
  .top(0)
  .left(0)
  .size_full()
  .id("modal")
  .occlude()
  .bg(@scene.rgba(0x00000055U))
  .flex_col()
  .justify_center()
  .items_center()
  .track_focus(self.modal_focus)
  .child(dialog.child(buttons))
}

///|
impl @ui.Render for Notepad with fn render(self, w, _) {
  let (width, height) = w.viewport_size()
  let c = self.palette(w)
  let tab = self.current()
  if @native.platform() == 1 {
    let suffix = if tab.dirty() { "* - Notepad" } else { " - Notepad" }
    @native.sync_menu(
      tab.name() + suffix,
      self.prefs.autosave,
      self.prefs.wrap,
      self.prefs.numbers,
    )
  }
  let root = @ui.div()
    .size_full()
    .flex_col()
    .text_size(12.5)
    .bg(c.paper)
    .text_color(c.ink)
    .overflow_hidden()
    .on_key_down((e, win, _) => self.key(e.keystroke, win))
    .on_drop(@ui.external_paths, (files, win, _) => {
      if self.modal is None {
        self.open(files.paths, win)
      }
    })
    .child(self.strip(c, width, w))
    .child(self.toolbar(c, width))
  if self.bar != Hidden {
    ignore(root.child(self.search_bar(c, w, width)))
  }
  if tab.conflict {
    ignore(root.child(self.disk_banner(c)))
  }
  let body = @ui.div()
    .flex_1()
    .min_h(0)
    .flex_col()
    .overflow_hidden()
    .child(
      tab.editor.element(c.style(self.prefs), hits=self.hits, window=w, on_change=() => {
        self.menu = None
        self.status = ""
        self.refresh_search()
      }),
    )
  if tab.path is None &&
    tab.doc().text().is_empty() &&
    width >= 225 &&
    height >= 350 &&
    self.bar == Hidden {
    ignore(body.child(shortcuts(c, width)))
  }
  ignore(root.child(body).child(self.status_bar(c, width)))
  if self.menu is Some(menu) {
    ignore(root.child(self.dropdown(c, menu, width, height)))
  }
  if self.modal is Some(prompt) {
    ignore(root.child(self.dialog(c, prompt, w, width)))
  }
  root.into_any()
}
