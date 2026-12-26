// hitch-your-stash 1.0.0: plugin for VISE (ABI 1.1), GTA VI 1.0.2.1 only. Belongs to the script hitch_your_stash.luau.
//
// A trailer uses the game's trunk kind with 4 bag places (item 53511513, category 7A36C7FA), as many cars do. The list of
// places belongs to the category. While hitch_your_stash.luau moves a bag it asks this plugin to put a longer list
// there; a few seconds later at the latest the game's own list is back.
// A bag has a list of its own with the places it may go to (kind 5E6761A0, the same for all stash bags). The first 20
// places are in it, the others are put there for the same few seconds.
// The script asks through its store file (scripts\.data\hitch_your_stash.json): "gate":"open N SIZE" with a new N each time
// and 20, 100 or 250 bags as SIZE, or "gate":"closed N".
//
// Where the category is and how it is laid out: Realistic Trunks by Tokochev23 (MIT). No code is hooked or changed.

#![no_std]
#![allow(static_mut_refs)]

use core::ffi::c_void;
use core::ptr::{addr_of, addr_of_mut, null, null_mut};

const TIMESTAMP: u32 = 0x6AF7_83D4;
const IMAGE_SIZE: u32 = 0x0B06_D000;
const RVA_ITEM_DATABASE_PTR: usize = 0x0ABB_75A0;
const RVA_LOOKUP_ITEM: usize = 0x0138_C5C0;
const CATEGORY: u32 = 0x7A36_C7FA;
const BAG_KIND: u32 = 0x5E67_61A0;
const KIND_SIZE: usize = 0x38; // the kinds are sorted by their hash; list at 0x28, length at 0x30 and 0x32
const OPEN_SECONDS: f64 = 6.0;
const POLL_SECONDS: f64 = 0.15;
const MAX_BAGS: usize = 250;
const MAX_LIST: usize = MAX_BAGS + 5;
const MAX_ALLOWED: usize = 64; // places in the bags' own list, the game has 29
const OWN_SLOT: u32 = 0x4859_5300; // plus the number of the place, from 21 on; the script has the same
// The game's four come first, then the ones for hitch_your_stash.luau, in its order.
const BAG_SLOTS: [u32; 20] = [
    0x334BDC73, 0x4161789E, 0x487186BE, 0x56FC23D3, 0x69D54985, 0x7A26EA28, 0x0082F6E2, 0xF2B8DB4E, 0xA4F5BFC9, 0xB566E0AB,
    0x7B950A03, 0x81BF8242, 0xA62B4B19, 0xA9B06639, 0xB899EFF6, 0xC2B8984D, 0xD5F03EBC, 0xDEED3C7C, 0xED23D8E9, 0xF0E9F4AF,
];

#[repr(C)]
#[derive(Clone, Copy)]
struct Str {
    data: *const u8,
    len: usize,
}
#[repr(C)]
struct Handle {
    id: u32,
    generation: u32,
}
type TickFn = extern "C" fn(*mut c_void, f64);
#[repr(C)]
pub struct Host {
    size: u32,
    major: u16,
    minor: u16,
    ctx: *mut c_void,
    log: extern "C" fn(*mut c_void, i32, Str),
    register_tick: extern "C" fn(*mut c_void, TickFn, *mut c_void, *mut Handle) -> i32,
}
#[repr(C)]
pub struct Info {
    size: u32,
    major: u16,
    minor: u16,
    name: Str,
    version: Str,
    author: Str,
}
#[repr(C)]
struct Region {
    base: usize,
    allocation: usize,
    allocation_protect: u32,
    partition: u32,
    size: usize,
    state: u32,
    protect: u32,
    kind: u32,
    pad: u32,
}
#[repr(C)]
#[derive(Clone, Copy)]
struct Entry {
    slot: u32,
    max_count: i16,
    unknown: u16,
    category: u32,
}

