///|
pub extern "C" fn platform() -> Int32 = "notepad_platform"

///|
#borrow(temp, path)
extern "C" fn publish_ffi(temp : Bytes, path : Bytes, replace : Bool) -> Int32 = "notepad_publish"

///|
#borrow(path)
extern "C" fn resolve_ffi(path : Bytes) -> Bytes = "notepad_resolve"

///|
extern "C" fn fonts_ffi() -> Bytes = "notepad_fonts"

///|
fn c_string(text : String) -> Bytes {
  @utf8.encode(text + "\u0000")
}

///|
pub fn publish(temp : String, path : String, replace : Bool) -> Unit raise {
  let result = publish_ffi(c_string(temp), c_string(path), replace)
  guard result == 0 else { fail("Cannot replace \{path} (OS error \{result})") }
}

///|
pub fn resolve(path : String) -> String raise {
  guard !path.is_empty() && !path.contains_char('\u0000') else {
    fail("Invalid path")
  }
  let resolved = @utf8.decode(resolve_ffi(c_string(path)))
  if !resolved.is_empty() {
    return resolved
  }
  // 新文档暂时没有真实路径。解析父目录，使最近文件和崩溃恢复在工作目录变化后仍有效。
  let file = @path.Path(path)
  let parent = @utf8.decode(resolve_ffi(c_string(file.dirname().to_string())))
  guard !parent.is_empty() && !file.basename().is_empty() else {
    fail("Invalid file path: \{path}")
  }
  @path.Path(parent).join(@path.Path(file.basename().to_owned())).to_string()
}

///|
fn values(bytes : Bytes) -> Array[String] {
  if bytes.is_empty() {
    return []
  }
  @utf8.decode_lossy(bytes).split("\u0000").map(v => v.to_owned()).collect()
}

///|
pub fn fonts() -> Map[String, String] {
  let data = values(fonts_ffi())
  let fonts : Map[String, String] = Map([])
  for i = 0; i + 1 < data.length(); i = i + 2 {
    if !fonts.contains(data[i]) {
      fonts[data[i]] = data[i + 1]
    }
  }
  fonts
}
