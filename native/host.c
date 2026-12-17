#include "moonbit.h"
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#if defined(__APPLE__)
#include <TargetConditionals.h>
#if TARGET_OS_OSX
#define MAC_DESKTOP 1
#import <AppKit/AppKit.h>
#import <CoreText/CoreText.h>
#endif
#endif
#if defined(_WIN32)
#include <windows.h>
#else
#include <sys/stat.h>
#include <unistd.h>
#endif

static moonbit_bytes_t copy_bytes(const void *in, size_t count) {
  moonbit_bytes_t result = moonbit_make_bytes((int32_t)count, 0);
  if (count) memcpy(result, in, count);
  return result;
}

#if defined(_WIN32)
static wchar_t *wide(const char *text) {
  int count = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, text, -1, NULL, 0);
  if (!count) return NULL;
  wchar_t *buf = calloc((size_t)count, sizeof(wchar_t));
  if (buf) MultiByteToWideChar(CP_UTF8, 0, text, -1, buf, count);
  return buf;
}

static moonbit_bytes_t utf8(const wchar_t *data, int count) {
  int n = WideCharToMultiByte(CP_UTF8, 0, data, count, NULL, 0, NULL, NULL);
  moonbit_bytes_t out = moonbit_make_bytes(n, 0);
  if (n) WideCharToMultiByte(CP_UTF8, 0, data, count, (char *)out, n, NULL, NULL);
  return out;
}
#endif

// 用已同步的同目录文件原子替换。拒绝跟随被改动的符号链接、覆盖设备、绕过只读权限或破坏硬链接。
int32_t notepad_publish(const char *temp, const char *path, int32_t replace) {
#if defined(_WIN32)
  wchar_t *from = wide(temp), *to = wide(path);
  BOOL ok = from && to && (replace ? ReplaceFileW(to,from,NULL,0,NULL,NULL)
                                  : MoveFileExW(from,to,MOVEFILE_WRITE_THROUGH));
  int status = ok ? 0 : (int)GetLastError();
  free(from); free(to);
  return status;
#else
  if (!replace) {
    if (link(temp, path)) return errno;
    unlink(temp);
    return 0;
  }
  struct stat st;
  if (lstat(path, &st)) return errno;
  if (!S_ISREG(st.st_mode) || st.st_nlink > 1 || !(st.st_mode & 0222)) return EPERM;
  if (access(path, W_OK) || chmod(temp, st.st_mode & 0777)) return errno;
  return rename(temp, path) == 0 ? 0 : errno;
#endif
}

moonbit_bytes_t notepad_resolve(const char *path) {
#if defined(_WIN32)
  wchar_t *value = wide(path);
  wchar_t *full = value ? _wfullpath(NULL, value, 0) : NULL;
  moonbit_bytes_t out = full ? utf8(full,(int)wcslen(full)) : copy_bytes(NULL,0);
  free(value); free(full);
#else
  char *full = realpath(path, NULL);
  moonbit_bytes_t out = full ? copy_bytes(full,strlen(full)) : copy_bytes(NULL,0);
  free(full);
#endif
  return out;
}

int32_t notepad_platform(void) {
#if MAC_DESKTOP
  return 1;
#elif defined(_WIN32)
  return 2;
#else
  return 0;
#endif
}

#if MAC_DESKTOP
static moonbit_bytes_t strings(NSArray<NSString *> *list) {
  NSMutableData *data = [NSMutableData data];
  for (NSString *s in list) {
    NSData *encoded = [s dataUsingEncoding:NSUTF8StringEncoding];
    if (!encoded.length) continue;
    if (data.length) [data appendBytes:"\0" length:1];
    [data appendData:encoded];
  }
  return copy_bytes(data.bytes, data.length);
}
#endif

// 枚举已安装的字体族，每个字体族选一个可用的字体文件。
moonbit_bytes_t notepad_fonts(void) {
#if MAC_DESKTOP
  @autoreleasepool {
    NSArray *families = (NSArray *)CTFontManagerCopyAvailableFontFamilyNames();
    NSMutableArray *pairs = [NSMutableArray array];
    for (NSString *family in families) {
      if ([family hasPrefix:@"."]) continue;
      CTFontRef font = CTFontCreateWithName((CFStringRef)family, 16, NULL);
      if (!font) continue;
      NSURL *url = (NSURL *)CTFontCopyAttribute(font,kCTFontURLAttribute);
      if (url.fileURL && url.path.length) { [pairs addObject:family]; [pairs addObject:url.path]; }
      [url release];
      CFRelease(font);
    }
    [families release];
    return strings(pairs);
  }
#elif defined(_WIN32)
  HKEY key;
  if (RegOpenKeyExW(HKEY_LOCAL_MACHINE,L"SOFTWARE\\Microsoft\\Windows NT\\CurrentVersion\\Fonts",0,KEY_READ,&key) == ERROR_SUCCESS) {
    wchar_t *pairs = calloc(1048576,sizeof(wchar_t));
    wchar_t dir[MAX_PATH], name[512], file[MAX_PATH];
    GetWindowsDirectoryW(dir,MAX_PATH);
    int used = 0;
    for (DWORD i=0; pairs && used < 1047000; ++i) {
      DWORD n=512, size=sizeof(file), type;
      LONG result = RegEnumValueW(key,i,name,&n,NULL,&type,(BYTE *)file,&size);
      if (result == ERROR_NO_MORE_ITEMS) break;
      if (result != ERROR_SUCCESS || type != REG_SZ || !size) continue;
      file[MAX_PATH-1] = 0;
      wchar_t *tail = wcsstr(name,L" (");
      if (tail) *tail = 0;
      if (!*name || !*file) continue;
      wcscpy(pairs+used,name); used += (int)wcslen(name)+1;
      if (wcschr(file,L':')) wcscpy(pairs+used,file);
      else swprintf(pairs+used, 1024, L"%ls\\Fonts\\%ls",dir,file);
      used += (int)wcslen(pairs+used)+1;
    }
    RegCloseKey(key);
    moonbit_bytes_t out = used ? utf8(pairs,used-1) : copy_bytes(NULL,0);
    free(pairs);
    return out;
  }
#elif defined(__linux__) && !defined(__ANDROID__)
  FILE *fonts = popen("fc-list --format='%{family[0]}\\t%{file}\\n'", "r");
  if (fonts) {
    size_t size=0, cap=0;
    char *data=NULL, line[8192];
    while (fgets(line,sizeof(line),fonts)) {
      size_t n = strlen(line);
      char *tab = strchr(line,'\t');
      if (!tab || tab == line || line[n-1] != '\n') continue;
      if (size+n > cap) {
        char *larger = realloc(data,(size+n)*2);
        if (!larger) break;
        data=larger; cap=(size+n)*2;
      }
      line[n-1] = 0; *tab=0;
      memcpy(data+size,line,n); size+=n;
    }
    pclose(fonts);
    moonbit_bytes_t out = copy_bytes(data, size ? size-1 : 0);
    free(data);
    return out;
  }
#endif
  return copy_bytes(NULL,0);
}
