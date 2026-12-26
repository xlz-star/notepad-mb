///|
fn Notepad::field(
  self : Notepad,
  editor : @editor.Editor,
  c : Palette,
  w : @ui.Window,
  query~ : Bool = false,
) -> @ui.Div {
  @ui.div()
  .h(27)
  .flex_1()
  .min_w(0)
  .max_w(360)
  .flex_row()
  .items_stretch()
  .rounded(5)
  .border(1)
  .border_color(if editor.focused(w) { c.accent } else { c.rule })
  .bg(c.input)
  .px(6)
  .child(
    editor.element(c.style(self.prefs, field=true), window=w, on_change=() => {
      if query {
        self.query_changed(w)
      }
    }),
  )
}

///|
fn Notepad::search_bar(
  self : Notepad,
  c : Palette,
  w : @ui.Window,
  width : Float,
) -> @ui.Div {
  let block = @ui.div()
    .id("search")
    .flex_none()
    .flex_col()
    .gap(5)
    .px(8)
    .py(5)
    .bg(c.bar)
    .border_b(1)
    .border_color(c.rule)
  let row = @ui.div().h(28).flex_row().items_center().gap(4)
  let close = self
    .button(c, "dismiss", "×", Bar(Hidden), width=24)
    .text_size(17)
  match self.bar {
    Goto => {
      if width > 400 {
        ignore(row.child("Go to line"))
      }
      ignore(
        row
        .child(self.field(self.line, c, w))
        .child(self.button(c, "go", "Go", Go))
        .child(close),
      )
    }
    Find(replace) => {
      let compact = width < 565
      let narrow = width < 400
      let total = self.hits.length()
      let position = match
        self.hits.binary_search(self.current().doc().selection()) {
        Ok(i) => i + 1
        Err(_) => 0
      }
      let count = if self.query.document().text().is_empty() {
        ""
      } else if total == 0 {
        "No results"
      } else {
        "\{position} of \{total}"
      }
      ignore(row.child(self.field(self.query, c, w, query=true)))
      let tools = if narrow {
        @ui.div().h(26).flex_row().items_center().gap(3)
      } else {
        row
      }
      ignore(
        tools
        .child(
          self.button(
            c,
            "prev",
            if compact {
              "↑"
            } else {
              "Previous"
            },
            Step(true),
          ),
        )
        .child(
          self.button(
            c,
            "next",
            if compact {
              "↓"
            } else {
              "Next"
            },
            Step(false),
          ),
        )
        .child(
          self.button(
            c,
            "case",
            if compact {
              "Aa"
            } else {
              "Match case"
            },
            MatchCase,
            active=self.sensitive,
          ),
        ),
      )
      ignore(
        tools.child(
          @ui.div().text_color(c.muted).max_w(90).truncate().child(count),
        ),
      )
      if !replace {
        ignore(
          tools.child(
            self.button(
              c,
              "replace-bar",
              if compact {
                "⇄"
              } else {
                "Replace…"
              },
              Bar(Find(true)),
            ),
          ),
        )
      }
      if !replace || width < 960 {
        ignore(row.child(close))
      }
      if narrow {
        ignore(block.child(row).child(tools))
      }
      if replace {
        let actions = if width >= 960 {
          row
        } else {
          @ui.div().h(28).flex_row().gap(4).items_center()
        }
        ignore(
          actions
          .child(self.field(self.replacement, c, w))
          .child(self.button(c, "replace", "Replace", Replace))
          .child(
            self.button(
              c,
              "all",
              if compact {
                "All"
              } else {
                "Replace all"
              },
              ReplaceAll,
            ),
          ),
        )
        if narrow {
          return block.child(actions)
        }
        if width < 960 {
          return block.child(row).child(actions)
        }
        ignore(row.child(close))
      }
      if narrow {
        return block
      }
    }
    Hidden => ()
  }
  block.child(row)
}

///|
fn Notepad::disk_banner(self : Notepad, c : Palette) -> @ui.Div {
  @ui.div()
  .flex_none()
  .h(38)
  .flex_row()
  .items_center()
  .px(9)
  .gap(4)
  .bg(@scene.rgb(if c.dark { 0x534318U } else { 0xfff3cdU }))
  .child(
    @ui.div()
    .flex_1()
    .min_w(0)
    .truncate()
    .child("Changed on disk — " + self.current().name()),
  )
  .child(self.button(c, "reload", "Reload", ReloadFile))
  .child(self.button(c, "keep", "Keep mine", Keep))
  .child(self.button(c, "save-copy", "Save As…", SaveAs))
}

///|
fn Notepad::status_bar(self : Notepad, c : Palette, width : Float) -> @ui.Div {
  let tab = self.current()
  let doc = tab.doc()
  let (line, col) = doc.line_col()
  let row = @ui.div()
    .h(24)
    .flex_none()
    .px(10)
    .flex_row()
    .items_center()
    .gap(14)
    .bg(c.status)
    .text_color(c.label)
    .text_size(12)
    .overflow_hidden()
  let path = tab.path.unwrap_or("Untitled")
  let left = if self.status.is_empty() {
    path
  } else if width < 630 {
    self.status
  } else {
    self.status + "     " + path
  }
  ignore(row.child(@ui.div().flex_1().min_w(0).truncate().child(left)))
  if width >= 710 && self.prefs.autosave {
    ignore(row.child("Autosave"))
  }
  if width >= 220 {
    ignore(row.child("Ln \{line}, Col \{col}"))
  }
  if width >= 480 && !doc.selected().is_empty() {
    ignore(row.child("\{doc.selected().char_length()} selected"))
  }
  if width >= 364 {
    ignore(row.child("\{doc.characters()} chars"))
  }
  if width >= 560 {
    ignore(row.child("UTF-8").child(if tab.crlf { "CRLF" } else { "LF" }))
  }
  row
}
