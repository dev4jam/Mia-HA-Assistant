use crate::guard;
use pokka_core::{
    apply_edge_fade, chunking, default_chunk_max_steps, short_chunk_silence_samples,
    trim_chunk_silence, GenParams, MetalEngine, PokkaFrontend, PokkaModel, SilenceStopMonitor,
    StreamSilenceTrimmer,
};
use std::{path::Path, time::Instant};

const CAPACITY: usize = 1_024;
const FADE: usize = 120;
const SEED: u64 = 470;
/// Silence between sentences and between paragraphs, in samples.
const PAUSES: (usize, usize) = (5_280, 10_800);

enum Engine {
    Processor(Box<PokkaModel>),
    Graphics(Box<MetalEngine>),
}

pub struct Voice {
    engine: Engine,
    frontend: PokkaFrontend,
    presets: std::collections::HashMap<String, (usize, Vec<f32>)>,
}

#[derive(Clone, Copy, Debug, Default, PartialEq)]
#[repr(C)]
pub struct Stats {
    /// Seconds until the first sound was ready.
    pub first: f64,
    /// Seconds until everything was ready.
    pub total: f64,
    /// Seconds of speech.
    pub audio: f64,
    /// Phrases that were generated again because of extra speech.
    pub repeats: u32,
}

impl Voice {
    pub fn open(dir: &Path, graphics: bool) -> Result<Self, String> {
        let mut model = Box::new(PokkaModel::from_dir(dir, true)?);
        let presets = std::mem::take(&mut model.preset_voices);
        let frontend = PokkaFrontend::from_bundle_dir(dir)?;
        let engine = if graphics {
            match MetalEngine::from_owned(model, CAPACITY) {
                Ok(engine) => Engine::Graphics(Box::new(engine)),
                Err((model, _)) => Engine::Processor(model),
            }
        } else {
            Engine::Processor(model)
        };

        Ok(Self { engine, frontend, presets })
    }

    pub fn uses_graphics(&self) -> bool {
        matches!(self.engine, Engine::Graphics(_))
    }

    /// Speaks `text` piece by piece. `emit` returns false to stop.
    pub fn speak(
        &mut self,
        text: &str,
        language: &str,
        preset: &str,
        seed: u64,
        mut emit: impl FnMut(&[f32]) -> bool,
    ) -> Result<Stats, String> {
        let start = Instant::now();
        let mut stats = Stats::default();
        let variety = (language == "en").then_some("en-US");
        let (_, latents) = self.presets.get(preset).cloned().ok_or("unknown voice")?;
        let limit = chunking::default_max_tokens(language);
        let frontend = &self.frontend;
        let plan = chunking::split(text, limit, true, 25, |s| {
            Ok::<_, String>(frontend.encode(language, s, variety).len())
        })?;
        let mut samples = 0;
        let mut is_wanted = true;
        let mut send = |pcm: &[f32], stats: &mut Stats| {
            if pcm.is_empty() || !is_wanted {
                return is_wanted;
            }
            if samples == 0 {
                stats.first = start.elapsed().as_secs_f64();
            }
            samples += pcm.len();
            is_wanted = emit(pcm);

            is_wanted
        };
        let count = plan.len();

        for (index, (piece, ends_paragraph)) in plan.into_iter().enumerate() {
            let tokens = self.frontend.encode(language, &piece, variety);
            if tokens.is_empty() {
                continue;
            }
            let said = self.frontend.normalize(language, &piece, variety);
            let silence = short_chunk_silence_samples(&piece, tokens.len());
            let seed = seed.wrapping_add(SEED).wrapping_add(index as u64);

            let goes_on = if guard::is_short(&said) {
                let (pcm, repeats) = self.checked(&tokens, &latents, silence, seed, &said)?;
                stats.repeats += repeats;
                send(&pcm, &mut stats)
            } else {
                let mut trimmer = StreamSilenceTrimmer::new(FADE);
                let mut goes_on = true;
                run(&mut self.engine, &tokens, &latents, silence, seed, |pcm| {
                    if let Some(pcm) = trimmer.push(pcm) {
                        goes_on = send(&pcm, &mut stats);
                    }

                    goes_on
                })?;
                if let (true, Some(tail)) = (goes_on, trimmer.finish()) {
                    goes_on = send(&tail, &mut stats);
                }

                goes_on
            };

            if !goes_on {
                break;
            }
            if index + 1 < count {
                let gap = if ends_paragraph { PAUSES.1 } else { PAUSES.0 };
                if !send(&vec![0.0; gap], &mut stats) {
                    break;
                }
            }
        }

        stats.total = start.elapsed().as_secs_f64();
        stats.audio = samples as f64 / 24_000.0;

        Ok(stats)
    }

    /// Generates a short phrase until its length fits the text, or keeps the shortest attempt.
    fn checked(
        &mut self,
        tokens: &[u32],
        latents: &[f32],
        silence: Option<usize>,
        seed: u64,
        said: &str,
    ) -> Result<(Vec<f32>, u32), String> {
        let longest = guard::longest(said);
        let mut best: Option<(f32, Vec<f32>)> = None;

        for attempt in 0..guard::ATTEMPTS {
            let mut pcm = Vec::new();
            let seed = seed.wrapping_add(attempt * 1_000);
            run(&mut self.engine, tokens, latents, silence, seed, |piece| {
                pcm.extend_from_slice(piece);

                true
            })?;
            let mut pcm = trim_chunk_silence(&pcm);
            apply_edge_fade(&mut pcm, FADE);
            let spoken = guard::spoken(&pcm);

            if spoken > 0.0 && spoken <= longest {
                return Ok((pcm, attempt as u32));
            }
            if spoken > 0.0 && best.as_ref().is_none_or(|b| spoken < b.0) {
                best = Some((spoken, pcm));
            }
        }

        Ok((best.map(|b| b.1).unwrap_or_default(), guard::ATTEMPTS as u32))
    }
}

fn run(
    engine: &mut Engine,
    tokens: &[u32],
    latents: &[f32],
    silence: Option<usize>,
    seed: u64,
    mut emit: impl FnMut(&[f32]) -> bool,
) -> Result<(), String> {
    let params = GenParams {
        max_steps: default_chunk_max_steps(tokens.len()),
        seed,
        ..GenParams::default()
    };
    let mut monitor = silence.map(SilenceStopMonitor::new);
    let emit = |pcm: &[f32]| {
        if let Some(keep) = monitor.as_mut().and_then(|m| m.check(pcm)) {
            emit(&pcm[..keep]);

            return false;
        }

        emit(pcm)
    };
    let frames = latents.len() / 32;

    match engine {
        Engine::Processor(model) => {
            model.stream_until(tokens, latents, frames, &params, None, emit);
        }
        Engine::Graphics(gpu) => {
            gpu.stream_until(tokens, latents, frames, &params, None, emit)?;
        }
    }

    Ok(())
}