#[link(name = "kernel32")]
extern "system" {
    fn GetCurrentProcess() -> *mut c_void;
    fn ReadProcessMemory(p: *mut c_void, at: *const c_void, to: *mut c_void, n: usize, done: *mut usize) -> i32;
    fn WriteProcessMemory(p: *mut c_void, at: *mut c_void, from: *const c_void, n: usize, done: *mut usize) -> i32;
    fn VirtualQuery(at: *const c_void, out: *mut Region, n: usize) -> usize;
    fn GetModuleHandleW(name: *const u16) -> *mut c_void;
    fn GetModuleFileNameW(module: *mut c_void, out: *mut u16, n: u32) -> u32;
    fn CreateFileW(name: *const u16, access: u32, share: u32, sec: *const c_void, how: u32, flags: u32, t: *mut c_void) -> *mut c_void;
    fn ReadFile(f: *mut c_void, to: *mut c_void, n: u32, done: *mut u32, o: *mut c_void) -> i32;
    fn CloseHandle(h: *mut c_void) -> i32;
}

// One of the game's lists while a longer one is in its place
#[derive(Clone, Copy)]
struct Swap {
    at: usize, // of the pointer to the list, the length follows; 0: nothing swapped
    list: usize,
    count: u16,
    capacity: u16,
}
const NO_SWAP: Swap = Swap { at: 0, list: 0, count: 0, capacity: 0 };

struct State {
    host: *const Host,
    base: usize,
    path: [u16; 600],
    text: [u8; 4096],
    last: [u8; 32], // the last request seen
    last_len: usize,
    started: bool,
    dead: bool,
    poll: f64,
    left: f64,
    bags: usize, // in the longer list now
    trunk: Swap, // the list of the trunk kind; swapped while open
    bag: Swap,   // the list of the bags, only for more than 20
    list: [Entry; MAX_LIST],
    allowed: [u32; MAX_ALLOWED + MAX_BAGS],
}
static mut S: State = State {
    host: null(),
    base: 0,
    path: [0; 600],
    text: [0; 4096],
    last: [0; 32],
    last_len: 0,
    started: false,
    dead: false,
    poll: 0.0,
    left: 0.0,
    bags: 0,
    trunk: NO_SWAP,
    bag: NO_SWAP,
    list: [Entry { slot: 0, max_count: 0, unknown: 0, category: 0 }; MAX_LIST],
    allowed: [0; MAX_ALLOWED + MAX_BAGS],
};

fn text(s: &'static str) -> Str {
    Str { data: s.as_ptr(), len: s.len() }
}

unsafe fn log(level: i32, s: &'static str) {
    let h = &*S.host;
    (h.log)(h.ctx, level, text(s));
}

// Checked: a wrong address gives false, not a crash.
unsafe fn read<T>(at: usize, out: *mut T, n: usize) -> bool {
    let want = n * core::mem::size_of::<T>();
    let mut done = 0;
    ReadProcessMemory(GetCurrentProcess(), at as *const c_void, out as *mut c_void, want, &mut done) != 0 && done == want
}

unsafe fn write<T>(at: usize, from: *const T) -> bool {
    let want = core::mem::size_of::<T>();
    let mut done = 0;
    WriteProcessMemory(GetCurrentProcess(), at as *mut c_void, from as *const c_void, want, &mut done) != 0 && done == want
}

unsafe fn is_game(base: usize) -> bool {
    let (mut magic, mut nt, mut sig, mut stamp, mut size) = (0u16, 0u32, 0u32, 0u32, 0u32);
    read(base, &mut magic, 1)
        && magic == 0x5A4D
        && read(base + 0x3C, &mut nt, 1)
        && nt < 0x1000
        && read(base + nt as usize, &mut sig, 1)
        && sig == 0x4550
        && read(base + nt as usize + 8, &mut stamp, 1)
        && stamp == TIMESTAMP
        && read(base + nt as usize + 0x50, &mut size, 1)
        && size == IMAGE_SIZE
}

unsafe fn find_game() -> usize {
    let mut at = 0x10000usize;
    let mut r: Region = core::mem::zeroed();
    while VirtualQuery(at as *const c_void, &mut r, core::mem::size_of::<Region>()) != 0 {
        if r.state == 0x1000 && r.allocation == r.base && r.protect & 0x101 == 0 && is_game(r.base) {
            return r.base;
        }
        let next = r.base.wrapping_add(r.size);
        if next <= at {
            break;
        }
        at = next;
    }
    0
}

