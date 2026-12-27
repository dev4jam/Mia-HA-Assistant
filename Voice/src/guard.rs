//! Protection against extra speech after short phrases.
//!
//! Pokka sometimes keeps talking after a very short phrase. Such a phrase is generated whole, its
//! speech time is compared with what the text needs, and it is generated again when it is too long.

/// Phrases with at most this many vowels are checked before playing. Longer ones are streamed.
pub const SHORT_VOWELS: usize = 14;
/// How many times a phrase is generated before the shortest attempt is accepted.
pub const ATTEMPTS: u64 = 4;

const RATE: f32 = 24_000.0;
const HOP: usize = 240;
const THRESHOLD: f32 = 0.005;

/// Vowels stand for syllables, which decide how long a phrase takes to say.
pub fn vowels(text: &str) -> usize {
    text.chars()
        .flat_map(char::to_lowercase)
        .filter(|c| "аеёиоуыэюяіїєaeiouy".contains(*c))
        .count()
}

/// Pauses inside the phrase: punctuation that is followed by more text.
fn pauses(text: &str) -> usize {
    let body = text.trim_end_matches(|c: char| !c.is_alphanumeric());

    body.chars().filter(|c| ",;:.!?-–—".contains(*c)).count()
}

/// The longest believable time from the first to the last sound, in seconds.
pub fn longest(text: &str) -> f32 {
    0.75 + 0.2 * vowels(text) as f32 + 0.45 * pauses(text) as f32
}

/// Time from the first to the last sound, in seconds.
pub fn spoken(pcm: &[f32]) -> f32 {
    let loud = |hop: &[f32]| {
        (hop.iter().map(|x| x * x).sum::<f32>() / hop.len() as f32).sqrt() > THRESHOLD
    };
    let mut hops = pcm.chunks(HOP);
    let Some(first) = hops.position(loud) else {
        return 0.0;
    };
    let last = pcm.chunks(HOP).rposition(loud).unwrap_or(first);

    ((last + 1 - first) * HOP) as f32 / RATE
}

pub fn is_short(text: &str) -> bool {
    vowels(text) <= SHORT_VOWELS
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn counts_both_alphabets() {
        assert_eq!(vowels("Ага, сделала."), 5);
        assert_eq!(vowels("Garage closed."), 5);
        assert_eq!(vowels("ЁЛКА"), 2);
        assert_eq!(vowels("..."), 0);
    }

    #[test]
    fn the_last_mark_is_not_a_pause() {
        assert!((longest("Да.") - longest("Да")).abs() < 1e-6);
        assert!(longest("Да, да.") > longest("Да да."));
        assert_eq!(longest(""), 0.75);
    }

    #[test]
    fn measures_from_first_to_last_sound() {
        let mut pcm = vec![0.0; 24_000];
        assert_eq!(spoken(&pcm), 0.0);
        assert_eq!(spoken(&[]), 0.0);
        pcm[4_800..7_200].fill(0.1);
        pcm[14_400..16_800].fill(0.1);
        assert!((spoken(&pcm) - 0.5).abs() < 0.011);
    }

    #[test]
    fn long_text_is_streamed() {
        assert!(is_short("Гараж закрыт."));
        assert!(!is_short("Готово: гараж закрыт, дверной замок закрыт, свет на кухне выключен."));
    }
}
