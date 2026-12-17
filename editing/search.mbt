///|
/// 简单小写映射沿用 mdp 的实现，MIT 授权见 LICENSE-mdp。
/// 完整小写映射有时会增加字符数。使用简单映射，使搜索位置与原始 UTF-16 缓冲区对齐。
fn search_key(text : String) -> String {
  String::from_iter(
    text
    .iter()
    .map(c => {
      let lower = @casing.lookup_simple_lowercase(c)
      if lower.is_bmp() == c.is_bmp() {
        lower
      } else {
        c
      }
    }),
  )
}

///|
/// 按字面值查找不重叠的匹配项。用 Unicode 简单小写映射保留 UTF-16 偏移。
pub fn find(
  text : String,
  query : String,
  sensitive~ : Bool = false,
) -> Array[(Int32, Int32)] {
  guard !query.is_empty() else { return [] }
  let haystack = if sensitive { text } else { search_key(text) }
  let needle = if sensitive { query } else { search_key(query) }
  let result = []
  let mut i = 0
  while haystack[i:].find(needle) is Some(offset) {
    let start = i + offset
    i = start + needle.length()
    result.push((start, i))
  }
  result
}

///|
pub fn Document::step(
  self : Document,
  matches : Array[(Int32, Int32)],
  backward~ : Bool = false,
  include_selection~ : Bool = false,
) -> Unit {
  guard !matches.is_empty() else { return }
  let (a, b) = self.selection()
  let from = if backward || include_selection { a } else { b }
  let i = match matches.binary_search_by(m => m.0.compare(from)) {
    Ok(i) | Err(i) => i
  }
  let count = matches.length()
  let (start, end) = matches[if backward {
      (i + count - 1) % count
    } else {
      i % count
    }]
  self.select(start, end)
}

///|
/// 一次替换当前所有搜索结果，撤销时整体恢复。
pub fn Document::replace_all(
  self : Document,
  query : String,
  replacement : String,
  sensitive~ : Bool = false,
) -> Int32 {
  self.cancel_composition()
  let matches = find(self.value, query, sensitive~)
  if matches.is_empty() {
    return 0
  }
  let out = StringBuilder(capacity=self.value.length())
  let mut last = 0
  for m in matches {
    out.write_view(self.value[last:m.0])
    out.write_string(replacement)
    last = m.1
  }
  out.write_view(self.value[last:])
  self.insert(out.to_string(), target=(0, self.value.length()))
  matches.length()
}
