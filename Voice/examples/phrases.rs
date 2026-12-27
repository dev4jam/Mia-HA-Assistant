//! Speaks every line of a file. Usage: phrases <voice folder> <phrases.txt> <out folder> [seeds] [cpu]
//! Prints the language, seed, length, longest believable length, repeats, first-sound time and text.
use mia_voice::{guard, Voice};
use std::{env, fs, path::Path};

fn main() {
    let args: Vec<String> = env::args().collect();
    let seeds: u64 = args.get(4).map_or(1, |s| s.parse().unwrap());
    let mut voice = Voice::open(Path::new(&args[1]), args.get(5).is_none()).unwrap();
    fs::create_dir_all(&args[3]).unwrap();

    for (row, line) in fs::read_to_string(&args[2]).unwrap().lines().enumerate() {
        let (language, text) = line.split_once('\t').unwrap();
        for seed in 0..seeds {
            let mut pcm: Vec<f32> = Vec::new();
            let stats = voice
                .speak(text, language, "ru-f", seed * 17, |p| {
                    pcm.extend_from_slice(p);
                    true
                })
                .unwrap();
            let bytes: Vec<u8> = pcm.iter().flat_map(|x| x.to_le_bytes()).collect();
            fs::write(format!("{}/{row:03}-{seed}.f32", args[3]), bytes).unwrap();
            println!(
                "{row}\t{language}\t{seed}\t{:.2}\t{:.2}\t{}\t{:.3}\t{text}",
                guard::spoken(&pcm),
                guard::longest(text),
                stats.repeats,
                stats.first
            );
        }
    }
}
