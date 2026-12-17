///|
/// 分字段保存高精度时间戳。即使长度和修改时间不变，也能通过 ctime 检测文件替换。
#derive(Eq, ToJson, @json.FromJson)
priv struct Stamp {
  modified : (Int64, Int32)
  changed : (Int64, Int32)
  size : Int64
}

///|
fn stamp(path : String) -> Stamp? raise {
  if !@fs.path_exists(path) {
    return None
  }
  guard @fs.kind(path, follow_symlink=false) is Regular else {
    fail("Not a regular file: \{path}")
  }
  let m = @fs.mtime(path)
  let c = @fs.ctime(path)
  Some({
    modified: (m.sec(), m.nsec()),
    changed: (c.sec(), c.nsec()),
    size: @fs.file_size(path),
  })
}

///|
priv struct DiskText {
  text : String
  version : Stamp?
  bom : Bool
  crlf : Bool
}

///|
fn read_file(path : String) -> DiskText raise {
  let version = stamp(path)
  guard version is Some(_) else { fail("File missing: \{path}") }
  let data = @fs.read_file(path)
  guard stamp(path) == version else { fail("File changed while opening") }
  let bom = data.length() >= 3 && data[:3] == b"\xef\xbb\xbf"[:]
  let raw = @utf8.decode(data[if bom { 3 } else { 0 }:], ignore_bom=true) catch {
    _ => fail("Not valid UTF-8: \{path}")
  }
  guard !raw.contains_char('\u0000') else { fail("Binary file: \{path}") }
  let crlf = raw.contains("\r\n")
  {
    text: if crlf {
      raw.replace_all(old="\r\n", new="\n")
    } else {
      raw
    },
    version,
    bom,
    crlf,
  }
}

///|
fn make_parent(path : String) -> Unit raise {
  let parent = @path.Path(path).dirname().to_string()
  if !@fs.path_exists(parent) && parent != path {
    make_parent(parent)
    @fs.create_dir(parent)
  }
}

///|
/// 失败的写入不影响目标文件。再次核对版本，捕获大文档编码和同步期间的外部修改。
fn write_atomic(path : String, data : Bytes, expected : Stamp?) -> Stamp? raise {
  guard @env.rand(16) is Some(bytes) else {
    fail("Cannot generate a temporary file name")
  }
  let temp = @path.Path(path)
    .dirname()
    .join(@path.Path(".notepad-\{@uuid.from_bytes(bytes)}.tmp"))
    .to_string()
  let file = @fs.create(temp, allow_existing=false, permission=0o600)
  errdefer (if @fs.path_exists(temp) {
    @fs.remove_file(temp) catch {
      IOError(msg) => println("Cannot remove \{temp}: \{msg}")
    }
  })
  {
    defer file.close()
    file.write(data)
    file.sync()
  }
  guard stamp(path) == expected else { fail("Changed on disk: \{path}") }
  @native.publish(temp, path, expected is Some(_))
  stamp(path)
}

///|
priv struct Tab {
  editor : @editor.Editor
  mut path : String?
  mut saved : String?
  mut version : Stamp?
  crlf : Bool
  bom : Bool
  mut conflict : Bool
}

///|
fn Tab::blank(app : @ui.App) -> Tab {
  {
    editor: @editor.Editor::new(app),
    path: None,
    saved: Some(""),
    version: None,
    crlf: false,
    bom: false,
    conflict: false,
  }
}

///|
fn Tab::load(path : String, app : @ui.App) -> Tab raise {
  let f = read_file(path)
  {
    editor: @editor.Editor::new(app, text=f.text),
    path: Some(path),
    saved: Some(f.text),
    version: f.version,
    crlf: f.crlf,
    bom: f.bom,
    conflict: false,
  }
}

///|
fn Tab::name(self : Tab) -> String {
  match self.path {
    Some(path) => @path.Path(path).basename().to_owned()
    None => "Untitled"
  }
}

///|
fn Tab::doc(self : Tab) -> @editing.Document {
  self.editor.document()
}

///|
fn Tab::dirty(self : Tab) -> Bool {
  match self.saved {
    Some(text) => self.doc().committed() != text
    None => true
  }
}

///|
fn Tab::changed(self : Tab) -> Bool {
  if self.path is Some(path) {
    let actual = stamp(path) catch { _ => return true }
    actual != self.version
  } else {
    false
  }
}