// <folder of vise_core.dll>\scripts\.data\hitch_your_stash.json
unsafe fn find_path() -> bool {
    let mut name = [0u16; 14];
    for (i, c) in b"vise_core.dll".iter().enumerate() {
        name[i] = *c as u16;
    }
    let core = GetModuleHandleW(name.as_ptr());
    if core.is_null() {
        return false;
    }
    let mut n = GetModuleFileNameW(core, addr_of_mut!(S.path) as *mut u16, 500) as usize;
    if n == 0 || n >= 500 {
        return false;
    }
    while n > 0 && S.path[n - 1] != b'\\' as u16 {
        n -= 1;
    }
    for c in b"scripts\\.data\\hitch_your_stash.json\0" {
        S.path[n] = *c as u16;
        n += 1;
    }
    true
}

// The value of "gate" in the store file: (start, length) in S.text
unsafe fn request() -> Option<(usize, usize)> {
    let f = CreateFileW(addr_of!(S.path) as *const u16, 0x8000_0000, 7, null(), 3, 0, null_mut());
    if f as isize == -1 {
        return None;
    }
    let mut n = 0u32;
    let ok = ReadFile(f, addr_of_mut!(S.text) as *mut c_void, 4096, &mut n, null_mut());
    CloseHandle(f);
    let (key, n) = (b"\"gate\"", n as usize);
    if ok == 0 || n < key.len() {
        return None;
    }
    let mut at = 0;
    while at + key.len() <= n {
        if (0..key.len()).all(|k| S.text[at + k] == key[k]) {
            at += key.len();
            while at < n && (S.text[at] == b':' || S.text[at] == b' ') {
                at += 1;
            }
            if at >= n || S.text[at] != b'"' {
                return None;
            }
            let start = at + 1;
            let mut end = start;
            while end < n && S.text[end] != b'"' {
                end += 1;
            }
            return if end < n && end - start <= 32 { Some((start, end - start)) } else { None };
        }
        at += 1;
    }
    None
}

// The list before its length, or the game could read past the end of its own list. The old values are kept first, so that
// close() can undo it when only a part was written.
unsafe fn put(swap: *mut Swap, old: Swap, list: usize, count: u16) -> bool {
    *swap = old;
    write(old.at, &list) && write(old.at + 8, &count) && write(old.at + 10, &count)
}

unsafe fn put_back(swap: *mut Swap) -> bool {
    let old = *swap;
    if old.at == 0 {
        return true;
    }
    *swap = NO_SWAP;
    write(old.at + 8, &old.count) & write(old.at + 10, &old.capacity) & write(old.at, &old.list)
}

// Lets the bags go to the places from 21 on
unsafe fn allow(database: usize, bags: usize) -> bool {
    let (mut kinds, mut end) = (0usize, 0u16);
    if !read(database + 8, &mut kinds, 1) || !read(database + 0x10, &mut end, 1) {
        return false;
    }
    let (mut low, mut high) = (0usize, end as usize);
    while low < high {
        let middle = (low + high) / 2;
        let mut hash = 0u32;
        if !read(kinds + middle * KIND_SIZE, &mut hash, 1) {
            return false;
        }
        if hash < BAG_KIND {
            low = middle + 1;
        } else {
            high = middle;
        }
    }
    let kind = kinds + low * KIND_SIZE;
    let mut hash = 0u32;
    let mut old = Swap { at: kind + 0x28, ..NO_SWAP };
    if low >= end as usize
        || !read(kind, &mut hash, 1)
        || hash != BAG_KIND
        || !read(old.at, &mut old.list, 1)
        || !read(old.at + 8, &mut old.count, 1)
        || !read(old.at + 10, &mut old.capacity, 1)
        || old.count as usize > MAX_ALLOWED
        || !read(old.list, addr_of_mut!(S.allowed) as *mut u32, old.count as usize)
    {
        return false;
    }
    let mut n = old.count as usize;
    if (1..n).any(|i| S.allowed[i] <= S.allowed[i - 1]) || BAG_SLOTS.iter().any(|slot| !S.allowed[..n].contains(slot)) {
        return false;
    }
    for place in BAG_SLOTS.len() + 1..=bags {
        let slot = OWN_SLOT + place as u32;
        let mut i = n;
        while i > 0 && S.allowed[i - 1] > slot {
            S.allowed[i] = S.allowed[i - 1];
            i -= 1;
        }
        S.allowed[i] = slot;
        n += 1;
    }
    put(addr_of_mut!(S.bag), old, addr_of!(S.allowed) as usize, n as u16)
}

