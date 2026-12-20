//! A damped harmonic spring solved in closed form: where a spring released
//! at one value with a velocity, pulled towards another, is at any moment,
//! how fast it moves there, and how long it takes to settle.

/// A spring's physical settings: the mass it moves, how stiff it is and how
/// strongly it is damped.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Spring {
    /// Moving mass.
    pub mass: f64,
    /// Restoring-force coefficient.
    pub stiffness: f64,
    /// Velocity damping coefficient.
    pub damping: f64,
}

/// How close to critical damping counts as critical, as libadwaita has it.
const CRITICAL: f64 = f32::EPSILON as f64;

impl Spring {
    /// A spring damped at `ratio` times critical damping: 1 settles fastest
    /// without overshooting, less overshoots, more creeps.
    pub fn with_damping_ratio(mass: f64, stiffness: f64, ratio: f64) -> Self {
        Self {
            mass,
            stiffness,
            damping: ratio * 2.0 * (mass * stiffness).sqrt(),
        }
    }

    /// Its damping as a ratio of critical damping.
    pub fn damping_ratio(self) -> f64 {
        self.damping / (2.0 * (self.mass * self.stiffness).sqrt())
    }

    /// Its value and velocity `seconds` after it was released at `from`
    /// with `velocity`, pulled towards `to`.
    pub fn at(self, from: f64, to: f64, velocity: f64, seconds: f64) -> (f64, f64) {
        let t = seconds;
        let beta = self.damping / (2.0 * self.mass);
        let omega0 = (self.stiffness / self.mass).sqrt();
        let (x0, v0) = (from - to, velocity);
        let envelope = (-beta * t).exp();
        if (beta - omega0).abs() <= CRITICAL {
            let value = to + envelope * (x0 + (beta * x0 + v0) * t);
            let velocity = envelope * (-beta * t * v0 - beta * beta * t * x0 + v0);
            return (value, velocity);
        }
        if beta < omega0 {
            let omega1 = (omega0 * omega0 - beta * beta).sqrt();
            let (sin, cos) = (omega1 * t).sin_cos();
            let value = to + envelope * (x0 * cos + (beta * x0 + v0) / omega1 * sin);
            let velocity = envelope
                * (v0 * cos - (x0 * omega1 + (beta * beta * x0 + beta * v0) / omega1) * sin);
            return (value, velocity);
        }
        let omega2 = (beta * beta - omega0 * omega0).sqrt();
        let (slow, fast) = (omega2 - beta, -omega2 - beta);
        let a = (v0 - fast * x0) / (slow - fast);
        let b = x0 - a;
        let (ea, eb) = ((slow * t).exp(), (fast * t).exp());
        (to + a * ea + b * eb, slow * a * ea + fast * b * eb)
    }

    /// How many seconds a spring released at `from` with `velocity` takes
    /// to come within `epsilon` of `to`, as AdwSpringAnimation estimates
    /// it: by its envelope when it oscillates, by Newton's method when it
    /// creeps, and with `clamp` the first time it reaches `to`. `None`
    /// when it is undamped and never settles.
    pub fn settle_time(
        self,
        from: f64,
        to: f64,
        velocity: f64,
        epsilon: f64,
        clamp: bool,
    ) -> Option<f64> {
        const DELTA: f64 = 0.001;
        let beta = self.damping / (2.0 * self.mass);
        if beta <= f64::EPSILON {
            return None;
        }
        if clamp {
            return Some(if (to - from).abs() <= f64::EPSILON {
                0.0
            } else {
                self.first_arrival(from, to, velocity, epsilon)
            });
        }
        let omega0 = (self.stiffness / self.mass).sqrt();
        let mut x = -epsilon.ln() / beta;
        if (beta - omega0).abs() <= CRITICAL || beta < omega0 {
            return Some(x);
        }
        for _ in 0..1000 {
            let y = self.at(from, to, velocity, x).0;
            if (to - y).abs() <= epsilon {
                break;
            }
            let slope = (self.at(from, to, velocity, x + DELTA).0 - y) / DELTA;
            x = (to - y + slope * x) / slope;
        }
        Some(x)
    }

    /// The first whole millisecond it comes within `epsilon` of `to`, in
    /// seconds; a minute at most.
    fn first_arrival(self, from: f64, to: f64, velocity: f64, epsilon: f64) -> f64 {
        let rising = to > from;
        let mut ms = 1.0;
        while ms < 60_000.0 {
            let y = self.at(from, to, velocity, ms / 1000.0).0;
            let left = if rising { to - y } else { y - to };
            if left <= epsilon {
                break;
            }
            ms += 1.0;
        }
        ms / 1000.0
    }
}

/// A spring's path from 0 to 1 as a timing curve: released at 0 with
/// `velocity` (distances a second) towards 1, followed for `span` seconds
/// and then at rest on 1.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct SpringCurve {
    /// The spring.
    pub spring: Spring,
    /// Its speed when released, in distances a second.
    pub velocity: f64,
    /// The seconds progress 0 to 1 covers.
    pub span: f64,
}

impl SpringCurve {
    /// The curve over the time the spring takes to settle within `epsilon`
    /// (with `clamp`, to first reach 1), and a minute of one that never
    /// settles.
    pub fn settling(spring: Spring, velocity: f64, epsilon: f64, clamp: bool) -> Self {
        let span = spring
            .settle_time(0.0, 1.0, velocity, epsilon, clamp)
            .unwrap_or(60.0);
        Self {
            spring,
            velocity,
            span,
        }
    }

    /// Where it is at `progress` through its span.
    pub fn value_at(self, progress: f64) -> f64 {
        if progress >= 1.0 {
            return 1.0;
        }
        let seconds = progress.max(0.0) * self.span;
        self.spring.at(0.0, 1.0, self.velocity, seconds).0
    }
}

/// A spring under way: released `elapsed` seconds ago and settling once
/// both its distance from the target and its speed are under `epsilon`.
#[derive(Clone, Copy, Debug)]
pub(crate) struct Released {
    spring: Spring,
    from: f64,
    to: f64,
    velocity: f64,
    epsilon: f64,
    elapsed: f64,
    now: (f64, f64),
}

impl Released {
    pub(crate) fn new(spring: Spring, from: f64, to: f64, velocity: f64, epsilon: f64) -> Self {
        let velocity = if velocity.is_finite() { velocity } else { 0.0 };
        Self {
            spring,
            from,
            to,
            velocity,
            epsilon,
            elapsed: 0.0,
            now: (from, velocity),
        }
    }

    /// The value it is pulled towards.
    pub(crate) fn target(&self) -> f64 {
        self.to
    }

    /// Where it is now.
    pub(crate) fn position(&self) -> f64 {
        self.now.0
    }

    /// How fast it moves now, in units a second.
    pub(crate) fn velocity(&self) -> f64 {
        self.now.1
    }

    fn settled(&self) -> bool {
        (self.now.0 - self.to).abs() < self.epsilon && self.now.1.abs() < self.epsilon
    }

    /// Moves it on by `seconds`; whether it is still moving.
    pub(crate) fn advance(&mut self, seconds: f64) -> bool {
        if seconds > 0.0 && !self.settled() {
            self.elapsed += seconds;
            self.now = self
                .spring
                .at(self.from, self.to, self.velocity, self.elapsed);
        }
        !self.settled()
    }
}
