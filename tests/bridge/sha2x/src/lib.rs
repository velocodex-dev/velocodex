use sha2::{Digest, Sha256};
use std::os::raw::c_char;
use std::panic::catch_unwind;

#[no_mangle]
pub extern "C" fn sha2x_hex(data: *const c_char, len: usize, out: *mut c_char, cap: i64) -> i64 {
    let r = catch_unwind(move || {
        let slice: &[u8] = if data.is_null() || len == 0 {
            &[]
        } else {
            unsafe { std::slice::from_raw_parts(data as *const u8, len) }
        };
        let mut h = Sha256::new();
        h.update(slice);
        let text = format!("{:x}", h.finalize());
        let need = text.len() as i64;
        if cap > 0 && !out.is_null() {
            let n = std::cmp::min(text.len(), cap as usize);
            unsafe { std::ptr::copy_nonoverlapping(text.as_ptr(), out as *mut u8, n) };
        }
        need
    });
    r.unwrap_or(-1)
}
