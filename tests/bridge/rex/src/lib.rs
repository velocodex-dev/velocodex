use regex::Regex;
use std::os::raw::c_char;
use std::panic::catch_unwind;

unsafe fn to_str<'a>(p: *const c_char, len: usize) -> &'a str {
    if p.is_null() || len == 0 {
        ""
    } else {
        std::str::from_utf8(std::slice::from_raw_parts(p as *const u8, len))
            .unwrap_or("")
    }
}

#[no_mangle]
pub extern "C" fn rex_new(pattern: *const c_char, len: usize) -> *mut Regex {
    let r = catch_unwind(move || unsafe {
        match Regex::new(to_str(pattern, len)) {
            Ok(re) => Box::into_raw(Box::new(re)),
            Err(_) => std::ptr::null_mut(),
        }
    });
    r.unwrap_or(std::ptr::null_mut())
}

#[no_mangle]
pub extern "C" fn rex_is_match(re: *const Regex, text: *const c_char, len: usize) -> i64 {
    if re.is_null() {
        return -1;
    }
    let r = catch_unwind(move || unsafe { (*re).is_match(to_str(text, len)) as i64 });
    r.unwrap_or(-1)
}

#[no_mangle]
pub extern "C" fn rex_free(re: *mut Regex) {
    if !re.is_null() {
        unsafe { drop(Box::from_raw(re)) };
    }
}
