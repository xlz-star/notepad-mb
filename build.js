const mobile = ['IOS', 'OHOS', 'ANDROID'].some(target => process.env['GPUI_MBT_' + target] === '1')
const mac = !mobile && process.platform === 'darwin'
const windows = !mobile && process.platform === 'win32'
const flags = mac ? '-framework AppKit -framework CoreText' : windows ? 'advapi32.lib' : ''
console.log(JSON.stringify({
  vars: { HOST_FLAGS: mac ? '-ObjC' : windows ? '/utf-8 /std:c11 /experimental:c11atomics' : '' },
  link_configs: flags ? [{package: 'local/notepad/native', link_flags: flags}] : []
}))
