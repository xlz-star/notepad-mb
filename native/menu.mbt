///|
/// AppKit 在 Moonbow 界面线程派发菜单操作。应用在窗口存续期间持有该菜单。
let actions : Array[() -> Unit] = []

///|
pub extern "C" fn character_palette() -> Unit = "notepad_character_palette"

///|
#borrow(group, title, key)
extern "C" fn item(
  group : Bytes,
  title : Bytes,
  key : Bytes,
  mods : Int32,
  tag : Int32,
  callback : FuncRef[(Int32) -> Unit],
) -> Bool = "notepad_menu_item"

///|
pub fn menu(
  group : String,
  label : String,
  key : String,
  action : () -> Unit,
  shift~ : Bool = false,
  option~ : Bool = false,
  control~ : Bool = false,
  command~ : Bool = true,
  separate~ : Bool = false,
) -> Unit {
  let mods = (if shift { 1 } else { 0 }) +
    (if option { 2 } else { 0 }) +
    (if control { 4 } else { 0 }) +
    (if command { 8 } else { 0 }) +
    (if separate { 16 } else { 0 })
  if item(
      c_string(group),
      c_string(label),
      c_string(key),
      mods,
      actions.length(),
      tag => actions[tag](),
    ) {
    actions.push(action)
  }
}

///|
#borrow(title)
extern "C" fn update(
  title : Bytes,
  autosave : Bool,
  wrap : Bool,
  lines : Bool,
) -> Unit = "notepad_menu_state"

///|
pub fn sync_menu(
  title : String,
  autosave : Bool,
  wrap : Bool,
  lines : Bool,
) -> Unit {
  if !actions.is_empty() {
    update(c_string(title), autosave, wrap, lines)
  }
}
