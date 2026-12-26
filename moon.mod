name = "local/notepad"

version = "0.1.0"

license = "MIT"

description = "Multi-tab MoonBit and Moonbow adaptation of ashutoshswamy/gpui-notepad at 32d48947"

preferred_target = "native"

import {
  "xlz-star/moonbow@0.13.0",
  "xlz-star/editing@0.1.0",
  "moonbitlang/x@0.5.9",
  "moonbitstack/moonimage@0.2.1",
}

options(
  "--moonbit-unstable-prebuild": "build.js",
)
