//! Binary-search truncation for overflowing single-line and multi-line text.

use cosmic_text::{Align, Buffer, FontSystem, Wrap};
use morf_layout::{TextElide, TextOptions};
use morf_scene::FastMap;
use unicode_segmentation::UnicodeSegmentation;

use crate::ResolvedFamily;
use crate::style::{run_gain, text_metrics};

#[cfg(test)]
pub(crate) fn elided_text(
    fonts: &mut FontSystem,
    text: &str,
    family: &str,
    size: f32,
    options: &TextOptions,
) -> String {
    let mut cache = FastMap::default();
    if options.wrap
        && options.max_lines > 0
        && let Some(width) = options.width
    {
        let mut probe = Buffer::new(fonts, text_metrics(size, &options.style));
        probe.set_size(Some(width as f32), None);
        probe.set_wrap(Wrap::WordOrGlyph);
        if wrapped_lines(&mut probe, fonts, &mut cache, text, family, size, options)
            <= options.max_lines
        {
            return text.to_owned();
        }
        return truncate_overflowing_lines(
            fonts,
            &mut cache,
            text,
            family,
            size,
            options,
            width as f32,
        );
    }
    let Some(width) = options
        .width
        .filter(|_| !options.wrap && options.elide != TextElide::None)
    else {
        return text.to_owned();
    };
    if shaped_width(fonts, text, family, size, options) <= width as f32 {
        return text.to_owned();
    }
    elide_overflowing_width(fonts, &mut cache, text, family, size, options, width as f32)
}

pub(crate) fn elide_overflowing_width(
    fonts: &mut FontSystem,
    family_cache: &mut FastMap<String, ResolvedFamily>,
    text: &str,
    family: &str,
    size: f32,
    options: &TextOptions,
    max_width: f32,
) -> String {
    let mut probe = Buffer::new(fonts, text_metrics(size, &options.style));
    probe.set_wrap(Wrap::None);
    let graphemes: Vec<&str> = text.graphemes(true).collect();
    let mut low = 0;
    let mut high = graphemes.len();
    while low < high {
        let middle = (low + high).div_ceil(2);
        let candidate = elide_candidate(&graphemes, middle, options.elide);
        if probe_width(
            &mut probe,
            fonts,
            family_cache,
            &candidate,
            family,
            size,
            options,
        ) <= max_width
        {
            low = middle;
        } else {
            high = middle - 1;
        }
    }
    elide_candidate(&graphemes, low, options.elide)
}

pub(crate) fn truncate_overflowing_lines(
    fonts: &mut FontSystem,
    family_cache: &mut FastMap<String, ResolvedFamily>,
    text: &str,
    family: &str,
    size: f32,
    options: &TextOptions,
    max_width: f32,
) -> String {
    let mut probe = Buffer::new(fonts, text_metrics(size, &options.style));
    probe.set_size(Some(max_width), None);
    probe.set_wrap(Wrap::WordOrGlyph);
    let graphemes: Vec<&str> = text.graphemes(true).collect();
    let mut low = 0;
    let mut high = graphemes.len();
    while low < high {
        let middle = (low + high).div_ceil(2);
        let candidate = elide_candidate(&graphemes, middle, TextElide::Right);
        if wrapped_lines(
            &mut probe,
            fonts,
            family_cache,
            &candidate,
            family,
            size,
            options,
        ) <= options.max_lines
        {
            low = middle;
        } else {
            high = middle - 1;
        }
    }
    elide_candidate(&graphemes, low, TextElide::Right)
}

fn wrapped_lines(
    probe: &mut Buffer,
    fonts: &mut FontSystem,
    family_cache: &mut FastMap<String, ResolvedFamily>,
    text: &str,
    family: &str,
    size: f32,
    options: &TextOptions,
) -> usize {
    crate::rich::set_text(
        probe,
        fonts,
        family_cache,
        text,
        family,
        size,
        options,
        None,
    );
    probe.shape_until_scroll(fonts, false);
    probe.layout_runs().count()
}

fn elide_candidate(graphemes: &[&str], kept: usize, mode: TextElide) -> String {
    let kept = kept.min(graphemes.len());
    match mode {
        TextElide::None => graphemes.concat(),
        TextElide::Left => format!("…{}", graphemes[graphemes.len() - kept..].concat()),
        TextElide::Right => format!("{}…", graphemes[..kept].concat()),
        TextElide::Middle => {
            let left = kept.div_ceil(2);
            let right = kept - left;
            format!(
                "{}…{}",
                graphemes[..left].concat(),
                graphemes[graphemes.len() - right..].concat()
            )
        }
    }
}

fn probe_width(
    probe: &mut Buffer,
    fonts: &mut FontSystem,
    family_cache: &mut FastMap<String, ResolvedFamily>,
    text: &str,
    family: &str,
    size: f32,
    options: &TextOptions,
) -> f32 {
    crate::rich::set_text(
        probe,
        fonts,
        family_cache,
        text,
        family,
        size,
        options,
        Some(Align::Left),
    );
    probe.shape_until_scroll(fonts, false);
    let word_spacing = options.style.word_spacing as f32;
    probe
        .layout_runs()
        .map(|run| run.line_w + run_gain(&run, word_spacing))
        .fold(0.0, f32::max)
}

#[cfg(test)]
pub(crate) fn shaped_width(
    fonts: &mut FontSystem,
    text: &str,
    family: &str,
    size: f32,
    options: &TextOptions,
) -> f32 {
    let mut probe = Buffer::new(fonts, text_metrics(size, &options.style));
    probe.set_wrap(Wrap::None);
    let mut cache = FastMap::default();
    probe_width(&mut probe, fonts, &mut cache, text, family, size, options)
}
