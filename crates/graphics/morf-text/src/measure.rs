//! Text shaping and measurement with two-slot width caching.

use cosmic_text::{Align, Buffer, Wrap};
use morf_layout::{Size, TextAlignment, TextElide, TextMeasurer, TextOptions};
use morf_scene::NodeHandle;

use crate::style::{run_gain, shaping_weight, text_metrics};
use crate::{BufferKey, CachedBuffer, TextInput, TextSystem};

impl TextInput {
    fn matches(
        &self,
        text: &str,
        family: &str,
        size_bits: u64,
        font_weight: u16,
        options: &TextOptions,
    ) -> bool {
        self.size == size_bits
            && self.width == options.width.map(f64::to_bits)
            && self.wrap == options.wrap
            && self.alignment == options.alignment
            && self.elide == options.elide
            && self.font_weight == font_weight
            && self.max_lines == options.max_lines
            && self.text == text
            && self.family == family
            && self.font_source.as_deref() == options.font_source.as_deref()
            && options.style.matches_key(&self.style)
    }
}

impl TextSystem {
    /// Shapes and measures the text a node is morphing towards.
    pub fn measure_target(
        &mut self,
        node: NodeHandle,
        text: &str,
        family: &str,
        size: f64,
        options: TextOptions,
    ) -> Size {
        self.shape(BufferKey::target(node), text, family, size, options)
    }

    fn shape(
        &mut self,
        key: BufferKey,
        text: &str,
        family: &str,
        size: f64,
        options: TextOptions,
    ) -> Size {
        self.load_font_source(options.font_source.as_deref());
        let size = size.max(1.0) as f32;
        let size_bits = (size as f64).to_bits();
        let font_weight = shaping_weight(&options);
        let constrained = options.width.is_some();
        if let Some(slots) = self.buffers.get_mut(&key)
            && let Some(cached) = slots.slot(constrained)
            && cached
                .input
                .as_ref()
                .is_some_and(|input| input.matches(text, family, size_bits, font_weight, &options))
        {
            let measured = cached.measured;
            slots.active_constrained = constrained;
            return measured;
        }
        let input = TextInput {
            text: text.to_owned(),
            family: family.to_owned(),
            size: size_bits,
            width: options.width.map(f64::to_bits),
            wrap: options.wrap,
            alignment: options.alignment,
            elide: options.elide,
            font_weight,
            font_source: options.font_source.clone(),
            max_lines: options.max_lines,
            style: options.style.key(),
        };
        let metrics = text_metrics(size, &options.style);
        let Self {
            fonts,
            buffers,
            family_cache,
            ..
        } = self;
        let slots = buffers.entry(key).or_default();
        slots.active_constrained = constrained;
        let cached = slots
            .slot_mut(constrained)
            .get_or_insert_with(|| CachedBuffer {
                buffer: Buffer::new(fonts, metrics),
                input: None,
                measured: Size::default(),
                word_spacing: 0.0,
                alignment: options.alignment,
                rich: None,
                axes: Vec::new(),
                optical: false,
                hard: false,
            });
        cached.hard = options.style.hard;
        cached.axes = options.style.variation_axes(size);
        cached.optical = options.style.optical_sizing == morf_layout::OpticalSizing::Auto
            && options.style.axis(b"opsz").is_none();
        cached
            .buffer
            .set_metrics_and_size(metrics, options.width.map(|value| value as f32), None);
        cached.buffer.set_wrap(if options.wrap {
            Wrap::WordOrGlyph
        } else {
            Wrap::None
        });
        let rich = options.style.rich.clone();
        let source = rich.as_ref().map_or(text, |rich| rich.text.as_str());
        cached.word_spacing = options.style.word_spacing as f32;
        cached.alignment = options.alignment;
        let align = Some(match options.alignment {
            TextAlignment::Left => Align::Left,
            TextAlignment::Right => Align::Right,
            TextAlignment::Center => Align::Center,
            TextAlignment::Justified => Align::Justified,
        });
        crate::rich::set_text(
            &mut cached.buffer,
            fonts,
            family_cache,
            source,
            family,
            size,
            &options,
            align,
        );
        cached.buffer.shape_until_scroll(fonts, false);
        let mut width = 0.0_f32;
        let mut height = 0.0_f32;
        let mut line_count = 0usize;
        for run in cached.buffer.layout_runs() {
            width = width.max(run.line_w + run_gain(&run, cached.word_spacing));
            height = height.max(run.line_top + run.line_height);
            line_count += 1;
        }
        let overflowed = if options.wrap
            && options.max_lines > 0
            && let Some(max_width) = options.width
            && line_count > options.max_lines
        {
            Some(crate::elide::truncate_overflowing_lines(
                fonts,
                family_cache,
                source,
                family,
                size,
                &options,
                max_width as f32,
            ))
        } else if !options.wrap
            && options.elide != TextElide::None
            && let Some(max_width) = options.width
            && width > max_width as f32
        {
            Some(crate::elide::elide_overflowing_width(
                fonts,
                family_cache,
                source,
                family,
                size,
                &options,
                max_width as f32,
            ))
        } else {
            None
        };
        if let Some(displayed) = overflowed {
            crate::rich::set_text(
                &mut cached.buffer,
                fonts,
                family_cache,
                &displayed,
                family,
                size,
                &options,
                align,
            );
            cached.buffer.shape_until_scroll(fonts, false);
            width = 0.0;
            height = 0.0;
            for run in cached.buffer.layout_runs() {
                width = width.max(run.line_w + run_gain(&run, cached.word_spacing));
                height = height.max(run.line_top + run.line_height);
            }
        }
        cached.rich = rich;
        let measured = Size {
            width: width as f64,
            height: height as f64,
        };
        cached.measured = measured;
        cached.input = Some(input);
        measured
    }
}

impl TextMeasurer for TextSystem {
    fn measure(
        &mut self,
        node: NodeHandle,
        text: &str,
        family: &str,
        size: f64,
        options: TextOptions,
    ) -> Size {
        self.shape(BufferKey::own(node), text, family, size, options)
    }
}
