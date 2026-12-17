///|
fn Document::line_index(self : Document) -> Array[Int32] {
  if self.starts.is_empty() {
    self.starts.push(0)
    for i, unit in self.value.code_units() {
      if unit == 10 {
        self.starts.push(i + 1)
      }
    }
  }
  self.starts
}

///|
pub fn Document::line_count(self : Document) -> Int32 {
  self.line_index().length()
}

///|
/// 行号与列号从 1 开始。末尾的换行符会产生一个空行。
pub fn Document::line_of(self : Document, index : Int32) -> Int32 {
  match self.line_index().binary_search(index.max(0)) {
    Ok(i) => i + 1
    Err(i) => i
  }
}

///|
pub fn Document::line_start(self : Document, line : Int32) -> Int32 {
  let starts = self.line_index()
  starts[line.clamp(min=1, max=starts.length()) - 1]
}

///|
pub fn Document::line_end(self : Document, line : Int32) -> Int32 {
  let starts = self.line_index()
  if line.max(1) >= starts.length() {
    self.value.length()
  } else {
    starts[line.max(1)] - 1
  }
}

///|
pub fn Document::line_col(self : Document) -> (Int32, Int32) {
  let line = self.line_of(self.head)
  (line, self.value[self.line_start(line):self.head].char_length() + 1)
}

///|
pub fn Document::select_line(self : Document, at : Int32) -> Unit {
  let line = self.line_of(at)
  self.select(self.line_start(line), self.line_end(line) + 1)
}

///|
/// 返回移动一个字素或单词后的位置，不改变选区。
pub fn Document::boundary(
  self : Document,
  backward : Bool,
  word~ : Bool = false,
) -> Int32 {
  if word {
    self.word_edge(backward)
  } else {
    self.adjacent(backward)
  }
}

///|
fn Document::adjacent(self : Document, backward : Bool) -> Int32 {
  let head = self.head
  let line = self.line_of(head)
  let start = self.line_start(line)
  let end = self.line_end(line)
  if backward && head == start {
    return (head - 1).max(0)
  }
  if !backward && head == end {
    return (head + 1).min(self.value.length())
  }
  let mut at = start
  for g in @seg.graphemes(self.value[start:end]).iter() {
    let next = at + g.length()
    if backward && next >= head {
      return at
    }
    if !backward && next > head {
      return next
    }
    at = next
  }
  end
}

///|
fn Document::word_edge(self : Document, backward : Bool) -> Int32 {
  let mut at = 0
  let mut previous = 0
  for word in @seg.word_segments(self.value[:]).iter() {
    let next = at + word.length()
    if backward && at >= self.head {
      break
    }
    if !word.trim().is_empty() {
      if !backward && next > self.head {
        return next
      }
      previous = at
    }
    at = next
  }
  if backward {
    previous
  } else {
    self.value.length()
  }
}

///|
pub fn Document::select_word(self : Document, index : Int32) -> Unit {
  let mut at = 0
  for word in @seg.word_segments(self.value[:]).iter() {
    let end = at + word.length()
    if index < end || end == self.value.length() {
      self.select(at, end)
      return
    }
    at = end
  }
}

///|
pub fn Document::horizontal(
  self : Document,
  backward : Bool,
  word~ : Bool = false,
  selecting~ : Bool = false,
) -> Unit {
  self.cancel_composition()
  let (a, b) = self.selection()
  let target = if word {
    self.word_edge(backward)
  } else if a != b && !selecting {
    if backward {
      a
    } else {
      b
    }
  } else {
    self.adjacent(backward)
  }
  self.move_to(target, selecting~)
}

///|
pub fn Document::delete(
  self : Document,
  backward : Bool,
  word~ : Bool = false,
) -> Unit {
  self.cancel_composition()
  let target = if self.anchor == self.head {
    (
      self.head,
      if word {
        self.word_edge(backward)
      } else {
        self.adjacent(backward)
      },
    )
  } else {
    self.selection()
  }
  self.insert("", target~)
}
