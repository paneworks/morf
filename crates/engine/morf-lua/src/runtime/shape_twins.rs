//! The Lua twins of shapes registered with `ui.sdf_shape`, asked where an
//! area hit by its shape is drawn with one.

use luna::{Table, Value as LuaValue};

use crate::runtime::layout_host::call;
use crate::vm::types::Runtime;

impl Runtime {
    /// What registered shape `id`'s `cpu` twin gives at `point`, measured
    /// from the layer's centre in its own frame, for a layer `half` wide and
    /// high with `params` in the order the shape declared them. `None` when
    /// it has no twin, or the twin fails or answers no number.
    pub fn sdf_shape_distance(
        &mut self,
        id: u16,
        params: [f32; 4],
        half: [f32; 2],
        point: [f32; 2],
    ) -> Option<f32> {
        let (cpu, names) = {
            let state = self.reactive.borrow();
            let shape = state.sdf_shapes().iter().find(|shape| shape.id == id)?;
            let names: Vec<String> = shape.params.iter().map(|(name, _)| name.clone()).collect();
            (shape.cpu.clone()?, names)
        };
        let limits = self.limits;
        self.lua.enter(|ctx| {
            let values = Table::new(&ctx);
            values.set_field(ctx, "half_width", f64::from(half[0]));
            values.set_field(ctx, "half_height", f64::from(half[1]));
            for (name, value) in names.iter().zip(params) {
                values
                    .set(ctx, ctx.intern(name.as_bytes()), f64::from(value))
                    .ok()?;
            }
            let args = vec![
                LuaValue::Number(f64::from(point[0])),
                LuaValue::Number(f64::from(point[1])),
                LuaValue::Table(values),
            ];
            let answer = call(ctx, &cpu, args, limits, "ui.sdf_shape cpu").ok()?;
            match answer.first() {
                Some(LuaValue::Number(value)) if value.is_finite() => Some(*value as f32),
                Some(LuaValue::Integer(value)) => Some(*value as f32),
                _ => None,
            }
        })
    }
}
