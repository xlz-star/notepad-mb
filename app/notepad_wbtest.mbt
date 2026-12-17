///|
fn scratch() -> String raise {
  guard @env.rand(16) is Some(bytes) else { fail("randomness unavailable") }
  let root = @env.get_env_var("NOTEPAD_SCREENSHOTS").unwrap_or("_build")
  let dir = root + "/notes-" + @uuid.from_bytes(bytes).to_string()
  make_parent(dir)
  @fs.create_dir(dir)
  dir
}

///|
fn cleanup(dir : String) -> Unit {
  try {
    for file in @fs.read_dir(dir) {
      @fs.remove_file(dir + "/" + file)
    }
    @fs.remove_dir(dir)
  } catch {
    IOError(msg) => abort(msg)
  }
}

///|
fn key(w : @ui.Window, k : String) -> Unit {
  ignore(
    w.dispatch_key_down({ keystroke: @ui.Keystroke::parse(k), is_held: false, }),
  )
}

///|
fn frame(
  w : @ui.Window,
  name~ : String = "",
  width~ : Int32 = 900,
  height~ : Int32 = 620,
) -> Unit raise {
  ignore(w.render_root(Float::from_int(width), Float::from_int(height), 1))
  if !name.is_empty() && @env.get_env_var("NOTEPAD_SCREENSHOTS") is Some(dir) {
    let pixels = @gpu.render_offscreen(
      w.scene(),
      w.atlas(),
      background,
      width.reinterpret_as_uint(),
      height.reinterpret_as_uint(),
    )
    let image = @raster.Image::of(width, height, Rgba8, pixels)
    @fs.write_file(
      dir + "/" + name + ".png",
      @png.encode(image, options=@png.EncodeOptions::fast()),
    )
  }
}

///|
test "restoring a crash keeps unsaved versions, external edits and the active tab separate" {
  let dir = scratch()
  defer cleanup(dir)
  let app = @ui.App::new()
  let w = @ui.Window::new(app)
  let config = dir + "/session.json"
  let path = dir + "/prior.txt"
  @fs.write_file(path, b"\xef\xbb\xbfA\r\nB")
  let np = Notepad::new(app, config, {})
  np.open([path, path], w)
  assert_eq(np.tabs.length(), 1)
  assert_eq(np.current().doc().text(), "A\nB")
  np.current().doc().move_to(3)
  np.current().doc().insert("C")
  np.run(NewTab, w)
  np.current().doc().insert("other note")
  assert_true(np.checkpoint())
  @fs.write_file(path, b"outside change")
  let after = Notepad::new(app, config, {})
  assert_eq(after.tabs.length(), 2)
  assert_eq(after.current().doc().text(), "other note")
  assert_eq(after.tabs[0].doc().cursor(), 4)
  assert_eq(after.tabs[0].doc().text(), "A\nBC")
  assert_true(after.tabs[0].conflict)
  after.run(Auto, w)
  after.run(Select(0), w)
  ignore(after.poll_files(true))
  after.run(Save, w)
  assert_eq(@fs.read_file(path), b"outside change")
  after.run(Keep, w)
  ignore(after.poll_files(true))
  assert_eq(@fs.read_file(path), b"\xef\xbb\xbfA\r\nBC")
  let again = Notepad::new(app, config, {})
  assert_false(again.current().dirty())
  assert_eq(again.current().doc().cursor(), 4)
  assert_true(again.tabs[1].dirty())
  again.close(1, w)
  again.run(Discard, w)
  let clean = Notepad::new(app, config, {})
  assert_eq(clean.tabs.length(), 1)
  assert_false(clean.current().dirty())
}

///|
test "unsupported or disappearing files and stale overwrite prompts do not clobber data" {
  let dir = scratch()
  defer cleanup(dir)
  let app = @ui.App::new()
  let w = @ui.Window::new(app)
  let np = Notepad::new(app, dir + "/session.json", {})
  let path = dir + "/target.txt"
  @fs.write_file(path, b"\xff\xfe")
  np.open([path], w)
  assert_eq(np.current().path, None)
  np.current().doc().insert("unsaved")
  np.save_as(path, true, w)
  assert_true(np.modal is Some(Overwrite(_, _, true)))
  @fs.write_file(path, b"newer data")
  np.run(Confirm, w)
  assert_eq(@fs.read_file(path), b"newer data")
  assert_eq(np.current().doc().text(), "unsaved")
  assert_true(np.current().dirty())
  np.open([path], w)
  np.current().doc().insert("local")
  @fs.remove_file(path)
  np.run(Auto, w)
  ignore(np.poll_files(true))
  assert_false(@fs.path_exists(path))
  assert_true(np.current().conflict)
}

