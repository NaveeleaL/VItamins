# Builds hitch-your-stash.asi. Needs only Rust and kernel32.lib of the Windows Kit, no Visual Studio.
$here = $PSScriptRoot
$root = rustc --print sysroot
$lib = Get-Item 'C:\Program Files (x86)\Windows Kits\10\Lib\*\um\x64' | Select-Object -Last 1
rustc --edition 2021 --crate-type cdylib --crate-name hitch_your_stash -O -C panic=abort -C overflow-checks=off -C debuginfo=0 -C strip=symbols `
    "--remap-path-prefix=$root=rust" "--remap-path-prefix=$here=src" -C link-arg=/PDBALTPATH:hitch-your-stash.pdb `
    -C "linker=$root\lib\rustlib\x86_64-pc-windows-msvc\bin\rust-lld.exe" -C linker-flavor=lld-link `
    -C link-arg=/NOENTRY -C link-arg=/NODEFAULTLIB -C link-arg=kernel32.lib -C "link-arg=/LIBPATH:$lib" `
    -o "$here\..\VISE\plugins\hitch-your-stash.asi" "$here\hitch_your_stash.rs"
$code = $LASTEXITCODE
Remove-Item "$here\..\VISE\plugins\hitch-your-stash.*" -Exclude *.asi -Confirm:$false
exit $code
