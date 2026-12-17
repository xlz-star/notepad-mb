// 缓冲区和组字逻辑移植自 gpui-notepad 32d48947。
// Copyright (c) 2026 Ashutosh Swamy，MIT，见 LICENSE。

///|
/// 索引和选区使用 UTF-16 码元，与 Moonbow 一致。
priv struct Edit {
  at : Int32
  removed : String
  mut inserted : String
  before : (Int32, Int32)
}

///|
priv struct Composition {
  original : String
  before : (Int32, Int32)
  range : (Int32, Int32)
  marked : (Int32, Int32)
}

///|
struct Document {
  mut value : String
  mut anchor : Int32
  mut head : Int32
  mut rev : Int32
  mut composing : Composition?
  undo_stack : Array[Edit]
  redo_stack : Array[Edit]
  mut merging : Bool
  starts : Array[Int32]
  mut count : Int32?
}

///|
pub fn Document::new(text~ : String = "") -> Document {
  {
    value: text,
    anchor: 0,
    head: 0,
    rev: 0,
    composing: None,
    undo_stack: [],
    redo_stack: [],
    merging: false,
    starts: [],
    count: None,
  }
}

///|
pub fn Document::text(self : Document) -> String {
  self.value
}

///|
/// 排除组字中的文本，候选内容不会写入磁盘。
pub fn Document::committed(self : Document) -> String {
  match self.composing {
    Some(p) => p.original
    None => self.value
  }
}

///|
pub fn Document::marked(self : Document) -> (Int32, Int32)? {
  self.composing.map(p => p.marked)
}

///|
pub fn Document::anchor(self : Document) -> Int32 {
  self.anchor
}

///|
pub fn Document::cursor(self : Document) -> Int32 {
  self.head
}

///|
pub fn Document::revision(self : Document) -> Int32 {
  self.rev
}

///|
pub fn Document::selection(self : Document) -> (Int32, Int32) {
  (self.anchor.min(self.head), self.anchor.max(self.head))
}

///|
pub fn Document::selected(self : Document) -> StringView {
  let (a, b) = self.selection()
  self.value[a:b]
}

///|
fn offset(s : String, n : Int32) -> Int32 {
  let i = n.clamp(min=0, max=s.length())
  if i > 0 && i < s.length() && s.get_char(i) is None {
    i - 1
  } else {
    i
  }
}

///|
fn range(s : String, r : (Int32, Int32)) -> (Int32, Int32) {
  (offset(s, r.0.min(r.1)), offset(s, r.0.max(r.1)))
}

///|
fn splice(text : String, a : Int32, b : Int32, insert : String) -> String {
  if a == 0 && b == text.length() {
    return insert
  }
  let result = StringBuilder(capacity=text.length() + insert.length() - (b - a))
  result.write_view(text[:a])
  result.write_string(insert)
  result.write_view(text[b:])
  result.to_string()
}

///|
fn Document::update(
  self : Document,
  text : String,
  anchor : Int32,
  head : Int32,
) -> Unit {
  self.value = text
  self.anchor = anchor
  self.head = head
  self.rev += 1
  self.count = None
  self.starts.clear()
}

///|
pub fn Document::cancel_composition(self : Document) -> Unit {
  if self.composing is Some(p) {
    self.composing = None
    self.update(p.original, p.before.0, p.before.1)
  }
}

///|
/// 组字仅在提交时产生撤销记录。预编辑清空时恢复原选区，随后单独提交时也遵守此规则。
pub fn Document::preedit(
  self : Document,
  target : (Int32, Int32)?,
  text : String,
  selection : (Int32, Int32)?,
) -> Unit {
  let old = self.composing
  self.cancel_composition()
  guard !text.is_empty() else { return }
  let (a, b) = match old {
    Some(p) => p.range
    None => range(self.value, target.unwrap_or(self.selection()))
  }
  self.merging = false
  let end = a + text.length()
  self.composing = Some({
    original: self.value,
    before: (self.anchor, self.head),
    range: (a, b),
    marked: (a, end),
  })
  let (x, y) = range(text, selection.unwrap_or((text.length(), text.length())))
  self.update(splice(self.value, a, b, text), a + x, a + y)
}

///|
pub fn Document::break_group(self : Document) -> Unit {
  self.merging = false
}

///|
pub fn Document::select(self : Document, anchor : Int32, head : Int32) -> Unit {
  self.cancel_composition()
  self.anchor = offset(self.value, anchor)
  self.head = offset(self.value, head)
  self.merging = false
}

///|
pub fn Document::move_to(
  self : Document,
  head : Int32,
  selecting~ : Bool = false,
) -> Unit {
  self.select(if selecting { self.anchor } else { head }, head)
}

///|
pub fn Document::insert(
  self : Document,
  text : String,
  target? : (Int32, Int32),
  typing~ : Bool = false,
) -> Unit {
  let composition = self.composing
  self.cancel_composition()
  let (a, b) = match composition {
    Some(p) => p.range
    None => range(self.value, target.unwrap_or(self.selection()))
  }
  let next = a + text.length()
  if self.value[a:b] == text[:] {
    self.move_to(next)
    return
  }
  let join = typing &&
    composition is None &&
    a == b &&
    !text.contains_char('\n')
  if join &&
    self.merging &&
    self.undo_stack.last() is Some(last) &&
    last.at + last.inserted.length() == a {
    last.inserted += text
  } else {
    self.undo_stack.push({
      at: a,
      removed: self.value[a:b].to_owned(),
      inserted: text,
      before: (self.anchor, self.head),
    })
  }
  self.merging = join
  self.redo_stack.clear()
  self.update(splice(self.value, a, b, text), next, next)
}

///|
pub fn Document::undo(self : Document) -> Unit {
  self.cancel_composition()
  self.merging = false
  if self.undo_stack.pop() is Some(e) {
    self.update(
      splice(self.value, e.at, e.at + e.inserted.length(), e.removed),
      e.before.0,
      e.before.1,
    )
    self.redo_stack.push(e)
  }
}

///|
pub fn Document::redo(self : Document) -> Unit {
  self.cancel_composition()
  self.merging = false
  if self.redo_stack.pop() is Some(e) {
    let next = e.at + e.inserted.length()
    self.update(
      splice(self.value, e.at, e.at + e.removed.length(), e.inserted),
      next,
      next,
    )
    self.undo_stack.push(e)
  }
}

///|
pub fn Document::characters(self : Document) -> Int32 {
  if self.count is Some(n) {
    return n
  }
  let count = self.value.char_length()
  self.count = Some(count)
  count
}