unsafe fn open(bags: usize) -> bool {
    let mut database = 0usize;
    if !read(S.base + RVA_ITEM_DATABASE_PTR, &mut database, 1) || database == 0 {
        log(3, "hitch-your-stash: the item database is not loaded");
        return false;
    }
    let lookup: extern "C" fn(usize, u32) -> usize = core::mem::transmute(S.base + RVA_LOOKUP_ITEM);
    let category = lookup(database, CATEGORY);
    let (mut hash, mut list, mut count, mut capacity) = (0u32, 0usize, 0u16, 0u16);
    if category == 0
        || !read(category, &mut hash, 1)
        || hash != CATEGORY
        || !read(category + 0x18, &mut list, 1)
        || !read(category + 0x20, &mut count, 1)
        || !read(category + 0x22, &mut capacity, 1)
        || count != 5 // four bags and one other place
        || !read(list, addr_of_mut!(S.list) as *mut Entry, count as usize)
    {
        log(3, "hitch-your-stash: the trunk kind does not look as expected, nothing changed");
        return false;
    }
    let mut n = count as usize;
    let mut bag: Option<Entry> = None;
    let mut known = 0;
    for i in 0..n {
        if i > 0 && S.list[i].slot <= S.list[i - 1].slot {
            log(3, "hitch-your-stash: the places are not sorted, nothing changed");
            return false;
        }
        if BAG_SLOTS[..4].contains(&S.list[i].slot) {
            bag = Some(S.list[i]);
            known += 1;
        }
    }
    let Some(bag) = bag else {
        log(3, "hitch-your-stash: no bag places found, nothing changed");
        return false;
    };
    if known != 4 {
        log(3, "hitch-your-stash: other bag places than expected, nothing changed");
        return false;
    }
    // Sorted in: the game searches the list by halves.
    for place in 5..=bags {
        let slot = if place <= BAG_SLOTS.len() { BAG_SLOTS[place - 1] } else { OWN_SLOT + place as u32 };
        let mut i = n;
        while i > 0 && S.list[i - 1].slot > slot {
            S.list[i] = S.list[i - 1];
            i -= 1;
        }
        S.list[i] = Entry { slot, ..bag };
        n += 1;
    }
    // First what the bags may do: when the script sees the longer trunk list, everything is ready.
    if bags > BAG_SLOTS.len() && !allow(database, bags) {
        log(3, "hitch-your-stash: the list of the bags does not look as expected, no more than 20 bags");
        close();
        return false;
    }
    S.bags = bags;
    let old = Swap { at: category + 0x18, list, count, capacity };
    if put(addr_of_mut!(S.trunk), old, addr_of!(S.list) as usize, n as u16) {
        log(2, match bags {
            20 => "hitch-your-stash: open, 20 bags",
            100 => "hitch-your-stash: open, 100 bags",
            _ => "hitch-your-stash: open, 250 bags",
        });
        return true;
    }
    log(4, "hitch-your-stash: could not write");
    close();
    false
}

unsafe fn close() {
    if S.trunk.at == 0 && S.bag.at == 0 {
        return;
    }
    if put_back(addr_of_mut!(S.trunk)) & put_back(addr_of_mut!(S.bag)) {
        log(2, "hitch-your-stash: closed, 4 bags");
    } else {
        log(4, "hitch-your-stash: could not write the game's own list back");
        S.dead = true;
    }
}

