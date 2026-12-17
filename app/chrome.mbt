///|
let drag_tab : @ui.DragType[Int32] = @ui.DragType::new()

///|
priv struct Preview {
  name : String
  colors : Palette
}

///|
impl @ui.Render for Preview with fn render(self, _, _) {
  @ui.div()
  .h(30)
  .px(12)
  .max_w(200)
  .rounded(5)
  .border(1)
  .border_color(self.colors.accent)
  .bg(self.colors.paper)
  .text_color(self.colors.ink)
  .text_size(13)
  .shadow_md()
  .flex_row()
  .items_center()
  .truncate()
  .child(self.name)
  .into_any()
}

///|
fn Notepad::button(
  self : Notepad,
  c : Palette,
  id : String,
  label : String,
  command : Command,
  active~ : Bool = false,
  width~ : Float = 0,
) -> @ui.Div {
  let button = @ui.div()
    .id(id)
    .h(26)
    .flex_none()
    .flex_row()
    .items_center()
    .justify_center()
    .rounded(5)
    .cursor_pointer()
    .text_size(12.5)
    .font_weight(if active { 600 } else { 450 })
    .bg(if active { { ..c.accent, a: 0.14, } } else { @scene.transparent })
    .text_color(if active { c.accent } else { c.ink })
    .hover(style => {
      style.bg(if active { { ..c.accent, a: 0.23, } } else { c.input })
    })
    .active(style => style.bg({ ..c.accent, a: 0.28, }))
    .on_click((_, w, _) => {
      w.stop_propagation()
      self.run(command, w)
    })
  if width > 0 {
    ignore(button.w(width))
  } else {
    ignore(button.px(8))
  }
  if command is Toggle(Recent | Size | Theme | Font) {
    ignore(
      button.border(1).border_color(if active { c.accent } else { c.rule }),
    )
  }
  button.child(@ui.div().min_w(0).truncate().child(label))
}

///|
fn Notepad::strip(
  self : Notepad,
  c : Palette,
  width : Float,
  win : @ui.Window,
) -> @ui.Div {
  let count = self.tabs.length()
  let fit = (width - 48) / Float::from_int(count)
  let pitch = fit.clamp(min=118, max=164)
  if self.reveal_tab {
    let x = Float::from_int(self.active) * pitch
    let left = self.tab_scroll.offset_x()
    if left > x {
      self.tab_scroll.scroll_to_x(x)
    } else if left + width - 48 < x + pitch {
      self.tab_scroll.scroll_to_x(x + pitch - width + 48)
    }
    self.reveal_tab = false
  }
  let tabs = @ui.div()
    .id("tabs")
    .flex_row()
    .gap(2)
    .h(32)
    .items_end()
    .min_w(0)
    .max_w((width - 46).max(0))
    .overflow_x_scroll(self.tab_scroll)
    .hide_scrollbars()
  for i, t in self.tabs {
    let active = i == self.active
    let dirty = t.dirty()
    let id = "tab-\{i}"
    let name = t.name()
    let dot = dirty && !win.is_group_hovered(id)
    let close = @ui.div()
      .id("close-\{i}")
      .size(21)
      .flex_none()
      .rounded(4)
      .flex_row()
      .items_center()
      .justify_center()
      .text_size(if dot { 11 } else { 16 })
      .text_color(
        if dot {
          c.accent
        } else if active {
          c.muted
        } else {
          @scene.transparent
        },
      )
      .group_hover(id, s => s.text_color(c.ink))
      .hover(s => s.bg(c.input))
      .on_click((_, w, _) => {
        w.stop_propagation()
        self.run(Close(i), w)
      })
      .child(if dot { "●" } else { "×" })
    let tab = @ui.div()
      .id(id)
      .group(id)
      .w(pitch - 2)
      .h(31)
      .flex_none()
      .flex_row()
      .items_center()
      .gap(6)
      .pl(11)
      .pr(5)
      .corner_radii({
        top_left: 6,
        top_right: 6,
        bottom_left: 0,
        bottom_right: 0,
      })
      .bg(if active { c.paper } else { c.tab })
      .border_t(2)
      .border_color(if active { c.accent } else { @scene.transparent })
      .text_color(if active { c.ink } else { c.muted })
      .text_size(12.5)
      .cursor_pointer()
      .hover(s => s.text_color(c.ink))
      .on_click((_, w, _) => self.run(Select(i), w))
      .on_mouse_up(Middle, (_, w, _) => {
        w.stop_propagation()
        self.run(Close(i), w)
      })
      .on_drag(drag_tab, i, (_, _, _, app) => {
        app.new_entity(_ => Preview::{ name, colors: c, })
      })
      .drag_over(drag_tab, (s, _, _, _) => s.bg({ ..c.accent, a: 0.25, }))
      .on_drop(drag_tab, (from, w, _) => {
        if self.modal is None {
          self.reorder(from, i, w)
        }
      })
      .child(@ui.div().flex_1().min_w(0).truncate().child(name))
      .child(close)
    ignore(tabs.child(tab))
  }
  @ui.div()
  .id("strip")
  .h(37)
  .flex_none()
  .flex_row()
  .items_end()
  .px(8)
  .gap(3)
  .bg(c.bar)
  .child(tabs)
  .child(self.button(c, "new-tab", "+", NewTab, width=27).mb(2).text_size(18))
}

