//! C interface to the Pokka voice. See `include/mia_voice.h`.

pub mod guard;
mod voice;

use std::{
    ffi::{c_char, c_void, CStr},
    panic::{catch_unwind, AssertUnwindSafe},
    path::Path,
    ptr,
};
pub use voice::{Stats, Voice};

type AudioCallback = extern "C" fn(*mut c_void, *const f32, usize) -> bool;

unsafe fn text<'a>(pointer: *const c_char) -> Option<&'a str> {
    if pointer.is_null() {
        return None;
    }

    CStr::from_ptr(pointer).to_str().ok()
}

/// Opens the downloaded voice folder. Returns null when it cannot be loaded.
///
/// # Safety
/// `dir` is a valid C string.
#[no_mangle]
pub unsafe extern "C" fn mia_voice_open(dir: *const c_char, graphics: bool) -> *mut Voice {
    let Some(dir) = text(dir) else {
        return ptr::null_mut();
    };

    match catch_unwind(|| Voice::open(Path::new(dir), graphics)) {
        Ok(Ok(voice)) => Box::into_raw(Box::new(voice)),
        _ => ptr::null_mut(),
    }
}

/// # Safety
/// `voice` comes from `mia_voice_open` and is not used afterwards.
#[no_mangle]
pub unsafe extern "C" fn mia_voice_close(voice: *mut Voice) {
    if !voice.is_null() {
        drop(Box::from_raw(voice));
    }
}

/// # Safety
/// `voice` comes from `mia_voice_open`.
#[no_mangle]
pub unsafe extern "C" fn mia_voice_uses_graphics(voice: *const Voice) -> bool {
    voice.as_ref().is_some_and(Voice::uses_graphics)
}

/// Speaks and calls `audio` with 24 kHz mono samples. Returns false when it failed.
///
/// # Safety
/// `voice` comes from `mia_voice_open` and is used by one thread at a time. The strings are valid C
/// strings. `stats` is null or writable.
#[no_mangle]
pub unsafe extern "C" fn mia_voice_speak(
    voice: *mut Voice,
    words: *const c_char,
    language: *const c_char,
    preset: *const c_char,
    seed: u64,
    context: *mut c_void,
    audio: AudioCallback,
    stats: *mut Stats,
) -> bool {
    let (Some(voice), Some(words), Some(language), Some(preset)) =
        (voice.as_mut(), text(words), text(language), text(preset))
    else {
        return false;
    };
    let result = catch_unwind(AssertUnwindSafe(|| {
        voice.speak(words, language, preset, seed, |pcm| {
            audio(context, pcm.as_ptr(), pcm.len())
        })
    }));

    match result {
        Ok(Ok(value)) => {
            if let Some(stats) = stats.as_mut() {
                *stats = value;
            }

            true
        }
        _ => false,
    }
}