extern "C" fn tick(_user: *mut c_void, dt: f64) {
    unsafe {
        if S.dead {
            return;
        }
        if S.trunk.at != 0 {
            S.left -= dt;
            if S.left <= 0.0 {
                close();
            }
        }
        S.poll -= dt;
        if S.poll > 0.0 {
            return;
        }
        S.poll = POLL_SECONDS;
        let Some((at, n)) = request() else {
            S.started = true;
            return;
        };
        let same = n == S.last_len && (0..n).all(|i| S.text[at + i] == S.last[i]);
        if same {
            return;
        }
        for i in 0..n {
            S.last[i] = S.text[at + i];
        }
        S.last_len = n;
        // What is in the file when the game starts is from last time.
        if !S.started {
            S.started = true;
            return;
        }
        if S.text[at] == b'o' {
            S.left = OPEN_SECONDS;
            // the number at the end; without one, or with another one, the shortest list
            let mut wish = 0usize;
            for i in 0..n {
                let c = S.text[at + i];
                wish = if c.is_ascii_digit() { (wish * 10 + (c - b'0') as usize) % 1_000_000 } else { 0 };
            }
            let bags = if wish == 100 || wish == MAX_BAGS { wish } else { 20 };
            if S.trunk.at != 0 && S.bags < bags {
                close();
                if S.dead {
                    return;
                }
            }
            if S.trunk.at == 0 {
                if S.base == 0 {
                    S.base = find_game();
                }
                if S.base == 0 {
                    log(3, "hitch-your-stash: game version 1.0.2.1 not found, switched off");
                    S.dead = true;
                    return;
                }
                open(bags);
            }
        } else {
            close();
        }
    }
}

#[no_mangle]
pub unsafe extern "C" fn vise_plugin_init(host: *const Host, info: *mut Info) -> i32 {
    if host.is_null() || info.is_null() {
        return 1;
    }
    if (*host).major != 1 || (*host).minor < 1 {
        return 2;
    }
    S.host = host;
    (*info).size = core::mem::size_of::<Info>() as u32;
    (*info).major = 1;
    (*info).minor = 1;
    (*info).name = text("hitch-your-stash");
    (*info).version = text("1.0.0");
    (*info).author = text("NaveeleaL");
    if !find_path() {
        return 6;
    }
    let mut handle = Handle { id: 0, generation: 0 };
    ((*host).register_tick)((*host).ctx, tick, null_mut(), &mut handle)
}

#[no_mangle]
pub unsafe extern "C" fn vise_plugin_shutdown(_host: *const Host) {
    close();
    S.dead = true;
}

#[panic_handler]
fn panic(_: &core::panic::PanicInfo) -> ! {
    loop {}
}

#[no_mangle]
pub static _fltused: i32 = 0;

// What the compiler expects from a C library; this plugin is built without one.
#[no_mangle]
pub unsafe extern "C" fn memcpy(to: *mut c_void, from: *const c_void, n: usize) -> *mut c_void {
    core::arch::asm!("rep movsb", inout("rcx") n => _, inout("rdi") to => _, inout("rsi") from => _, options(nostack, preserves_flags));
    to
}

#[no_mangle]
pub unsafe extern "C" fn memset(to: *mut c_void, value: i32, n: usize) -> *mut c_void {
    core::arch::asm!("rep stosb", inout("rcx") n => _, inout("rdi") to => _, in("al") value as u8, options(nostack, preserves_flags));
    to
}

#[no_mangle]
pub unsafe extern "C" fn memcmp(a: *const c_void, b: *const c_void, n: usize) -> i32 {
    for i in 0..n {
        let (x, y) = ((a as *const u8).add(i).read_volatile(), (b as *const u8).add(i).read_volatile());
        if x != y {
            return x as i32 - y as i32;
        }
    }
    0
}

// Named by core's unwind tables. Nothing unwinds here (panic = abort): "not mine, look further".
#[no_mangle]
pub extern "C" fn __CxxFrameHandler3() -> i32 {
    1
}