///|
fn divider(c : Palette) -> @ui.Div {
  @ui.div().flex_none().w(1).h(16).mx(4).bg(c.rule)
}

///|
fn Notepad::toolbar(self : Notepad, c : Palette, width : Float) -> @ui.Div {
  let p = self.prefs
  let row = @ui.div()
    .id("tools")
    .h(38)
    .flex_none()
    .flex_row()
    .items_center()
    .px(7)
    .gap(3)
    .bg(c.paper)
    .border_b(1)
    .border_color(c.rule)
    .overflow_hidden()
  let add = (child : @ui.Div) => ignore(row.child(child))
  if width >= 286 {
    add(self.button(c, "new", "New", NewTab, width=44))
  }
  if width >= 188 {
    add(self.button(c, "open", "Open", Open, width=48))
  }
  if width >= 140 {
    add(self.button(c, "save", "Save", Save, width=46))
  }
  if width >= 355 {
    add(
      self.button(
        c,
        "recent",
        "Recent ▾",
        Toggle(Recent),
        active=self.menu == Some(Recent),
        width=72,
      ),
    )
  }
  if width >= 725 {
    add(divider(c))
    add(
      self.button(
        c,
        "font",
        p.font + " ▾",
        Toggle(Font),
        active=self.menu == Some(Font),
        width=96,
      ),
    )
    add(
      self.button(
        c,
        "size",
        "\{p.size} pt ▾",
        Toggle(Size),
        active=self.menu == Some(Size),
        width=66,
      ),
    )
  }
  if width >= 440 {
    add(divider(c))
    add(self.button(c, "wrap", "Wrap", Wrap, active=p.wrap, width=52))
    add(
      self.button(
        c,
        "lines",
        if width >= 780 {
          "Line numbers"
        } else {
          "Lines"
        },
        Lines,
        active=p.numbers,
        width=if width >= 780 { 98 } else { 52 },
      ),
    )
  }
  if width >= 870 {
    add(self.button(c, "time", "Date/Time", DateTime, width=79))
  }
  add(@ui.div().flex_1().min_w(0))
  if width >= 235 {
    add(
      self.button(
        c,
        "find",
        "Find",
        Bar(Find(false)),
        width=44,
        active=self.bar is Find(_),
      ),
    )
  }
  if width >= 540 {
    add(
      self.button(
        c,
        "theme",
        p.theme + " ▾",
        Toggle(Theme),
        width=if width >= 950 { 130 } else { 92 },
        active=self.menu == Some(Theme),
      ),
    )
  }
  add(
    self.button(
      c,
      "more",
      "•••",
      Toggle(More),
      active=self.menu == Some(More),
      width=32,
    ),
  )
  row
}

