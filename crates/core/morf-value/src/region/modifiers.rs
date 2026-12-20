//! What moves or repeats a field layer: noise that pushes its edge out and
//! in, a grid that repeats it, and the jitter that shakes it. The CPU twins of
//! `field.wgsl`'s `noise3` and `repeat_cell`, and of the jitter the painter
//! moves a layer's rectangle by.

/// Noise's third axis wraps after this many cells, so a phase kept below it
/// stays exact in `f32` however long the clock has run.
pub const NOISE_PERIOD: f32 = 256.0;

/// Noise displacement and grid repetition on one layer.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Modifiers {
    /// How far noise pushes the edge out or in, in the shape's own units.
    pub noise_amplitude: f32,
    /// The size of one noise feature, in the same units.
    pub noise_scale: f32,
    /// Where along the noise's third axis the layer is, below
    /// [`NOISE_PERIOD`].
    pub noise_phase: f32,
    /// The size of one repeated copy; zero does not repeat.
    pub repeat_cell: f32,
    /// The space between neighbouring copies.
    pub repeat_gap: f32,
}

impl Modifiers {
    /// Whether the layer is its shape alone.
    pub fn is_empty(&self) -> bool {
        self.noise_amplitude == 0.0 && self.repeat_cell <= 0.0
    }

    /// The point a repeated shape is measured at and the half-extents of one
    /// copy: the copy nearest `point` of those that fit inside `half`,
    /// centred in it. Unchanged when the layer does not repeat.
    pub fn repeat(&self, point: [f32; 2], half: [f32; 2]) -> ([f32; 2], [f32; 2]) {
        if self.repeat_cell <= 0.0 {
            return (point, half);
        }
        let cell = self.repeat_cell;
        let gap = self.repeat_gap.max(0.0);
        let pitch = cell + gap;
        let mut local = point;
        let mut size = half;
        for axis in 0..2 {
            let count = ((2.0 * half[axis] + gap) / pitch).floor().max(1.0);
            let middle = (count - 1.0) * 0.5;
            let index = (point[axis] / pitch + middle + 0.5)
                .floor()
                .clamp(0.0, count - 1.0);
            local[axis] = point[axis] - (index - middle) * pitch;
            size[axis] = (cell * 0.5).min(half[axis]);
        }
        (local, size)
    }

    /// How far noise moves the edge at `point`, outwards when positive.
    pub fn displacement(&self, point: [f32; 2]) -> f32 {
        if self.noise_amplitude == 0.0 {
            return 0.0;
        }
        let scale = self.noise_scale.max(0.0001);
        self.noise_amplitude * noise3([point[0] / scale, point[1] / scale, self.noise_phase])
    }
}

/// A lattice value in `[0, 1)` for three whole coordinates. Integer
/// arithmetic throughout and 24 bits kept, so the CPU and the GPU agree to the
/// bit: `field.wgsl`'s `hash3`.
pub fn hash3(x: i32, y: i32, z: i32) -> f32 {
    let mut hash = (x as u32).wrapping_mul(0x8da6_b343)
        ^ (y as u32).wrapping_mul(0xd816_3841)
        ^ (z as u32).wrapping_mul(0xcb1a_b31f);
    hash = (hash ^ (hash >> 16)).wrapping_mul(0x7feb_352d);
    hash = (hash ^ (hash >> 15)).wrapping_mul(0x846c_a68b);
    hash ^= hash >> 16;
    (hash >> 8) as f32 / 16_777_216.0
}

/// Smooth value noise in `[-1, 1]`: lattice values blended with a quintic
/// curve, the third axis wrapping after [`NOISE_PERIOD`] cells.
pub fn noise3(point: [f32; 3]) -> f32 {
    let cell = point.map(f32::floor);
    let fraction = [point[0] - cell[0], point[1] - cell[1], point[2] - cell[2]];
    let curve = fraction.map(|t| t * t * t * (t * (t * 6.0 - 15.0) + 10.0));
    let (x, y) = (cell[0] as i32, cell[1] as i32);
    let near = (cell[2] as i32) & 255;
    let far = (near + 1) & 255;
    let lerp = |a: f32, b: f32, t: f32| a + (b - a) * t;
    let plane = |z: i32| {
        let top = lerp(hash3(x, y, z), hash3(x.wrapping_add(1), y, z), curve[0]);
        let bottom = lerp(
            hash3(x, y.wrapping_add(1), z),
            hash3(x.wrapping_add(1), y.wrapping_add(1), z),
            curve[0],
        );
        lerp(top, bottom, curve[1])
    };
    lerp(plane(near), plane(far), curve[2]) * 2.0 - 1.0
}

/// Where a layer's noise is along its third axis after `clock` seconds at
/// `speed` cells a second, kept below [`NOISE_PERIOD`].
pub fn noise_phase(clock: f64, speed: f32) -> f32 {
    (clock * f64::from(speed)).rem_euclid(f64::from(NOISE_PERIOD)) as f32
}

/// How far a jittering layer is moved after `clock` seconds: `amplitude`
/// times a direction that changes `rate` times a second and holds between,
/// different for each `seed`.
pub fn jitter(seed: u32, clock: f64, rate: f32, amplitude: f32) -> [f32; 2] {
    if amplitude == 0.0 || rate <= 0.0 {
        return [0.0; 2];
    }
    let step = (clock * f64::from(rate)).floor() as i64 as i32;
    let seed = seed as i32;
    [1, 2].map(|axis| (hash3(seed, step, axis) * 2.0 - 1.0) * amplitude)
}
