///|
fn Notepad::refresh_search(self : Notepad) -> Unit {
  self.hits = if self.bar is Find(_) {
    @editing.find(
      self.current().doc().text(),
      self.query.document().text(),
      sensitive=self.sensitive,
    )
  } else {
    []
  }
}

///|
fn Notepad::step(
  self : Notepad,
  backward : Bool,
  w : @ui.Window,
  include_selection~ : Bool = false,
) -> Unit {
  if self.bar is Find(_) {
    self.current().doc().step(self.hits, backward~, include_selection~)
    self.current().editor.reveal_cursor(w)
  } else {
    self.show_bar(Find(false), w)
  }
}

///|
fn Notepad::query_changed(self : Notepad, w : @ui.Window) -> Unit {
  self.refresh_search()
  self.step(false, w, include_selection=true)
}

///|
fn Notepad::show_bar(self : Notepad, bar : Bar, w : @ui.Window) -> Unit {
  self.bar = bar
  match bar {
    Hidden => self.current().editor.activate(w)
    Goto => {
      self.line = @editor.Editor::new(w.app(), placeholder="Line number")
      self.line.activate(w)
    }
    Find(_) => {
      let seed = self.current().doc().selected()
      if !seed.is_empty() && !seed.contains_char('\n') {
        self.query = @editor.Editor::new(
          w.app(),
          text=seed.to_owned(),
          placeholder="Find",
        )
      }
      self.query.document().select(0, self.query.document().text().length())
      self.query.activate(w)
    }
  }
  self.refresh_search()
}

///|
fn Notepad::replace_one(self : Notepad, w : @ui.Window) -> Unit {
  let doc = self.current().doc()
  if self.hits.binary_search(doc.selection()) is Ok(_) {
    doc.insert(self.replacement.document().text())
    self.refresh_search()
  }
  self.step(false, w)
}

///|
fn Notepad::replace_all(self : Notepad, w : @ui.Window) -> Unit {
  let n = self
    .current()
    .doc()
    .replace_all(
      self.query.document().text(),
      self.replacement.document().text(),
      sensitive=self.sensitive,
    )
  self.status = "Replaced \{n}"
  self.refresh_search()
  self.current().editor.reveal_cursor(w)
}

///|
fn Notepad::goto(self : Notepad, w : @ui.Window) -> Unit {
  let n = @string.parse_int(self.line.document().text().trim()) catch { _ => 0 }
  guard n > 0 else {
    self.status = "Enter a positive line number"
    return
  }
  let doc = self.current().doc()
  doc.move_to(doc.line_start(n))
  self.status = ""
  self.show_bar(Hidden, w)
}