///|
fn Notepad::dropdown(
  self : Notepad,
  c : Palette,
  menu : Menu,
  width : Float,
  height : Float,
) -> @ui.Div {
  let max_w = (width - 12).max(0)
  let w = max_w.min(
    match menu {
      Recent => 354
      Font => 248
      Size => 110
      _ => 214
    },
  )
  let left = match menu {
    Recent => 154.0F
    Font => 244.0F
    Size => 342.0F
    _ => width - w - 6
  }
  let top = if height < 190 { 6.0F } else { 72.0F }
  let box = @ui.div()
    .id("menu")
    .absolute()
    .top(top)
    .left(left.min(width - w - 6).max(6))
    .w(w)
    .max_h((height - top - 6).max(0).min(402))
    .flex_col()
    .p(4)
    .overflow_y_scroll(self.menu_scroll)
    .rounded(7)
    .bg(c.paper)
    .border(1)
    .border_color(c.rule)
    .occlude()
    .shadow_lg()
    .on_mouse_down_out((_, win, _) => {
      self.menu = None
      win.stop_propagation()
      win.refresh()
    })
  let add = (label : String, command : Command, selected : Bool) => {
    ignore(
      box.child(
        self
        .button(c, "menu-" + label, label, command, active=selected)
        .justify_start()
        .w_full()
        .h(28),
      ),
    )
  }
  let p = self.prefs
  match menu {
    Recent => {
      if self.recent.is_empty() {
        ignore(
          box.child(
            @ui.div().p(10).text_color(c.muted).child("No recent files"),
          ),
        )
      }
      for path in self.recent {
        add(path, RecentFile(path), self.current().path == Some(path))
      }
    }
    Font => {
      let names = self.fonts.keys().collect()
      names.sort_by_key(s => s.to_lower())
      add("monospace", Face("monospace"), p.font == "monospace")
      for name in names {
        add(name, Face(name), name == p.font)
      }
    }
    Size =>
      for size in [10, 12, 14, 16, 18, 20, 24, 28, 32, 48] {
        add("\{size} pt", Points(size), size == p.size)
      }
    Theme => {
      add("System", Palette("System"), p.theme == "System")
      for name in palettes.keys() {
        add(name, Palette(name), name == p.theme)
      }
    }
    More => {
      add("New tab", NewTab, false)
      add("Open…", Open, false)
      add("Recent files…", Toggle(Recent), false)
      add("Save", Save, false)
      add("Save As…", SaveAs, false)
      add(
        if p.autosave {
          "✓  Autosave"
        } else {
          "Autosave"
        },
        Auto,
        p.autosave,
      )
      add("Close tab", Close(self.active), false)
      add("Undo", Action("z"), false)
      add("Redo", Action("y"), false)
      add("Cut", Action("x"), false)
      add("Copy", Action("c"), false)
      add("Paste", Action("v"), false)
      add("Select all", Action("a"), false)
      add("Find…", Bar(Find(false)), false)
      add("Replace…", Bar(Find(true)), false)
      add("Go to line…", Bar(Goto), false)
      add("Insert date and time", DateTime, false)
      add("Word wrap", Wrap, p.wrap)
      add("Line numbers", Lines, p.numbers)
      add("Font…", Toggle(Font), false)
      add("Font size…", Toggle(Size), false)
      add("Theme…", Toggle(Theme), false)
      add("Toggle dark theme", DarkMode, c.dark)
      add("Zoom in", Points(p.size + 2), false)
      add("Zoom out", Points(p.size - 2), false)
      add("Copy original GPUI project link", Source, false)
      add("Quit", Exit, false)
    }
  }
  box
}
