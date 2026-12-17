#include <stdint.h>
#if defined(__APPLE__)
#include <TargetConditionals.h>
#if TARGET_OS_OSX
#define MAC_DESKTOP 1
#import <AppKit/AppKit.h>
#endif
#endif

#if MAC_DESKTOP
static void (*invoke)(int32_t);
@interface NotepadMenuTarget : NSObject <NSMenuItemValidation>
@end
@implementation NotepadMenuTarget
- (BOOL)validateMenuItem:(NSMenuItem *)item { return NSApp.modalWindow == nil; }
- (void)run:(NSMenuItem *)item { invoke((int32_t)item.tag); }
@end
static NotepadMenuTarget *receiver;
#endif

void notepad_character_palette(void) {
#if MAC_DESKTOP
  [NSApp orderFrontCharacterPalette:nil];
#endif
}

int32_t notepad_menu_item(const char *group, const char *label, const char *key,
                          int32_t mods, int32_t tag, void (*callback)(int32_t)) {
#if MAC_DESKTOP
  NSMenu *bar = NSApp.mainMenu;
  if (!bar) return 0;
  if (!receiver) receiver = [NotepadMenuTarget new];
  invoke = callback;
  NSMenu *menu;
  if (!*group) {
    // 宿主默认的退出菜单也要检查未保存文件。
    menu = bar.itemArray.firstObject.submenu;
    if (!menu) return 0;
    for (NSMenuItem *entry in menu.itemArray) {
      if (entry.action == @selector(terminate:)) [menu removeItem:entry];
    }
  } else {
    NSString *name = [NSString stringWithUTF8String:group];
    NSMenuItem *parent = [bar itemWithTitle:name];
    if (!parent) {
      parent = [bar addItemWithTitle:name action:NULL keyEquivalent:@""];
      parent.submenu = [[[NSMenu alloc] initWithTitle:name] autorelease];
    }
    menu = parent.submenu;
  }
  if (mods & 16) [menu addItem:NSMenuItem.separatorItem];
  NSString *title = [NSString stringWithUTF8String:label];
  NSString *shortcut = [NSString stringWithUTF8String:key];
  NSEventModifierFlags flags = (mods & 8) ? NSEventModifierFlagCommand : 0;
  if (mods & 4) flags |= NSEventModifierFlagControl;
  if (mods & 1) flags |= NSEventModifierFlagShift;
  if (mods & 2) flags |= NSEventModifierFlagOption;
  if ([shortcut isEqualToString:@"f5"]) {
    unichar fn = NSF5FunctionKey;
    shortcut = [NSString stringWithCharacters:&fn length:1];
    flags = 0;
  }
  NSMenuItem *entry = [menu addItemWithTitle:title action:@selector(run:) keyEquivalent:shortcut];
  entry.keyEquivalentModifierMask = flags;
  entry.target = receiver;
  entry.tag = tag;
  return 1;
#else
  return 0;
#endif
}

void notepad_menu_state(const char *title, int32_t autosave, int32_t wrap, int32_t lines) {
#if MAC_DESKTOP
  NSString *name = [NSString stringWithUTF8String:title];
  NSWindow *win = NSApp.mainWindow;
  if (win && !NSApp.modalWindow && ![win.title isEqualToString:name]) win.title = name;
  NSMenu *file = [NSApp.mainMenu itemWithTitle:@"File"].submenu;
  NSMenu *view = [NSApp.mainMenu itemWithTitle:@"View"].submenu;
  [file itemWithTitle:@"Autosave"].state = autosave ? NSControlStateValueOn : NSControlStateValueOff;
  [view itemWithTitle:@"Word Wrap"].state = wrap ? NSControlStateValueOn : NSControlStateValueOff;
  [view itemWithTitle:@"Line Numbers"].state = lines ? NSControlStateValueOn : NSControlStateValueOff;
#endif
}
