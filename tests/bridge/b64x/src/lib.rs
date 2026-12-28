use base64::{engine::general_purpose::STANDARD, Engine};
use std::os::raw::c_char;
use std::panic::catch_unwind;

unsafe fn to_slice<'a>(p: *const c_char, len: usize) -> &'a [u8] {
    if p.is_null() || len == 0 {
        &[]
    } else {
        std::slice::from_raw_parts(p as *const u8, len)
    }
}

// Two-call output: returns needed length, or -1 on error. When cap > 0 and
// out is non-null, copies min(len, cap) bytes. cap <= 0 means sizing call.
unsafe fn copy_out(out: *mut c_char, cap: i64, s: &[u8]) -> i64 {
    let need = s.len() as i64;
    if cap > 0 && !out.is_null() {
        let n = std::cmp::min(s.len(), cap as usize);
        std::ptr::copy_nonoverlapping(s.as_ptr(), out as *mut u8, n);
    }
    need
}

#[no_mangle]
pub extern "C" fn b64x_encode(data: *const c_char, len: usize, out: *mut c_char, cap: i64) -> i64 {
    let r = catch_unwind(move || unsafe {
        let text = STANDARD.encode(to_slice(data, len));
        copy_out(out, cap, text.as_bytes())
    });
    r.unwrap_or(-1)
}

#[no_mangle]
pub extern "C" fn b64x_decode(data: *const c_char, len: usize, out: *mut c_char, cap: i64) -> i64 {
    let r = catch_unwind(move || unsafe {
        match STANDARD.decode(to_slice(data, len)) {
            Ok(bytes) => copy_out(out, cap, &bytes),
            Err(_) => -1,
        }
    });
    r.unwrap_or(-1)
}
