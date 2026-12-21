//! A snapshot held to its baseline: the picture an earlier run left beside
//! the spec, compared pixel by pixel within a tolerance.

use std::path::{Path, PathBuf};

use morf_host::headless::render::Picture;
use morf_value::IpcValue;

/// How far a picture may stray from its baseline: a pixel differs when one
/// of its channels moves more than `threshold` (0 to 255), and the picture
/// fails when more than `share` of its pixels (0 to 1) differ.
#[derive(Debug, Clone, Copy, PartialEq)]
pub(super) struct Tolerance {
    pub(super) threshold: u8,
    pub(super) share: f64,
}

impl Default for Tolerance {
    fn default() -> Self {
        Self {
            threshold: 24,
            share: 0.0005,
        }
    }
}

impl Tolerance {
    /// The defaults, with `threshold` and `share` when a spec gave them.
    pub(super) fn read(threshold: Option<&IpcValue>, share: Option<&IpcValue>) -> Self {
        let number = |value: Option<&IpcValue>| match value {
            Some(IpcValue::Integer(number)) => Some(*number as f64),
            Some(IpcValue::Number(number)) if number.is_finite() => Some(*number),
            _ => None,
        };
        let mut out = Self::default();
        if let Some(threshold) = number(threshold) {
            out.threshold = threshold.clamp(0.0, 255.0) as u8;
        }
        if let Some(share) = number(share) {
            out.share = share.clamp(0.0, 1.0);
        }
        out
    }
}

/// What holding a picture to its baseline found.
#[derive(Debug, Clone, Copy, PartialEq)]
pub(super) enum Held {
    /// There was none: the picture is the baseline now.
    Written,
    /// It is within the tolerance, this many pixels off.
    Matched(usize),
}

/// Writes `picture` as a baseline: a PNG compressed as far as it goes,
/// without its alpha when it is opaque.
fn write(picture: &Picture, path: &Path) -> Result<(), String> {
    use image::ImageEncoder;
    use image::codecs::png::{CompressionType, FilterType, PngEncoder};
    if let Some(parent) = path.parent() {
        std::fs::create_dir_all(parent)
            .map_err(|error| format!("could not create {}: {error}", parent.display()))?;
    }
    let (pixels, _) = picture.pixels.as_chunks::<4>();
    let opaque = pixels.iter().all(|pixel| pixel[3] == 255);
    let (bytes, kind) = if opaque {
        let rgb: Vec<u8> = pixels
            .iter()
            .flat_map(|pixel| [pixel[0], pixel[1], pixel[2]])
            .collect();
        (rgb, image::ExtendedColorType::Rgb8)
    } else {
        (picture.pixels.clone(), image::ExtendedColorType::Rgba8)
    };
    let file = std::fs::File::create(path)
        .map_err(|error| format!("could not write {}: {error}", path.display()))?;
    PngEncoder::new_with_quality(
        std::io::BufWriter::new(file),
        CompressionType::Best,
        FilterType::Adaptive,
    )
    .write_image(&bytes, picture.width, picture.height, kind)
    .map_err(|error| format!("could not write {}: {error}", path.display()))
}

/// Where a picture that strays is written for a look: the system's
/// temporary folder, under its baseline's name.
fn stray_path(baseline: &Path) -> PathBuf {
    let name = baseline.file_name().unwrap_or(baseline.as_os_str());
    std::env::temp_dir().join("morf-snapshots").join(name)
}

/// How many pixels of `a` and `b` (RGBA, the same size) differ.
fn differing(a: &[u8], b: &[u8], threshold: u8) -> usize {
    a.as_chunks::<4>()
        .0
        .iter()
        .zip(b.as_chunks::<4>().0)
        .filter(|(a, b)| {
            a.iter()
                .zip(b.iter())
                .any(|(x, y)| x.abs_diff(*y) > threshold)
        })
        .count()
}

/// Holds `picture` to the baseline at `path`, writing it there when there
/// is none; a picture of another size, or one off by more than `within`
/// allows, is an error naming where it was written.
pub(super) fn hold(picture: &Picture, path: &Path, within: Tolerance) -> Result<Held, String> {
    if !path.exists() {
        write(picture, path)?;
        return Ok(Held::Written);
    }
    let baseline = image::open(path)
        .map_err(|error| format!("could not read {}: {error}", path.display()))?
        .to_rgba8();
    let stray = |what: String| -> Result<Held, String> {
        let fresh = stray_path(path);
        picture.save(&fresh)?;
        Err(format!(
            "{} {what}: the new picture is {}",
            path.display(),
            fresh.display()
        ))
    };
    if (baseline.width(), baseline.height()) != (picture.width, picture.height) {
        return stray(format!(
            "is {}x{}, the picture {}x{}",
            baseline.width(),
            baseline.height(),
            picture.width,
            picture.height
        ));
    }
    let off = differing(baseline.as_raw(), &picture.pixels, within.threshold);
    let total = (picture.width as usize * picture.height as usize).max(1);
    if off as f64 > within.share * total as f64 {
        return stray(format!(
            "differs in {off} of {total} pixels ({:.3}%, more than {:.3}%)",
            100.0 * off as f64 / total as f64,
            100.0 * within.share
        ));
    }
    Ok(Held::Matched(off))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn picture(pixels: Vec<u8>) -> Picture {
        Picture {
            width: 2,
            height: 1,
            pixels,
        }
    }

    #[test]
    fn a_missing_baseline_is_written_and_then_held_to() {
        let dir = std::env::temp_dir().join(format!("morf-baseline-{}", std::process::id()));
        let path = dir.join("two.png");
        let _ = std::fs::remove_file(&path);
        let first = picture(vec![10, 20, 30, 255, 200, 200, 200, 255]);
        assert_eq!(hold(&first, &path, Tolerance::default()), Ok(Held::Written));
        let close = picture(vec![12, 20, 30, 255, 200, 190, 200, 255]);
        assert_eq!(
            hold(&close, &path, Tolerance::default()),
            Ok(Held::Matched(0))
        );
        let far = picture(vec![10, 20, 30, 255, 0, 0, 0, 255]);
        let error = hold(&far, &path, Tolerance::default()).unwrap_err();
        assert!(error.contains("differs in 1 of 2 pixels"), "{error}");
        let loose = Tolerance {
            threshold: 24,
            share: 0.5,
        };
        assert_eq!(hold(&far, &path, loose), Ok(Held::Matched(1)));
        let _ = std::fs::remove_dir_all(dir);
    }

    #[test]
    fn a_spec_bends_the_tolerance() {
        let within = Tolerance::read(Some(&IpcValue::Integer(400)), Some(&IpcValue::Number(0.01)));
        assert_eq!(within.threshold, 255);
        assert_eq!(within.share, 0.01);
        assert_eq!(Tolerance::read(None, None), Tolerance::default());
    }
}