///|
fn Tab::save(self : Tab, path : String, expected : Stamp?) -> Unit raise {
  let text = self.doc().committed()
  guard !text.contains_char('\u0000') else {
    fail("Text contains a null character")
  }
  let output = if self.crlf {
    text.replace_all(old="\n", new="\r\n")
  } else {
    text
  }
  let version = write_atomic(path, @utf8.encode(output, bom=self.bom), expected)
  self.version = version
  self.saved = Some(text)
  self.path = Some(path)
  self.conflict = false
  self.doc().break_group()
}

///|
#derive(Eq, ToJson, @json.FromJson)
priv struct Preferences {
  theme : String
  font : String
  size : Int32
  numbers : Bool
  wrap : Bool
  autosave : Bool
}

///|
#derive(Eq, ToJson, @json.FromJson)
priv struct Bookmark {
  path : String?
  cursor : Int32
  draft : String?
  version : Stamp?
  crlf : Bool
  bom : Bool
}

///|
#derive(Eq, ToJson, @json.FromJson)
priv struct Session {
  prefs : Preferences
  recent : Array[String]
  tabs : Array[Bookmark]
  active : Int32
}

///|
fn default_session() -> Session {
  {
    prefs: {
      theme: "System",
      font: if @native.platform() == 1 {
        "Menlo"
      } else {
        "monospace"
      },
      size: 16,
      numbers: true,
      wrap: true,
      autosave: false,
    },
    recent: [],
    tabs: [],
    active: 0,
  }
}

///|
/// 写入新检查点前先保留无法读取的会话数据。
fn read_session(path : String, version : Stamp?) -> (Session, String) raise {
  if version is None {
    return (default_session(), "")
  }
  let raw = @fs.read_file(path)
  guard stamp(path) == version else { fail("Session changed while loading") }
  let session : Session = @json.from_json(@json.parse(@utf8.decode(raw))) catch {
    _ => {
      let backup = path + ".damaged-\{@env.now()}"
      ignore(write_atomic(backup, raw, None))
      return (
        default_session(),
        "Invalid session, original preserved at \{backup}",
      )
    }
  }
  (session, "")
}

///|
/// 恢复未保存标签页时保留上次已知的磁盘版本，避免自动保存覆盖更新的外部修改。
fn Bookmark::reopen(self : Bookmark, app : @ui.App) -> Tab raise {
  let tab = match (self.draft, self.path) {
    (Some(text), path) => {
      let tab : Tab = {
        editor: @editor.Editor::new(app, text~),
        path,
        saved: None,
        version: self.version,
        crlf: self.crlf,
        bom: self.bom,
        conflict: false,
      }
      tab.conflict = tab.changed()
      tab
    }
    (None, Some(path)) => Tab::load(path, app)
    (None, None) => Tab::blank(app)
  }
  tab.doc().move_to(self.cursor)
  tab
}

///|
fn Notepad::snapshot(self : Notepad, discard : Bool) -> Session {
  let tabs = []
  let mut active = 0
  for i, t in self.tabs {
    let draft = if !discard && t.dirty() {
      Some(t.doc().committed())
    } else {
      None
    }
    if t.path is None && draft is None {
      continue
    }
    if i == self.active {
      active = tabs.length()
    }
    tabs.push(Bookmark::{
      path: t.path,
      cursor: t.doc().cursor(),
      draft,
      version: t.version,
      crlf: t.crlf,
      bom: t.bom,
    })
  }
  { prefs: self.prefs, recent: self.recent.copy(), tabs, active, }
}

///|
/// 原子写入同一份清单，确保多次崩溃后标签顺序、未保存内容和设置仍一致。启动时保留恢复文件。
fn Notepad::checkpoint(self : Notepad, discard~ : Bool = false) -> Bool {
  let next = self.snapshot(discard)
  if self.previous == Some(next) {
    return true
  }
  try {
    make_parent(self.config)
    self.config_stamp = write_atomic(
      self.config,
      @utf8.encode(@json.to_json(next).stringify()),
      self.config_stamp,
    )
    self.previous = Some(next)
    true
  } catch {
    e => {
      self.status = "Recovery save failed: \{e}"
      false
    }
  }
}

///|
fn Notepad::poll_files(self : Notepad, save : Bool) -> Bool {
  let mut changed = false
  for t in self.tabs {
    if t.path is Some(path) {
      if !t.conflict && t.changed() {
        t.conflict = true
        changed = true
      }
      if save &&
        self.modal is None &&
        self.prefs.autosave &&
        !t.conflict &&
        t.dirty() &&
        t.doc().marked() is None {
        try {
          t.save(path, t.version)
          self.status = "Autosaved \{t.name()}"
        } catch {
          e => self.status = "Autosave failed: \{e}"
        }
        changed = true
      }
    }
  }
  if save && !self.checkpoint() {
    changed = true
  }
  changed
}
