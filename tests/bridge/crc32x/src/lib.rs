use std::os::raw::{c_uchar, c_ulonglong};
use std::panic::catch_unwind;

#[no_mangle]
pub extern "C" fn crc32x_crc(data: *const c_uchar, len: c_ulonglong) -> u32 {
    let r = catch_unwind(|| {
        if data.is_null() && len > 0 {
            return 0;
        }
        let slice = if len == 0 {
            &[][..]
        } else {
            unsafe { std::slice::from_raw_parts(data, len as usize) }
        };
        crc32fast::hash(slice)
    });
    r.unwrap_or(0)
}
