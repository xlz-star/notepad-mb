///|
test "IME replacement cancels safely and commits as a single undo record" {
  let d = @editing.Document::new(text="a🦊b")
  d.select(3, 1)
  d.preedit(None, "ni", Some((1, 1)))
  assert_eq(d.text(), "anib")
  assert_eq(d.committed(), "a🦊b")
  d.preedit(None, "你", None)
  d.preedit(None, "", None)
  assert_eq(d.text(), "a🦊b")
  assert_eq(d.cursor(), 1)
  d.preedit(None, "ni", None)
  d.insert("你", typing=true)
  assert_eq(d.text(), "a你b")
  d.undo()
  assert_eq(d.selected().to_owned(), "🦊")
  d.redo()
  assert_eq(d.text(), "a你b")
  d.undo()
  d.insert("z")
  d.redo()
  assert_eq(d.text(), "azb")
}

///|
test "typing groups stop at navigation, newlines and save points" {
  let d = @editing.Document::new()
  for s in ["a", "b", "c"] {
    d.insert(s, typing=true)
  }
  d.break_group()
  d.insert("d", typing=true)
  d.undo()
  assert_eq(d.text(), "abc")
  d.undo()
  assert_eq(d.text(), "")
  d.redo()
  d.insert("\n", typing=true)
  d.insert("e", typing=true)
  d.undo()
  assert_eq(d.line_count(), 2)
  assert_eq(d.line_start(99), 4)
  d.delete(true)
  assert_eq(d.line_count(), 1)
}

///|
test "delete respects extended grapheme clusters, surrogate offsets and trailing lines" {
  let d = @editing.Document::new(text="🦊e\u0301👩‍💻\n文\n")
  d.move_to(1)
  assert_eq(d.cursor(), 0)
  d.delete(false)
  d.delete(false)
  assert_eq(d.text(), "👩‍💻\n文\n")
  d.horizontal(false)
  d.delete(true)
  assert_eq(d.text(), "\n文\n")
  d.move_to(100)
  assert_eq(d.line_col(), (3, 1))
  d.horizontal(true)
  assert_eq(d.line_col(), (2, 2))
}

///|
test "wrapped non-overlapping search preserves offsets and undo across Unicode" {
  let d = @editing.Document::new(text="A🦊aAaa")
  let hits = @editing.find(d.text(), "aa")
  d.step(hits, backward=true)
  assert_eq(d.selection(), (5, 7))
  d.step(hits)
  assert_eq(d.selection(), (3, 5))
  assert_eq(d.replace_all("aa", "文"), 2)
  assert_eq(d.text(), "A🦊文文")
  d.undo()
  assert_eq(d.text(), "A🦊aAaa")
  assert_eq(d.selected().to_owned(), "aA")
  assert_eq(d.replace_all("aa", "", sensitive=true), 1)
  assert_eq(d.text(), "A🦊aA")
}