///|
test "window dispatch supports IME, replacement, undo, narrow layouts and close veto" {
  let dir = scratch()
  defer cleanup(dir)
  let app = @ui.App::new()
  ignore(app.text_system().load_system_fonts())
  let w = @ui.Window::new(app)
  w.set_active(true)
  let np = install(w, app, dir + "/session.json", @native.fonts()).read(app)
  frame(w, name="notepad-empty")
  w.dispatch_ime_preedit("ni", Some((2, 2)))
  frame(w)
  assert_eq(np.current().doc().marked(), Some((0, 2)))
  assert_true(w.ime_cursor_bounds() is Some(_))
  w.dispatch_ime_commit("你好")
  key(w, "ctrl-z")
  assert_eq(np.current().doc().text(), "")
  key(w, "ctrl-y")
  assert_eq(np.current().doc().text(), "你好")
  key(w, "ctrl-n")
  frame(w)
  w.dispatch_ime_commit(
    "Field notes · 植物园\n\nSaturday, 8:30 AM\nMeet by the greenhouse. Bring a pencil, a sketchbook and the trail map.\n\nRoute\n  1. Follow the north trail through the cedar grove.\n  2. Stop by the pond for water lilies.\n  3. Compare the trail sketches at the café.\n\nRemember to return the map before closing.",
  )
  key(w, "ctrl-alt-f")
  frame(w)
  w.dispatch_ime_commit("trail")
  assert_eq(np.hits.length(), 3)
  assert_eq(np.current().doc().selected().to_owned(), "trail")
  key(w, "tab")
  frame(w)
  w.dispatch_ime_commit("path")
  frame(w, name="notepad-search")
  np.run(ReplaceAll, w)
  assert_false(np.current().doc().text().contains("trail"))
  key(w, "escape")
  frame(w)
  key(w, "ctrl-z")
  assert_true(np.current().doc().text().contains("trail"))
  key(w, "ctrl-l")
  frame(w)
  w.dispatch_ime_commit("7")
  key(w, "enter")
  frame(w)
  assert_eq(np.current().doc().line_col(), (7, 1))
  np.run(Palette("Tokyo Night"), w)
  frame(w, width=380, height=542, name="notepad-compact")
  assert_false(w.can_close())
  frame(w, name="notepad-protection")
  assert_false(w.accepts_text_input())
  key(w, "escape")
  frame(w)
  assert_true(w.accepts_text_input())
  assert_eq(np.tabs[0].doc().text(), "你好")
}

///|
fn click(w : @ui.Window, x : Float, y : Float) -> Unit {
  let position : @ui.Point = { x, y, }
  let modifiers = @ui.Modifiers::none()
  w.dispatch_mouse_event(Move({ position, modifiers, }))
  w.dispatch_mouse_event(Down({ button: Left, position, modifiers, }))
  w.dispatch_mouse_event(Up({ button: Left, position, modifiers, }))
}

///|
test "file drop, tab drag, middle click and reload honor active document identity" {
  let dir = scratch()
  defer cleanup(dir)
  let app = @ui.App::new()
  ignore(app.text_system().load_system_fonts())
  let w = @ui.Window::new(app)
  let np = install(w, app, dir + "/session.json", {}).read(app)
  let a = dir + "/one.txt"
  let b = dir + "/two.txt"
  @fs.write_file(a, b"one")
  @fs.write_file(b, b"two")
  frame(w)
  let pos : @ui.Point = { x: 70, y: 20, }
  w.dispatch_file_drop(Entered(paths=[a, b], position=pos))
  w.dispatch_file_drop(Submit(paths=[a, b], position=pos))
  frame(w)
  assert_eq(np.current().doc().text(), "two")
  click(w, 814, 54)
  frame(w, name="notepad-themes")
  click(w, 751, 119)
  frame(w)
  assert_eq(np.prefs.theme, "Dark+")
  let target : @ui.Point = { x: 230, y: 20, }
  let modifiers = @ui.Modifiers::none()
  w.dispatch_mouse_event(Down({ button: Left, position: pos, modifiers, }))
  w.dispatch_mouse_event(Move({ position: target, modifiers, }))
  frame(w)
  w.dispatch_mouse_event(Up({ button: Left, position: target, modifiers, }))
  frame(w)
  assert_eq(np.tabs[0].doc().text(), "two")
  assert_eq(np.active, 0)
  w.dispatch_mouse_event(Up({ button: Middle, position: target, modifiers, }))
  assert_eq(np.tabs.length(), 1)
  @fs.write_file(b, b"external")
  ignore(np.poll_files(false))
  frame(w, name="notepad-disk")
  np.run(ReloadFile, w)
  assert_eq(np.current().doc().text(), "external")
  assert_true(w.can_close())
}

