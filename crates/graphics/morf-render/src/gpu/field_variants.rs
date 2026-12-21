//! The field shader's specialised pipelines, each built the first time a
//! frame draws with it.
//!
//! Every variant is the 1100-line field shader compiled again with other
//! constants. Building them all up front, and again when a configuration
//! sets its blend space, put seconds on the first frame of a shell that
//! draws with two of them; a cell left empty costs nothing.

use std::sync::OnceLock;

use super::WgpuBackend;
use super::field_pass::FieldVariant;

/// One cell per specialised variant; `General` is stored on `WgpuBackend::field_pipeline`.
#[derive(Default)]
pub(crate) struct FieldVariants {
    cells: [OnceLock<wgpu::RenderPipeline>; 7],
}

impl FieldVariants {
    fn slot(variant: FieldVariant) -> usize {
        match variant {
            FieldVariant::General | FieldVariant::Custom => {
                unreachable!("the general and shape pipelines are not variants")
            }
            FieldVariant::Analytic => 0,
            FieldVariant::AnalyticOpaque => 1,
            FieldVariant::Boxes => 2,
            FieldVariant::BoxesOpaque => 3,
            FieldVariant::Quad => 4,
            FieldVariant::BoxesUniform => 5,
            FieldVariant::OneBox => 6,
        }
    }

    pub(crate) fn clear(&mut self) {
        *self = Self::default();
    }

    #[cfg(test)]
    pub(crate) fn built(&self) -> usize {
        self.cells
            .iter()
            .filter(|cell| cell.get().is_some())
            .count()
    }
}

impl WgpuBackend {
    pub(crate) fn field_variant(&self, variant: FieldVariant) -> &wgpu::RenderPipeline {
        if variant == FieldVariant::Custom {
            return match &self.shape_pipeline {
                Some(pipeline) => pipeline,
                None => self.field_variant(FieldVariant::General),
            };
        }
        if variant == FieldVariant::General {
            return self.field_pipeline.get_or_init(|| {
                self.shared
                    .field_pipeline(self.space, FieldVariant::General)
            });
        }
        self.field_variants.cells[FieldVariants::slot(variant)]
            .get_or_init(|| self.shared.field_pipeline(self.space, variant))
    }

    pub(crate) fn clear_pipeline(&self) -> &wgpu::RenderPipeline {
        self.clear_pipeline
            .get_or_init(|| self.shared.clear_pipeline(self.space))
    }

    pub(crate) fn glyph_pipeline(&self) -> &wgpu::RenderPipeline {
        self.glyph_pipeline
            .get_or_init(|| self.shared.glyph_pipeline(self.space))
    }

    pub(crate) fn blur_pipeline(&self) -> &wgpu::RenderPipeline {
        self.blur_pipeline
            .get_or_init(|| self.shared.blur_pipeline(self.space))
    }
}