///|
test "timed and blur autosave omit composition and stale generations" {
  let dir = scratch()
  defer cleanup(dir)
  let app = @ui.App::new()
  let mut now = 0.0
  app.set_clock(() => now)
  let w = @ui.Window::new(app)
  let np = install(w, app, dir + "/session.json", {}).read(app)
  let path = dir + "/new.txt"
  np.current().doc().insert("first")
  np.save_as(path, false, w)
  np.run(Auto, w)
  np.current().doc().insert(" second")
  for _ in 0..<5 {
    now += 1000
    ignore(app.poll_background())
  }
  assert_eq(@fs.read_file(path), b"first second")
  w.set_active(true)
  np.current().doc().insert(" third")
  w.set_active(false)
  assert_eq(@fs.read_file(path), b"first second third")
  w.set_active(true)
  np.current().doc().preedit(None, "ni", None)
  w.set_active(false)
  assert_eq(@fs.read_file(path), b"first second third")
  w.set_active(true)
  np.current().doc().insert("你")
  @fs.write_file(path, b"someone else")
  w.set_active(false)
  assert_eq(@fs.read_file(path), b"someone else")
  assert_true(np.current().conflict)
}

///|
test "unreadable sessions are preserved and cannot be overwritten by a tab" {
  let dir = scratch()
  defer cleanup(dir)
  let app = @ui.App::new()
  let w = @ui.Window::new(app)
  let config = dir + "/session.json"
  let raw = b"{\"tabs\":[{\"draft\":\"important text\""
  @fs.write_file(config, raw)
  let np = Notepad::new(app, config, {})
  np.current().doc().insert("fresh draft")
  assert_true(np.checkpoint())
  let backups = @fs.read_dir(dir).filter(name => {
    name.has_prefix("session.json.damaged-")
  })
  assert_eq(backups.length(), 1)
  assert_eq(@fs.read_file(dir + "/" + backups[0]), raw)
  np.save_as(config, false, w)
  assert_true(np.modal is None)
  assert_true(np.current().path is None)
  assert_eq(Notepad::new(app, config, {}).current().doc().text(), "fresh draft")
}

///|
test "save as a new document resolves aliases and preserves a pending discard" {
  let dir = scratch()
  defer cleanup(dir)
  let app = @ui.App::new()
  let w = @ui.Window::new(app)
  let np = Notepad::new(app, dir + "/session.json", {})
  let path = dir + "/first.txt"
  np.current().doc().insert("first")
  np.save_as(dir + "/./first.txt", false, w)
  np.open([path], w)
  assert_eq(np.tabs.length(), 1)
  np.run(Auto, w)
  np.current().doc().insert(" extra")
  np.close(0, w)
  ignore(np.poll_files(true))
  np.run(Discard, w)
  assert_eq(@fs.read_file(path), b"first")
}

///|
test "single long paragraph wraps, scrolls and accepts navigation between frames" {
  let dir = scratch()
  defer cleanup(dir)
  let app = @ui.App::new()
  ignore(app.text_system().load_system_fonts())
  let w = @ui.Window::new(app)
  let np = install(w, app, dir + "/session.json", {}).read(app)
  frame(w, width=340, height=300)
  let doc = np.current().doc()
  let text = "long paragraph ".repeat(75)
  w.dispatch_ime_commit(text)
  key(w, "up")
  assert_true(doc.cursor() > 0 && doc.cursor() < text.length())
  key(w, "ctrl-home")
  frame(w, width=340, height=300)
  let position : @ui.Point = { x: 70, y: 110, }
  w.dispatch_mouse_event(
    ScrollWheel({
      position,
      delta_x: 0,
      delta_y: -280,
      modifiers: @ui.Modifiers::none(),
      touch_phase: Moved,
      precise: true,
    }),
  )
  frame(w, width=340, height=300)
  click(w, 70, 110)
  assert_true(doc.cursor() > 100)
  key(w, "ctrl-a")
  w.dispatch_ime_commit("short")
  frame(w, width=340, height=300)
  assert_eq(doc.text(), "short")
  assert_true(w.ime_cursor_bounds() is Some(_))
}
